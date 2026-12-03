import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { once } from "node:events";
import { test } from "node:test";
import { Prisma } from "@prisma/client";
import express from "express";
import { Server } from "socket.io";
import { io as connect } from "socket.io-client";
import { prisma } from "../src/config/database.js";
import { swaggerSpec } from "../src/config/swagger.js";
import { createAuthMiddleware } from "../src/middleware/auth.middleware.js";
import { errorMiddleware } from "../src/middleware/error.middleware.js";
import { meetupSearchCommandsPerMinute } from "../src/middleware/meetup-search-rate-limit.middleware.js";
import { createMeetupRoutes } from "../src/routes/meetups/meetup.routes.js";
import { MeetupDiscoveryRepository, saveDiscoveryConfiguration } from "../src/repositories/meetups/meetup-discovery.repository.js";
import { MeetupSessionRepository } from "../src/repositories/meetups/meetup-session.repository.js";
import { discoveryFingerprint } from "../src/services/meetups/meetup-discovery-fingerprint.js";
import { MeetupSubscriptionAuthorizationPolicy } from "../src/services/meetups/meetup-subscription-authorization.policy.js";
import { SmartMeetupRealtimeService } from "../src/services/meetups/smart-meetup-realtime.service.js";
import { RoadNetworkExpansionService } from "../src/services/routing/road-network-expansion.service.js";
import { defaultMeetupPreferences } from "../src/types/meetups/meetup-preferences.js";
import type { MeetupSession } from "../src/types/meetups/meetup-session.js";
import type { RoutingParticipant } from "../src/types/routing/routing-provider.js";
import { MeetupDiscoveryUseCases } from "../src/usecases/meetups/meetup-discovery.usecases.js";
import { GetMeetupResultsUseCase } from "../src/usecases/meetups/meetup-result.usecases.js";
import { MeetupSessionWorkflow } from "../src/usecases/meetups/meetup-session.usecases.js";
import { meetupAreaIds, meetupPreferencesBody } from "../src/validators/meetups/meetup-preferences.validator.js";
import { responseAssertion, withApi, type OpenApi } from "./support/http-fixture.js";

test("a cancelled spatial statement has the documented meetup timeout", async t => {
  const repository = new MeetupSessionRepository();
  const cancelled = new Prisma.PrismaClientKnownRequestError("Spatial fixture statement cancelled", {
    code: "P2010", clientVersion: "test", meta: { code: "57014" },
  });
  const transaction = t.mock.method(repository, "transaction", async () => { throw cancelled; });
  const search = () => repository.spatialSearch(new AbortController().signal, async () => []);

  await assert.rejects(search, { statusCode: 504, code: "DEADLINE_EXCEEDED" });
  const unexpected = new Error("Unexpected fixture failure");
  transaction.mock.mockImplementationOnce(async () => { throw unexpected; });
  await assert.rejects(search, error => error === unexpected);
});

test("Smart Meetup preference validation supports optional canonical geography and filters", () => {
  const countryId = randomUUID();
  const governorateIds = [randomUUID(), randomUUID()];
  const areaIds = [randomUUID()];
  const parsed = meetupPreferencesBody.parse({ countryId, governorateIds });
  assert.equal(parsed.countryId, countryId);
  assert.deepEqual(parsed.governorateIds, governorateIds);
  assert.deepEqual(meetupAreaIds.parse(areaIds), areaIds);
  assert.equal(meetupAreaIds.safeParse(["Dokki"]).success, false);
  assert.deepEqual(parsed.categoryIds, []);
  assert.deepEqual(parsed.budgetLevels, []);
  assert.equal(parsed.minimumRating, null);
  assert.deepEqual(meetupPreferencesBody.parse({}).cityIds, []);
  for (const invalid of [
    { countryId: "Egypt" },
    { governorateIds: ["EG-C"] },
    { governorateIds: [governorateIds[0], governorateIds[0].toUpperCase()] },
    { areaIds: ["Dokki"] },
    { minimumRating: 6 },
    { maxTravelTime: 30 },
    { participantId: randomUUID() },
  ]) assert.equal(meetupPreferencesBody.safeParse(invalid).success, false, JSON.stringify(invalid));
});

