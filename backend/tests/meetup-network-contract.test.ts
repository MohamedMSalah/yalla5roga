import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { once } from "node:events";
import { test } from "node:test";
import { Prisma } from "@prisma/client";
import express from "express";
import { Server } from "socket.io";
import { io as connect } from "socket.io-client";
import { prisma } from "../src/config/database.js";
import { meetupDiscoveryLimit, meetupRecommendationLimit } from "../src/config/meetup-discovery.js";
import { swaggerSpec } from "../src/config/swagger.js";
import { createAuthMiddleware } from "../src/middleware/auth.middleware.js";
import { errorMiddleware } from "../src/middleware/error.middleware.js";
import { meetupSearchCommandsPerMinute } from "../src/middleware/meetup-search-rate-limit.middleware.js";
import { createMeetupRoutes } from "../src/routes/meetups/meetup.routes.js";
import { discoverySearchPreferences, MeetupDiscoveryRepository, saveDiscoveryConfiguration } from "../src/repositories/meetups/meetup-discovery.repository.js";
import { MeetupSessionRepository } from "../src/repositories/meetups/meetup-session.repository.js";
import { discoveryFingerprint } from "../src/services/meetups/meetup-discovery-fingerprint.js";
import { MeetupSubscriptionAuthorizationPolicy } from "../src/services/meetups/meetup-subscription-authorization.policy.js";
import { SmartMeetupRealtimeService } from "../src/services/meetups/smart-meetup-realtime.service.js";
import { defaultMeetupPreferences } from "../src/types/meetups/meetup-preferences.js";
import type { MeetupSession } from "../src/types/meetups/meetup-session.js";
import { MeetupDiscoveryUseCases } from "../src/usecases/meetups/meetup-discovery.usecases.js";
import { GetMeetupResultsUseCase } from "../src/usecases/meetups/meetup-result.usecases.js";
import { MeetupSessionWorkflow } from "../src/usecases/meetups/meetup-session.usecases.js";
import { meetupAreaIds, meetupPreferencesBody, meetupSearchPreferencesBody } from "../src/validators/meetups/meetup-preferences.validator.js";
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

test("served Smart Meetup Swagger validates search cursors and delegates cancellation", async t => {
  const uid = "test-requester";
  const sessionId = randomUUID();
  const searchId = randomUUID();
  const batchId = randomUUID();
  const basePath = "/api/smart-meetups/{sessionId}/searches/{searchId}";
  const cancelled = {
    searchId, sessionId, status: "CANCELLED", inputVersion: 1, resultCount: 0, batchSize: 10, maxResults: 50, canManage: true,
    areaIds: [],
    preferences: { cityIds: [], categoryIds: [], budgetLevels: [], minimumRating: null, additionalPriorities: [],
      plannedMeetupAt: null, requireOpenAtMeetupTime: false },
    latestBatchId: batchId, createdAt: new Date(), expiresAt: new Date(),
    batch: { batchId, sequence: 1, inputVersion: 1, status: "CANCELLED", stage: "search_cancelled",
      candidateCount: 0, rankedCount: 0, placeIds: [], createdAt: new Date(), finishedAt: new Date() },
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
    const cancelOperation = spec.paths[basePath + "/cancel"].post;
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
    assert.deepEqual(start.mock.calls[0].arguments, [{ uid, sessionId }, "search", false, undefined, [areaId], undefined]);
    const rateLimited = await runSearch(startBody);
    assert.equal(rateLimited.status, 429);
    assert.ok(Number(rateLimited.headers.get("retry-after")) > 0);
    responseAssertion(spec, startOperation, 429, "application/json", await rateLimited.json());
    const second = await runSearch({
      ...startBody, search_preferences: { categoryIds: ["cafe"], budgetLevels: ["MODERATE"],
        minimumRating: 4.5, optimization: "SHORTEST_DISTANCE" },
    }, "Bearer second-user");
    assert.equal(second.status, 202);
    responseAssertion(spec, startOperation, 202, "application/json", await second.json());
    assert.deepEqual(start.mock.calls.at(-1)?.arguments[5], {
      categoryIds: ["cafe"], budgetLevels: ["MODERATE"], minimumRating: 4.5,
      optimization: "SHORTEST_DISTANCE",
    });
    const defaults = await runSearch({ idempotency_key: "defaults", search_preferences: {} }, "Bearer second-user");
    assert.equal(defaults.status, 202);
    responseAssertion(spec, startOperation, 202, "application/json", await defaults.json());
    assert.deepEqual(start.mock.calls.at(-1)?.arguments[5], {
      categoryIds: [], budgetLevels: [], minimumRating: null,
    });
    const invalidPrivateInput = await runSearch({
      idempotency_key: "bad-origin", search_preferences: { participantId: randomUUID() },
    }, "Bearer second-user");
    assert.equal(invalidPrivateInput.status, 400);
    const both = await fetch(base + searches + "/restart", {
      method: "POST", headers: { ...headers, authorization: "Bearer second-user" },
      body: JSON.stringify({ idempotency_key: "both", preferences: {}, search_preferences: {} }),
    });
    assert.equal(both.status, 400);
  });
});

