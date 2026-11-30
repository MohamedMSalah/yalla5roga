import assert from "node:assert/strict";
import { createHash, randomInt, randomUUID } from "node:crypto";
import { once } from "node:events";
import { test } from "node:test";
import { setTimeout as delay } from "node:timers/promises";
import { deleteApp, initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { io as connect } from "socket.io-client";
import app from "../src/app.js";
import { prisma } from "../src/config/database.js";
import { bindChatEmitter } from "../src/realtime/chat-emitter.js";
import { attachRealtime } from "../src/realtime/socket-server.js";
import { TravelMatrixService } from "../src/services/routing/travel-matrix.service.js";
import { RoadNetworkExpansionService } from "../src/services/routing/road-network-expansion.service.js";
import { defaultMeetupPreferences } from "../src/types/meetups/meetup-preferences.js";
import { discoveryStages, type DiscoveryEvent } from "../src/types/meetups/meetup-discovery.js";
import type { PublicMeetupRecommendation } from "../src/types/meetups/meetup-result.js";
import type { RoutingDestination, RoutingParticipant, TravelEstimate } from "../src/types/routing/routing-provider.js";
import { isolatedDatabase } from "./support/isolated-database.js";
import { responseAssertion, withApi, type OpenApi } from "./support/http-fixture.js";

type State = {
  searchId: string; status: string; latestBatchId: string; resultCount: number;
  batch: { batchId: string; status: string; placeIds: string[] };
  recommendations: PublicMeetupRecommendation[];
};
const session = "/api/smart-meetups/{sessionId}";
const searches = session + "/searches";
const search = searches + "/{searchId}";

test("incremental Smart Meetup searches recover through served Swagger and send private stage events", {
  skip: !isolatedDatabase, timeout: 120_000,
}, async t => {
  const ids = { owner: randomUUID(), observer: randomUUID() };
  const groupId = randomUUID();
  const categories = [randomUUID(), randomUUID(), randomUUID()];
  const [dense, sparse, tiny] = categories;
  const firebase = initializeApp({ projectId: "demo-yalla-incremental" });
  t.mock.method(getAuth(firebase), "verifyIdToken", async (token: keyof typeof ids) => ({
    uid: ids[token], firebase: { sign_in_provider: "custom" },
  }));
  let routingFailure = false;
  let routeGate: { entered: () => void; wait: Promise<void> } | undefined;
  const routed: RoutingParticipant[][] = [];
  t.mock.getter(RoadNetworkExpansionService.prototype, "enabled", () => true);
  const replay = t.mock.method(RoadNetworkExpansionService.prototype, "expand", async (_key, origins, signal) => {
    assert.equal(signal.aborted, false);
    assert.deepEqual(origins, [{ slot: 0, point: { latitude: 30.04, longitude: 31.22 }, profile: { mode: "CAR" } }]);
    return { networks: [{ slot: 0, batches: [[{ id: 0, coordinates: [[31.22, 30.04], [31.221, 30.04]] }]] }] };
  });
  const routing = t.mock.method(TravelMatrixService.prototype, "estimate", async (
    participants: RoutingParticipant[], venues: RoutingDestination[], signal?: AbortSignal,
  ): Promise<TravelEstimate[]> => {
    routed.push(participants);
    const gate = routeGate;
    if (gate) {
      routeGate = undefined;
      gate.entered();
      await gate.wait;
    }
    signal?.throwIfAborted();
    return participants.flatMap(person => venues.map(venue => ({
      participant_id: person.id, place_id: venue.id, transportation_mode: person.profile?.mode ?? null,
      duration_seconds: routingFailure || !person.routingAuthorized ? null : person.profile?.mode === "WALKING" ? 200 : 100,
      distance_meters: routingFailure || !person.routingAuthorized ? null : 500,
      status: !person.routingAuthorized ? "STARTING_LOCATION_REQUIRED" : routingFailure ? "TEMPORARILY_UNAVAILABLE" : "REACHABLE",
      reason_code: null, estimate_quality: routingFailure || !person.routingAuthorized ? null : "ESTIMATED",
      calculated_at: new Date().toISOString(), routing_graph_version: null,
    })));
  });
  const marker = (value: number) => value.toString(16).padStart(8, "0");
  const place = { name: "Incremental fixture", latitude: 30.0459, longitude: 31.236, opening_hours: "24/7" };
  const fixtures = [
    ...Array.from({ length: 54 }, () => ({ ...place, id: randomUUID(), category_id: dense })),
    ...Array.from({ length: 1700 }, (_, i) => ({ ...place,
      id: marker(Math.floor(i * 0x100000000 / 1700)) + randomUUID().slice(8),
      category_id: sparse, opening_hours: i % 33 === 0 ? "24/7" : null,
    })),
    ...Array.from({ length: 4 }, () => ({ ...place, id: randomUUID(), category_id: tiny,
      latitude: 29.9753, longitude: 31.1376 })),
  ];
  try {
    await prisma.users.createMany({ data: Object.entries(ids).map(([name, id], index) => ({
      id, name, phone: "+201" + index + randomInt(10000000, 99999999),
    })) });
    await prisma.groups.create({ data: { id: groupId, name: "Incremental fixture", created_by: ids.owner } });
    await prisma.group_members.createMany({ data: [
      { group_id: groupId, user_id: ids.owner, role: "owner" },
      { group_id: groupId, user_id: ids.observer, role: "member" },
    ] });
    await prisma.place_categories.createMany({ data: categories.map(id => ({
      id, name_en: "Incremental fixture", name_ar: "اختبار", group_id: "test", icon: "test", legacy_vibe: "activity",
    })) });
    for (let index = 0; index < fixtures.length; index += 200) {
      await prisma.places.createMany({ data: fixtures.slice(index, index + 200) });
    }

    await withApi(app, async (base, http) => {
      const io = attachRealtime(http);
      const sockets = (["owner", "observer"] as const).map(token => connect(base, {
        autoConnect: false, reconnection: false, transports: ["websocket"], auth: { token },
      }));
      const [owner, observer] = sockets;
      const ownerEvents: DiscoveryEvent[] = [];
      const observerEvents: DiscoveryEvent[] = [];
      const spec = await (await fetch(base + "/api-docs/openapi.json")).json() as OpenApi;
      let sessionId = "";
      let searchId = "";
      let calculationId = "";
      async function call<T = State>(method: string, path: string, body?: unknown, status = 200,
        token: keyof typeof ids = "owner", query = ""): Promise<T> {
        const url = path.replace("{groupId}", groupId).replace("{sessionId}", sessionId).replace("{searchId}", searchId)
          .replace("{calculationId}", calculationId);
        const response = await fetch(base + url + query, { method,
          headers: { authorization: "Bearer " + token, "content-type": "application/json" },
          ...(body !== undefined && { body: JSON.stringify(body) }),
        });
        const payload = await response.json();
        assert.equal(response.status, status, JSON.stringify(payload));
        responseAssertion(spec, spec.paths[path][method.toLowerCase()], status, "application/json", payload);
        if (response.ok) assert.equal(response.headers.get("cache-control"), "private, no-store");
        return response.ok ? payload.data : payload;
      }
      const prefs = (categoryId: string) => ({ ...defaultMeetupPreferences(), cityIds: [categoryId === tiny ? "EG-GZ" : "EG-C"],
        categoryIds: [categoryId], requireOpenAtMeetupTime: true, plannedMeetupAt: "2026-12-03T18:00:00Z",
      });
      async function terminal(expected?: string) {
        for (let attempt = 0; attempt < 200; attempt++) {
          const result = await call("GET", search);
          if (result.status !== "RUNNING") {
            if (expected) assert.equal(result.status, expected, JSON.stringify(result));
            return result;
          }
          await delay(20);
        }
        assert.fail("Search stayed in RUNNING");
      }
      const next = (last: State, key = randomUUID(), status = 202) =>
        call("POST", search + "/more", { idempotency_key: key, after_batch_id: last.latestBatchId }, status);
      const restart = (categoryId: string, key = randomUUID()) => call("POST", searches + "/restart",
        { idempotency_key: key, preferences: prefs(categoryId) }, 202);
      const all = () => call("GET", search + "/results");
      function holdRouting() {
        const entered = Promise.withResolvers<void>();
        const released = Promise.withResolvers<void>();
        routeGate = { entered: () => entered.resolve(), wait: released.promise };
        return { entered: entered.promise, release: () => { routeGate = undefined; released.resolve(); } };
      }

      try {
        sessionId = (await call<{ id: string }>("POST", "/api/groups/{groupId}/smart-meetup")).id;
        await call("PUT", session + "/preferences", prefs(dense));
        const startLocation = session + "/my-starting-location";
        const versions = await call<{ consent_policy_version: string; routing_consent_policy_version: string }>("GET", startLocation);
        const setPoint = (mode: string, latitude = 30.04) => call("PUT", startLocation, {
          location_source: "MANUAL_POINT", latitude, longitude: 31.22, transportation_mode: mode,
          consent_policy_version: versions.consent_policy_version,
          routing_consent_policy_version: versions.routing_consent_policy_version,
        });
        await setPoint("CAR");
        for (const [index, socket] of sockets.entries()) {
          for (const stage of discoveryStages) socket.on("smart_meetup:" + stage, event =>
            (index === 0 ? ownerEvents : observerEvents).push(event));
          const connected = once(socket, "connect");
          socket.connect();
          await connected;
          assert.equal((await socket.timeout(2000).emitWithAck("meetup:join", { sessionId })).ok, true);
        }

        const startKey = { idempotency_key: "start" };
        const firstGate = holdRouting();
        const [started, duplicate] = await Promise.all([
          call("POST", searches, startKey, 202), call("POST", searches, startKey, 202),
        ]);
        searchId = started.searchId;
        assert.equal(duplicate.searchId, searchId);
        assert.equal(duplicate.batch.batchId, started.batch.batchId);
        const expansion = "/expansion";
        const selector = "?batch_id=" + started.latestBatchId;
        const roads = await call<{ networks: unknown[] }>("GET", search + expansion, undefined, 200, "owner", selector);
        assert.equal(roads.networks.length, 1);
        assert.equal(replay.mock.callCount(), 1);
        await call("GET", search + expansion, undefined, 404, "observer", selector);
        assert.deepEqual(await call("GET", search + expansion, undefined, 200, "owner", "?batch_id=" + randomUUID()), { networks: [] });
        await firstGate.entered;
        await next(started, "too-early", 409);
        await call("GET", search, undefined, 404, "observer");
        firstGate.release();
        let state = await terminal("COMPLETED");
        assert.equal(routing.mock.callCount(), 1);
        assert.equal(state.resultCount, 10);
        const firstIds = state.batch.placeIds;
        calculationId = state.batch.batchId;
        await call("GET", session + "/calculations/{calculationId}", undefined, 404, "observer");
        const firstBatch = await call("GET", search + "/results", undefined, 200, "owner", "?batch_id=" + state.batch.batchId);
        assert.deepEqual(firstBatch.recommendations.map(row => row.placeId), firstIds);
        assert.ok(firstBatch.recommendations.every(row => row.myTravelTimeSeconds === 100 &&
          row.travelEstimates.every(estimate => estimate.participant_id === ids.owner)));
        assert.equal((await call("POST", searches, startKey, 202)).batch.batchId, state.batch.batchId);

        owner.disconnect();
        assert.equal((await call("GET", searches + "/current")).searchId, searchId);
        assert.deepEqual((await all()).recommendations.map(row => row.placeId), firstIds);
        const reconnected = once(owner, "connect");
        owner.connect();
        await reconnected;
        assert.equal((await owner.timeout(2000).emitWithAck("meetup:join", { sessionId })).ok, true);

        routingFailure = true;
        const failed = await next(state, "failed");
        state = await terminal("TEMPORARY_ROUTING_FAILURE");
        assert.equal(state.resultCount, 10);
        assert.deepEqual(state.batch.placeIds, []);
        assert.equal((await next({ ...state, latestBatchId: started.latestBatchId }, "failed")).batch.batchId, failed.batch.batchId);
        routingFailure = false;

        const secondGate = holdRouting();
        const pending = await next(state, "cancel");
        await secondGate.entered;
        const cancelBody = { batch_id: pending.batch.batchId };
        const cancelled = await call("POST", search + "/cancel", cancelBody);
        assert.equal(cancelled.status, "CANCELLED");
        assert.equal(cancelled.batch.batchId, pending.batch.batchId);
        assert.deepEqual((await all()).recommendations.map(row => row.placeId), firstIds);
        secondGate.release();
        state = await terminal("CANCELLED");
        assert.equal(state.resultCount, 10);

        await setPoint("WALKING", 30.05);
        const updated = await all();
        assert.deepEqual(updated.recommendations.map(row => row.placeId), firstIds);
        assert.ok(updated.recommendations.every(row => row.myTravelTimeSeconds === 200));
        assert.equal(routed.at(-1)?.length, 1);
        assert.equal(routed.at(-1)?.[0].origin?.latitude, 30.05);
        for (let expected = 20; expected <= 40; expected += 10) {
          await next(state);
          state = await terminal("COMPLETED");
          assert.equal(state.resultCount, expected);
        }
        const finalGate = holdRouting();
        const beforeLast = state;
        const last = await next(state, "last");
        await finalGate.entered;
        const [repeated] = await Promise.all([next(state, "last"), next(state, "competing", 409)]);
        assert.equal(repeated.batch.batchId, last.batch.batchId);
        const oldCancel = await call("POST", search + "/cancel", cancelBody);
        assert.equal(oldCancel.status, "RUNNING");
        assert.equal(oldCancel.batch.status, "CANCELLED");
        assert.equal(oldCancel.latestBatchId, last.batch.batchId);
        finalGate.release();
        state = await terminal("LIMIT_REACHED");
        assert.equal(state.resultCount, 50);
        const full = await all();
        assert.equal(full.recommendations.length, 50);
        assert.equal(new Set(full.recommendations.map(row => row.placeId)).size, 50);
        assert.equal((await next(beforeLast, "last")).batch.batchId, state.batch.batchId);
        assert.equal((await next(state)).status, "LIMIT_REACHED");
        await assert.rejects(prisma.meetup_discovery_places.create({
          data: { search_id: searchId, place_id: randomUUID(), position: 51 },
        }));
        await assert.rejects(prisma.meetup_discovery_places.create({
          data: { search_id: searchId, place_id: firstIds[0], position: 1 },
        }), { code: "P2002" });

        const priorSearch = searchId;
        routingFailure = true;
        const sparseSearch = await restart(sparse, "sparse");
        assert.equal((await call("GET", search)).status, "SUPERSEDED");
        assert.deepEqual((await all()).recommendations, []);
        assert.notEqual(sparseSearch.searchId, priorSearch);
        assert.equal((await restart(sparse, "sparse")).searchId, sparseSearch.searchId);
        await call("POST", searches + "/restart", { idempotency_key: "sparse", preferences: prefs(tiny) }, 409);
        searchId = sparseSearch.searchId;
        state = await terminal("TEMPORARY_ROUTING_FAILURE");
        routingFailure = false;
        const { random_seed } = await prisma.meetup_discovery_searches.findUniqueOrThrow({ where: { id: searchId } });
        const pivot = createHash("sha256").update(random_seed).digest("hex").slice(0, 32);
        const ordered = fixtures.filter(row => row.category_id === sparse).map(row => row.id).sort();
        const afterPivot = ordered.findIndex(id => id.replaceAll("-", "") >= pivot);
        const scanOrder = afterPivot < 0 ? ordered : [...ordered.slice(afterPivot), ...ordered.slice(0, afterPivot)];
        await prisma.places.updateMany({ where: { category_id: sparse }, data: { opening_hours: null } });
        await prisma.places.updateMany({ where: { id: { in: [...scanOrder.slice(0, 7), ...scanOrder.slice(256, 311)] } },
          data: { opening_hours: "24/7" } });
        await next(state);
        state = await terminal("PARTIAL");
        assert.equal(state.resultCount, 7);
        for (const expected of [17, 27, 37, 47, 50]) {
          await next(state);
          state = await terminal();
          assert.equal(state.resultCount, expected);
        }
        assert.equal(state.status, "LIMIT_REACHED");
        assert.equal(state.batch.placeIds.length, 3);
        assert.equal(new Set((await all()).recommendations.map(row => row.placeId)).size, 50);

        searchId = (await restart(tiny)).searchId;
        state = await terminal("EXHAUSTED");
        assert.equal(state.resultCount, 4);
        assert.equal((await next(state)).status, "EXHAUSTED");
        assert.ok((await all()).recommendations.every(row => row.place.city.id === "EG-GZ"));

        searchId = (await restart(dense)).searchId;
        state = await terminal("COMPLETED");
        const orphan = await prisma.meetup_discovery_batches.create({ data: {
          search_id: searchId, request_key: "expired-lease", after_batch_id: state.latestBatchId, sequence: 2,
          input_version: (await prisma.meetup_sessions.findUniqueOrThrow({ where: { id: sessionId } })).input_version,
          status: "RUNNING", stage: "routing_started", lease_expires_at: new Date(1),
        } });
        await prisma.meetup_discovery_searches.update({ where: { id: searchId }, data: { status: "RUNNING" } });
        const recovered = await terminal("FAILED");
        assert.equal(recovered.batch.batchId, orphan.id);
        assert.equal(recovered.resultCount, 10);
        assert.equal((await all()).recommendations.length, 10);

        const staleGate = holdRouting();
        const staleBatch = await next(recovered);
        await staleGate.entered;
        const replacement = await restart(tiny);
        staleGate.release();
        const superseded = await terminal("SUPERSEDED");
        assert.equal(superseded.batch.batchId, staleBatch.batch.batchId);
        assert.equal(superseded.batch.status, "CANCELLED");
        assert.equal(superseded.resultCount, 10);
        assert.deepEqual((await all()).recommendations, []);
        searchId = replacement.searchId;
        assert.equal((await terminal("EXHAUSTED")).resultCount, 4);

        await delay(30);
        assert.deepEqual(observerEvents, []);
        for (const stage of discoveryStages) {
          assert.ok(ownerEvents.some(event => event.stage === stage), stage);
        }
        assert.ok(ownerEvents.some(event => event.geometry?.some(region => region.cityId === "EG-C")));
        assert.ok(ownerEvents.every(event => event.searchId && event.batchId && event.sessionId === sessionId &&
          !("percentage" in event)));
      } finally {
        for (const socket of sockets) socket.disconnect();
        bindChatEmitter(null);
        await io.close();
      }
    });
  } finally {
    await prisma.groups.deleteMany({ where: { id: groupId } });
    await prisma.users.deleteMany({ where: { id: { in: Object.values(ids) } } });
    await prisma.places.deleteMany({ where: { category_id: { in: categories } } });
    await prisma.place_categories.deleteMany({ where: { id: { in: categories } } });
    await prisma.$disconnect();
    await deleteApp(firebase);
  }
});