test("served Smart Meetup Swagger describes private animation, validates cursors and delegates cancellation", async t => {
  const uid = "test-requester";
  const sessionId = randomUUID();
  const searchId = randomUUID();
  const batchId = randomUUID();
  const basePath = "/api/smart-meetups/{sessionId}/searches/{searchId}";
  const subnet = {
    type: "Polygon",
    coordinates: [[[31, 30], [31.2, 30], [31.2, 30.2], [31, 30]]],
  };
  const networks = [{ slot: 0, batches: [[{ id: 0, coordinates: [[31, 30], [31.001, 30]] }]] }];
  const expansion = t.mock.method(MeetupDiscoveryUseCases.prototype, "expansion", async (
    _scope, _searchId, _batchId, _signal, includeNetworks,
  ) => ({
    networks: includeNetworks ? networks : [],
    contours: [{ step: 1, contourMinutes: 15, sharedGeometry: subnet, participantRegions: [] }],
  }));
  const cancelled = {
    searchId, sessionId, status: "CANCELLED", inputVersion: 1, resultCount: 0, batchSize: 10, maxResults: 50,
    areaIds: [],
    preferences: { cityIds: [], categoryIds: [], budgetLevels: [], minimumRating: null, additionalPriorities: [],
      plannedMeetupAt: null, requireOpenAtMeetupTime: false },
    latestBatchId: batchId, createdAt: new Date(), expiresAt: new Date(),
    batch: { batchId, sequence: 1, inputVersion: 1, status: "CANCELLED", stage: "search_cancelled",
      candidateCount: 0, routedCount: 0, placeIds: [], createdAt: new Date(), finishedAt: new Date() },
  };
  const cancel = t.mock.method(MeetupDiscoveryUseCases.prototype, "cancel", async () => cancelled);
  const app = express();
  app.use(express.json());
  app.get("/api-docs/openapi.json", (_req, res) => res.json(swaggerSpec));
  app.use(createMeetupRoutes(createAuthMiddleware(async token => ({ uid: token === "local-test" ? uid : "second-requester" }))));
  app.use(errorMiddleware);

  await withApi(app, async base => {
    const spec = await (await fetch(base + "/api-docs/openapi.json")).json() as OpenApi;
    const path = basePath.replace("{sessionId}", sessionId).replace("{searchId}", searchId);
    const headers = { authorization: "Bearer local-test", "content-type": "application/json" };
    const expansionOperation = spec.paths[basePath + "/expansion"].get;
    const cancelOperation = spec.paths[basePath + "/cancel"].post;
    for (const [status, query, authorized] of [
      [401, "?batch_id=" + batchId, false],
      [400, "?batch_id=not-a-uuid", true],
      [400, "?batch_id=" + batchId + "&include_networks=1", true],
      [200, "?batch_id=" + batchId, true],
      [200, "?batch_id=" + batchId + "&include_networks=true", true],
    ] as const) {
      const response = await fetch(base + path + "/expansion" + query, authorized ? { headers } : {});
      assert.equal(response.status, status);
      const payload = await response.json();
      responseAssertion(spec, expansionOperation, status, "application/json", payload);
      if (status === 200) {
        assert.equal(response.headers.get("cache-control"), "private, no-store");
        assert.deepEqual(payload.data.contours[0].sharedGeometry, subnet);
        assert.deepEqual(payload.data.networks, query.endsWith("=true") ? networks : []);
        assert.throws(() => responseAssertion(spec, expansionOperation, 200, "application/json", {
          success: true, data: { ...payload.data, networks: [{ ...networks[0], slot: uid }] },
        }));
        assert.throws(() => responseAssertion(spec, expansionOperation, 200, "application/json", {
          success: true, data: { networks: [], contours: [{ ...payload.data.contours[0],
            sharedGeometry: { ...subnet, type: "LineString" } }] },
        }));
      }
    }
    assert.equal(expansion.mock.callCount(), 2);
    assert.deepEqual(expansion.mock.calls[0].arguments.slice(0, 3), [{ uid, sessionId }, searchId, batchId]);
    assert.equal(expansion.mock.calls[0].arguments[4], false);
    assert.equal(expansion.mock.calls[1].arguments[4], true);
    const response = await fetch(base + path + "/cancel", { method: "POST", headers,
      body: JSON.stringify({ batch_id: batchId }) });
    assert.equal(response.status, 200);
    assert.equal(response.headers.get("cache-control"), "private, no-store");
    responseAssertion(spec, cancelOperation, 200, "application/json", await response.json());
    assert.deepEqual(cancel.mock.calls[0].arguments, [{ uid, sessionId }, searchId, batchId]);

    const areaId = randomUUID();
    const start = t.mock.method(MeetupDiscoveryUseCases.prototype, "start", async () => ({
      ...cancelled, status: "RUNNING", areaIds: [areaId], batch: { ...cancelled.batch, status: "RUNNING",
        stage: "search_started", finishedAt: null },
    }));
    const searches = path.slice(0, -searchId.length - 1);
    const startOperation = spec.paths[basePath.replace("/{searchId}", "")].post;
    const runSearch = (body: unknown, authorization = headers.authorization) => fetch(base + searches, {
      method: "POST", headers: { ...headers, authorization }, body: JSON.stringify(body),
    });
    const invalid = await runSearch({ idempotency_key: "invalid", area_ids: ["not-a-uuid"] });
    assert.equal(invalid.status, 400);
    assert.equal(start.mock.callCount(), 0);
    const startBody = { idempotency_key: "search", area_ids: [areaId.toUpperCase()] };
    for (let i = 0; i < meetupSearchCommandsPerMinute; i++) {
      const accepted = await runSearch(startBody);
      assert.equal(accepted.status, 202);
      responseAssertion(spec, startOperation, 202, "application/json", await accepted.json());
    }
    assert.equal(start.mock.callCount(), meetupSearchCommandsPerMinute);
    assert.deepEqual(start.mock.calls[0].arguments, [{ uid, sessionId }, "search", false, undefined, [areaId]]);
    const rateLimited = await runSearch(startBody);
    assert.equal(rateLimited.status, 429);
    assert.ok(Number(rateLimited.headers.get("retry-after")) > 0);
    responseAssertion(spec, startOperation, 429, "application/json", await rateLimited.json());
    const second = await runSearch(startBody, "Bearer second-user");
    assert.equal(second.status, 202);
    await second.json();
  });
});