test("a member search snapshots optional filters without changing the group's preferences", async t => {
  const flow = new MeetupSessionWorkflow();
  const repository = new MeetupDiscoveryRepository();
  const uid = "meetup-member", sessionId = randomUUID(), countryId = randomUUID();
  const session = { id: sessionId, status: "active", input_version: 1,
    expires_at: new Date(Date.now() + 60_000) } as MeetupSession;
  const prior = { ...defaultMeetupPreferences(), categoryIds: ["different-category"],
    minimumRating: 3 as const, optimization: "MAXIMUM_FAIRNESS" as const };
  const saved: Parameters<typeof discoverySearchPreferences>[0][] = [];
  const tx = {
    $executeRaw: async () => 1,
    $queryRaw: async () => [],
    meetup_discovery_searches: {
      findUnique: async () => null,
      create: async ({ data }: { data: Record<string, unknown> }) => {
        const row = { ...data, id: randomUUID(), created_at: new Date() } as Parameters<typeof discoverySearchPreferences>[0];
        saved.push(row);
        return row;
      },
    },
    meetup_discovery_batches: {
      create: async ({ data }: { data: Record<string, unknown> }) =>
        ({ ...data, id: randomUUID(), created_at: new Date(), finished_at: null }),
    },
  } as unknown as Prisma.TransactionClient;
  t.mock.method(flow, "withSession", async (
    _uid: string, _id: string, run: (client: Prisma.TransactionClient, current: MeetupSession) => Promise<unknown>,
  ) => run(tx, session));
  t.mock.method(flow.repository, "get", async () => session);
  t.mock.method(flow, "resolve", async () => ({ preferences: prior, readiness: null }));
  t.mock.method(flow.policy, "requireManager", () => { throw new Error("Member cannot update shared preferences"); });
  t.mock.method(flow.preferences, "validateGeography", async () => ({ regions: [], countryId }));
  t.mock.method(flow.preferences, "validateCategories", async () => {});
  t.mock.method(repository, "current", async () => null);
  const discovery = new MeetupDiscoveryUseCases(new GetMeetupResultsUseCase(flow), repository);
  t.mock.method(discovery as unknown as { launch(): void }, "launch", () => {});
  for (const filters of [
    {},
    { categoryIds: ["cafe"], budgetLevels: ["MODERATE"], minimumRating: 4.5, optimization: "SHORTEST_TOTAL_TIME" },
    { minimumRating: 4, optimization: "SHORTEST_DISTANCE" },
    { budgetLevels: ["AFFORDABLE", "EXPENSIVE"], optimization: "MAXIMUM_FAIRNESS" },
  ]) {
    const parsed = meetupSearchPreferencesBody.parse(filters);
    const result = await discovery.start({ uid, sessionId }, randomUUID(), true, undefined, [], parsed);
    const effective = { ...defaultMeetupPreferences(), ...parsed, countryId, areaIds: [],
      optimization: parsed.optimization ?? "BALANCED" };
    assert.deepEqual(discoverySearchPreferences(saved.at(-1)!, prior), effective);
    assert.equal(saved.at(-1)!.configuration_fingerprint, discoveryFingerprint(effective));
    assert.equal(result.preferences?.optimization, effective.optimization);
    assert.equal(result.batchSize, meetupRecommendationLimit);
    assert.equal(result.maxResults, meetupDiscoveryLimit);
    assert.equal(result.resultCount, 0);
  }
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
      const eventName = "smart_meetup:candidates_selected";
      const privateEvent = { sessionId, searchId, batchId, inputVersion: 2, stage: "candidates_selected" as const,
        candidateCount: 20, rankedCount: 0 };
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