test("road replay runs outside the session lock and is returned only if requester consent remains current", async t => {
  const uid = "road-requester";
  const sessionId = randomUUID();
  const id = randomUUID();
  const batchId = randomUUID();
  const preferences = defaultMeetupPreferences();
  const session = { id: sessionId, session_type: "group", status: "active", input_version: 1 } as MeetupSession;
  const batch = { id: batchId, status: "completed" };
  const search = { id, status: "completed", input_version: 1, expires_at: new Date(Date.now() + 60_000),
    configuration_snapshot: saveDiscoveryConfiguration("start", preferences),
    configuration_fingerprint: discoveryFingerprint(preferences) };
  const flow = new MeetupSessionWorkflow();
  const repository = new MeetupDiscoveryRepository();
  const participants: RoutingParticipant[] = [
    { id: uid, scope: uid, origin: { latitude: 30.04023, longitude: 31.20041 },
      profile: { mode: "WALKING" }, routingAuthorized: true },
    { id: "other-member", scope: "other-member", origin: { latitude: 30.08, longitude: 31.27 },
      profile: { mode: "WALKING" }, routingAuthorized: true },
  ];
  const tx = {
    $queryRaw: async () => [],
    meetup_discovery_searches: { findFirst: async ({ where }: { where: { id: string; meetup_session_id: string; requester_id: string } }) =>
      where.id === id && where.meetup_session_id === sessionId && where.requester_id === uid ? search : null },
  } as unknown as Prisma.TransactionClient;
  let locked = false;
  let latest = batch;
  t.mock.method(flow, "withSession", async (_uid: string, _id: string,
    run: (tx: Prisma.TransactionClient, session: MeetupSession) => Promise<unknown>) => {
    assert.equal(locked, false);
    locked = true;
    try { return await run(tx, session); } finally { locked = false; }
  });
  t.mock.method(flow.repository, "get", async () => session);
  t.mock.method(flow, "resolve", async (_tx, _session, _uid, _preferences, capture) => {
    capture?.(participants);
    return { preferences, readiness: null };
  });
  t.mock.method(repository, "latest", async () => latest);
  t.mock.method(repository, "batches", async () => [{ batch, calculation: null }]);
  t.mock.method(repository, "count", async () => 0);
  t.mock.getter(RoadNetworkExpansionService.prototype, "enabled", () => true);
  let revokeDuringExpansion = false;
  const roads = [{ slot: 0, batches: [[{ id: 0, coordinates: [[31.2, 30.04], [31.201, 30.04]] }]] }];
  const engine = t.mock.method(RoadNetworkExpansionService.prototype, "expand", async (scopeKey, origins) => {
    assert.equal(locked, false);
    assert.deepEqual(JSON.parse(scopeKey), [uid, sessionId, id, 1]);
    assert.deepEqual(origins, [{ slot: 0, point: { latitude: 30.04, longitude: 31.2 }, profile: { mode: "WALKING" } }]);
    if (revokeDuringExpansion) participants[0].routingAuthorized = false;
    return { networks: roads };
  });
  const discovery = new MeetupDiscoveryUseCases(new GetMeetupResultsUseCase(flow), repository);
  const signal = new AbortController().signal;
  assert.deepEqual(await discovery.expansion({ uid, sessionId }, id, batchId, signal), { networks: [], contours: [] });
  await assert.rejects(discovery.expansion({ uid: "other-member", sessionId }, id, batchId, signal, true),
    { message: "Meetup discovery search not found" });
  latest = { ...batch, id: randomUUID() };
  assert.deepEqual(await discovery.expansion({ uid, sessionId }, id, batchId, signal, true), { networks: [], contours: [] });
  assert.equal(engine.mock.callCount(), 0);
  latest = batch;
  assert.deepEqual(await discovery.expansion({ uid, sessionId }, id, batchId, signal, true), { networks: roads, contours: [] });
  revokeDuringExpansion = true;
  assert.deepEqual(await discovery.expansion({ uid, sessionId }, id, batchId, signal, true), { networks: [], contours: [] });
  assert.equal(engine.mock.callCount(), 2);
});

test("Socket.IO discovery stages reach only the authorized requester and exclude geometry", async t => {
  const sessionId = randomUUID();
  const searchId = randomUUID();
  const batchId = randomUUID();
  const owner = "requester";
  const peer = "other-group-member";
  const outsider = "nonmember";
  const policy = new MeetupSubscriptionAuthorizationPolicy();
  let audience = [owner, peer];
  t.mock.method(policy, "current", async () => ({
    input_version: 2, status: "ACTIVE" as const, active: true, audience, attempt: null,
    calculation_status: null, private_attempt: false,
  }));
  const searches = prisma.meetup_discovery_searches;
  const findFirst = searches.findFirst;
  const querySearch = t.mock.fn(async (_args: Parameters<typeof findFirst>[0]) => ({ status: "running" }));
  // Prisma exposes model methods through a Proxy with synthetic property descriptors.
  Object.defineProperty(searches, "findFirst", { value: querySearch, configurable: true });
  t.after(() => Object.defineProperty(searches, "findFirst", { value: findFirst, configurable: true }));
  const realtime = new SmartMeetupRealtimeService(policy);
  await withApi(express(), async (base, http) => {
    const io = new Server(http);
    io.use((socket, next) => {
      socket.data.uid = socket.handshake.auth.uid;
      next();
    });
    realtime.register(io);
    const clients = [owner, peer, outsider].map(uid => connect(base, {
      auth: { uid }, autoConnect: false, reconnection: false, transports: ["websocket"],
    }));
    const [requester, member, nonmember] = clients;
    try {
      await Promise.all(clients.map(async client => {
        const ready = once(client, "connect");
        client.connect();
        await ready;
      }));
      assert.deepEqual(await requester.timeout(2000).emitWithAck("meetup:join", { sessionId }), { ok: true, inputVersion: 2 });
      assert.deepEqual(await member.timeout(2000).emitWithAck("meetup:join", { sessionId }), { ok: true, inputVersion: 2 });
      assert.deepEqual(await nonmember.timeout(2000).emitWithAck("meetup:join", { sessionId }), { ok: false, error: "FORBIDDEN" });
      const eventName = "smart_meetup:expansion_geometry_ready";
      const privateEvent = { sessionId, searchId, batchId, inputVersion: 2, stage: "expansion_geometry_ready" as const,
        candidateCount: 20, routedCount: 0 };
      const raw = { ...privateEvent, geometry: { coordinates: [31, 30] }, participantId: "private" };
      const ownerEvents: unknown[] = [];
      const memberEvents: unknown[] = [];
      requester.on(eventName, event => ownerEvents.push(event));
      member.on(eventName, event => memberEvents.push(event));
      const received = once(requester, eventName);
      await realtime.deliverDiscovery(io, owner, raw);
      assert.deepEqual(await received, [privateEvent]);
      assert.deepEqual(querySearch.mock.calls[0].arguments[0]?.where.meetup_discovery_batches_via_search_id, {
        some: { id: batchId, status: "running" },
      });
      audience = [peer];
      await realtime.deliverDiscovery(io, owner, raw);
      // Acknowledgements on the same connections flush packets emitted before them.
      for (const client of [requester, member]) {
        await client.timeout(2000).emitWithAck("meetup:leave", { sessionId });
      }
      assert.deepEqual(ownerEvents, [privateEvent]);
      assert.deepEqual(memberEvents, []);
    } finally {
      for (const client of clients) client.disconnect();
      await io.close();
    }
  });
});
