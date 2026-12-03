import assert from "node:assert/strict";
import { randomInt, randomUUID } from "node:crypto";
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
import { MeetupSessionRepository } from "../src/repositories/meetups/meetup-session.repository.js";
import { MeetupCandidateFilterService } from "../src/services/meetups/meetup-candidate-filter.service.js";
import { defaultMeetupPreferences } from "../src/types/meetups/meetup-preferences.js";
import { discoveryStages, type DiscoveryEvent } from "../src/types/meetups/meetup-discovery.js";
import type { PublicMeetupRecommendation } from "../src/types/meetups/meetup-result.js";
import type { MeetupContour } from "../src/services/meetups/meetup-network-search.service.js";
import { isolatedDatabase } from "./support/isolated-database.js";
import { clearFixtureAccounts, createFixtureGroups, createFixturePlaces } from "./support/meetups-v2-fixtures.js";
import { allowMeetupFixtureCategories, mockMeetupFixtureRouting, meetupFixtureGraph, removeMeetupFixtureCategories }
  from "./support/meetup-routing-fixture.js";
import { responseAssertion, withApi, type OpenApi } from "./support/http-fixture.js";

type State = {
  searchId: string; status: string; latestBatchId: string; resultCount: number; inputVersion: number;
  batch: { batchId: string; status: string; placeIds: string[]; inputVersion: number; failureCode: string | null };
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
  let failScan = false;
  const scan = MeetupCandidateFilterService.prototype.withinSharedArea;
  t.mock.method(MeetupCandidateFilterService.prototype, "withinSharedArea", async function (
    this: MeetupCandidateFilterService, ...args: Parameters<typeof scan>
  ) {
    if (failScan) throw new Error("Catalog fixture failure");
    return scan.apply(this, args);
  });
  let routeGate: { entered: () => void; wait: Promise<void> } | undefined;
  const { matrices: routing } = mockMeetupFixtureRouting(t, {
    beforeMatrix: async () => {
      const gate = routeGate;
      if (!gate) return;
      routeGate = undefined;
      gate.entered();
      await gate.wait;
    },
    unavailable: () => routingFailure,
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
    await createFixtureGroups([{ id: groupId, name: "Incremental fixture", owner: ids.owner, members: [ids.observer] }]);
    await prisma.place_categories.createMany({ data: categories.map(id => ({
      id, name_en: "Incremental fixture", name_ar: "اختبار", category_group_id: "activities", icon_key: "test", map_pin_asset_key: "test",
    })) });
    await allowMeetupFixtureCategories(categories);
    for (let index = 0; index < fixtures.length; index += 200) {
      await prisma.$transaction(tx => createFixturePlaces(tx, fixtures.slice(index, index + 200)));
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
        if (response.ok && path !== "/api/outings") assert.equal(response.headers.get("cache-control"), "private, no-store");
        return response.ok ? payload.data : payload;
      }
      const prefs = (categoryId: string) => ({ ...defaultMeetupPreferences(), cityIds: [categoryId === tiny ? "EG-GZ" : "EG-C"],
        categoryIds: [categoryId], requireOpenAtMeetupTime: true, plannedMeetupAt: "2026-12-03T18:00:00Z",
      });
      async function terminal(expected?: string) {
        const deadline = performance.now() + 20_000;
        while (performance.now() < deadline) {
          const result = await call("GET", search);
          if (result.status !== "RUNNING") {
            if (expected) assert.equal(result.status, expected, JSON.stringify(result));
            return result;
          }
          // Poll within the API's shared request budget on slower fixture hosts.
          await delay(300);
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
        return {
          async waitForMatrix() {
            const timeout = new AbortController();
            try {
              await Promise.race([entered.promise, delay(15_000, undefined, { signal: timeout.signal }).then(async () => {
                assert.fail("The fixture never reached the matrix stage. Last state " + JSON.stringify(await call("GET", search)));
              })]);
            } finally {
              timeout.abort();
            }
          },
          release: () => { routeGate = undefined; released.resolve(); },
        };
      }

      try {
        sessionId = (await call<{ id: string }>("POST", "/api/groups/{groupId}/smart-meetup")).id;
        await call("PUT", session + "/preferences", prefs(dense));
        const startLocation = session + "/my-starting-location";
        const setPoint = async (mode: string, latitude = 30.04, token: keyof typeof ids = "owner") => {
          const versions = await call<{ consent_policy_version: string; routing_consent_policy_version: string }>(
            "GET", startLocation, undefined, 200, token);
          return call("PUT", startLocation, {
            location_source: "MANUAL_POINT", latitude, longitude: 31.22, transportation_mode: mode,
            consent_policy_version: versions.consent_policy_version,
            routing_consent_policy_version: versions.routing_consent_policy_version,
          }, 200, token);
        };
        await setPoint("CAR");
        await setPoint("BICYCLE", 30.06, "observer");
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
        await firstGate.waitForMatrix();
        const coverage = await call<{ networks: unknown[]; contours: MeetupContour[] }>(
          "GET", search + expansion, undefined, 200, "owner", selector);
        assert.deepEqual(coverage.networks, []);
        assert.ok(coverage.contours.length >= 1);
        assert.equal(coverage.contours[0].sharedGeometry, null);
        assert.deepEqual(coverage.contours[0].participantRegions.map(region => region.participantId), [ids.owner]);
        await call("GET", search + expansion, undefined, 404, "observer", selector);
        await call("GET", search + expansion, undefined, 404, "owner", "?batch_id=" + randomUUID());
        await next(started, "too-early", 409);
        await call("GET", search, undefined, 404, "observer");
        firstGate.release();
        let state = await terminal("COMPLETED");
        assert.ok(routing.mock.callCount() >= 1);
        assert.equal(state.resultCount, 10);
        const firstIds = state.batch.placeIds;
        calculationId = state.batch.batchId;
        await call("GET", session + "/calculations/{calculationId}", undefined, 404, "observer");
        const firstBatch = await call("GET", search + "/results", undefined, 200, "owner", "?batch_id=" + state.batch.batchId);
        assert.deepEqual(firstBatch.recommendations.map(row => row.placeId), firstIds);
        assert.ok(firstBatch.recommendations.every(row => row.myTravelTimeSeconds === 100 &&
          row.routingMetrics === undefined &&
          row.travelEstimates.every(estimate =>
            estimate.participant_id === ids.owner && estimate.routing_graph_version === meetupFixtureGraph)));
        assert.equal((await call("POST", searches, startKey, 202)).batch.batchId, state.batch.batchId);

        owner.disconnect();
        assert.equal((await call("GET", searches + "/current")).searchId, searchId);
        assert.deepEqual((await all()).recommendations.map(row => row.placeId), firstIds);
        const reconnected = once(owner, "connect");
        owner.connect();
        await reconnected;
        assert.equal((await owner.timeout(2000).emitWithAck("meetup:join", { sessionId })).ok, true);

        routingFailure = true;
        const blockedRouting = holdRouting();
        const failed = await next(state, "failed");
        await blockedRouting.waitForMatrix();
        blockedRouting.release();
        state = await terminal();
        assert.ok(["FAILED", "TEMPORARY_ROUTING_FAILURE"].includes(state.status), state.status);
        assert.equal(state.batch.failureCode, "MATRIX_PARTIAL");
        assert.equal(state.resultCount, 10);
        const withUnavailable = await all();
        const preserved = withUnavailable.recommendations.map(row => row.placeId);
        assert.deepEqual(preserved, firstIds);
        assert.equal((await next({ ...state, latestBatchId: started.latestBatchId }, "failed")).batch.batchId, failed.batch.batchId);
        routingFailure = false;

        const secondGate = holdRouting();
        const pending = await next(state, "cancel");
        await secondGate.waitForMatrix();
        const groupSession = { sessionId, searchId };
        sessionId = (await call<{ id: string }>("POST", "/api/smart-meetups/standalone")).id;
        await call("PUT", session + "/preferences", prefs(dense));
        await setPoint("MOTORCYCLE");
        const standaloneGate = holdRouting();
        searchId = (await call<State>("POST", searches, { idempotency_key: "independent" }, 202)).searchId;
        const standaloneSession = { sessionId, searchId };
        await standaloneGate.waitForMatrix();
        ({ sessionId, searchId } = groupSession);
        const cancelBody = { batch_id: pending.batch.batchId };
        const cancelled = await call("POST", search + "/cancel", cancelBody);
        assert.equal(cancelled.status, "CANCELLED");
        assert.equal(cancelled.batch.batchId, pending.batch.batchId);
        assert.deepEqual((await all()).recommendations.map(row => row.placeId), preserved);
        secondGate.release();
        standaloneGate.release();
        ({ sessionId, searchId } = standaloneSession);
        const independentlyCommitted = await terminal("COMPLETED");
        assert.equal(independentlyCommitted.resultCount, 10);
        ({ sessionId, searchId } = groupSession);
        state = await terminal("CANCELLED");
        assert.equal(state.resultCount, 10);
        const repeatedCancel = await call("POST", search + "/cancel", cancelBody);
        assert.equal(repeatedCancel.batch.batchId, pending.batch.batchId);
        assert.equal(repeatedCancel.batch.status, "CANCELLED");

        // A V2 search is pinned to the accepted input version. New location inputs
        // require a new search and cannot read or hand off old position rows.
        await setPoint("WALKING", 30.05);
        const updated = await all();
        assert.ok(updated.inputVersion > updated.batch.inputVersion);
        assert.equal(updated.status, "SUPERSEDED");
        assert.deepEqual(updated.recommendations, []);
        const retained = await call<State & { calculation: { inputVersion: number } }>(
          "GET", session + "/calculations/{calculationId}");
        assert.ok(retained.calculation.inputVersion < retained.inputVersion);
        assert.deepEqual(retained.recommendations, []);
        searchId = (await restart(dense)).searchId;
        state = await terminal("COMPLETED");
        assert.equal(state.resultCount, 10);
        assert.ok((await all()).recommendations.every(row => row.myTravelTimeSeconds === 200));
        const lastOrigins = routing.mock.calls.at(-1)?.arguments[0] ?? [];
        assert.equal(lastOrigins.length, 2);
        assert.equal(lastOrigins.find(origin => origin.id === ids.owner)?.origin?.latitude, 30.05);
        calculationId = state.batch.batchId;
        const newFirst = state.batch.placeIds;
        const selected = newFirst[0];
        const outingBody = {
          title: "Fixture handoff", group_id: groupId, create_request_key: randomUUID(),
          scheduled_at: new Date(Date.now() + 24 * 60 * 60_000).toISOString(), vote_deadline_hours: 3,
          location_place_id: selected, location_name: "Fixture venue",
          smart_meetup_selection: { session_id: sessionId, calculation_id: calculationId, place_ids: [selected] },
        };
        const outing = await call<{ id: string; location_place_id: string }>("POST", "/api/outings", outingBody, 201);
        assert.equal(outing.location_place_id, selected);
        assert.equal((await call<{ id: string }>("POST", "/api/outings", outingBody, 201)).id, outing.id);
        for (let expected = 20; expected <= 40; expected += 10) {
          await next(state);
          state = await terminal("COMPLETED");
          assert.equal(state.resultCount, expected);
        }
        const finalGate = holdRouting();
        const beforeLast = state;
        const last = await next(state, "last");
        await finalGate.waitForMatrix();
        const [repeated] = await Promise.all([next(state, "last"), next(state, "competing", 409)]);
        assert.equal(repeated.batch.batchId, last.batch.batchId);
        await call("POST", search + "/cancel", cancelBody, 404);
        finalGate.release();
        state = await terminal("LIMIT_REACHED");
        assert.equal(state.resultCount, 50);
        const full = await all();
        assert.equal(full.recommendations.length, 50);
        assert.equal(new Set(full.recommendations.map(row => row.placeId)).size, 50);
        const originalPinIds = full.recommendations.map(row => row.placeId);
        assert.equal(full.recommendations.filter(row => row.discoveryBatchId === calculationId).length, 10);
        await prisma.$transaction(async tx => {
          await tx.$executeRaw`
            UPDATE meetup_calculations SET expires_at = '1970-01-01'::timestamptz, shared_area = NULL, status = 'stale'
            WHERE id = ${calculationId}::uuid AND meetup_session_id = ${sessionId}::uuid
          `;
          await tx.$executeRaw`
            DELETE FROM meetup_travel_estimates e USING meetup_recommendations r
            WHERE e.recommendation_id = r.id AND r.calculation_id = ${calculationId}::uuid
          `;
        });
        const retainedPins = await all();
        assert.deepEqual(retainedPins.recommendations.map(row => row.placeId), originalPinIds);
        assert.ok(retainedPins.recommendations.filter(row => row.discoveryBatchId === calculationId)
          .every(row => row.myTravelTimeSeconds === null && row.myRoadDistanceMeters === null && row.routingMetrics === undefined &&
            row.travelEstimates.every(estimate => estimate.routing_graph_version === null && estimate.status !== "REACHABLE")));
        const moved = retainedPins.recommendations[0];
        await prisma.places.update({ where: { id: moved.placeId }, data: { latitude: moved.place.latitude + 0.001 } });
        const revalidated = await all();
        assert.deepEqual(revalidated.recommendations.map(row => row.placeId), originalPinIds.slice(1));
        assert.equal(revalidated.resultCount, 50);
        assert.equal((await next(beforeLast, "last")).batch.batchId, state.batch.batchId);
        assert.equal((await next(state)).status, "LIMIT_REACHED");
        const existing = await prisma.meetup_discovery_results.findFirstOrThrow({ where: { search_id: searchId } });
        await assert.rejects(prisma.meetup_discovery_results.create({
          data: { ...existing, position: 51 },
        }));
        await assert.rejects(prisma.meetup_discovery_results.create({
          data: existing,
        }), { code: "P2002" });

        const priorSearch = searchId;
        const sparseSearch = await restart(sparse, "sparse");
        const supersededSearch = await call<State>("GET", search);
        assert.equal(supersededSearch.status, "SUPERSEDED");
        assert.deepEqual(supersededSearch.batch.placeIds, []);
        assert.deepEqual((await all()).recommendations, []);
        assert.notEqual(sparseSearch.searchId, priorSearch);
        assert.equal((await restart(sparse, "sparse")).searchId, sparseSearch.searchId);
        await call("POST", searches + "/restart", { idempotency_key: "sparse", preferences: prefs(tiny) }, 409);
        searchId = sparseSearch.searchId;
        state = await terminal("COMPLETED");
        assert.equal(state.resultCount, 10);
        for (let attempt = 0; attempt < 10 && state.status !== "LIMIT_REACHED"; attempt++) {
          const previousCount = state.resultCount;
          await next(state);
          state = await terminal();
          assert.equal(state.resultCount, previousCount + state.batch.placeIds.length);
        }
        assert.equal(state.status, "LIMIT_REACHED");
        assert.equal(new Set((await all()).recommendations.map(row => row.placeId)).size, 50);

        searchId = (await restart(tiny)).searchId;
        state = await terminal("EXHAUSTED");
        assert.equal(state.resultCount, 4);
        assert.equal((await next(state)).status, "EXHAUSTED");
        assert.ok((await all()).recommendations.every(row => row.place.city.id === "EG-GZ"));

        searchId = (await restart(dense)).searchId;
        state = await terminal("COMPLETED");
        const orphan = await prisma.meetup_discovery_batches.create({ data: {
          search_id: searchId, request_key: "expired-lease", previous_batch_id: state.latestBatchId, sequence: 2,
          status: "running", stage: "routing_started", lease_token: randomUUID(), lease_expires_at: new Date(1),
        } });
        await prisma.meetup_discovery_searches.update({ where: { id: searchId }, data: { status: "running" } });
        const recovered = await terminal("FAILED");
        assert.equal(recovered.batch.batchId, orphan.id);
        assert.equal(recovered.resultCount, 10);
        assert.equal((await all()).recommendations.length, 10);

        failScan = true;
        await next(recovered);
        const workerFailed = await terminal("FAILED");
        assert.equal(workerFailed.resultCount, 10);
        assert.equal((await all()).recommendations.length, 10);
        failScan = false;

        const staleGate = holdRouting();
        const staleBatch = await next(workerFailed);
        await staleGate.waitForMatrix();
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
        for (const stage of discoveryStages.filter(stage => stage !== "search_deadline_reached")) {
          assert.ok(ownerEvents.some(event => event.stage === stage), stage);
        }
        assert.ok(ownerEvents.every(event => event.searchId && event.batchId && event.sessionId === sessionId &&
          !("percentage" in event) && !("geometry" in event)));

        await prisma.meetup_sessions.update({ where: { id: sessionId }, data: { expires_at: new Date(1) } });
        await new MeetupSessionRepository().cleanupExpired();
        const expired = await prisma.meetup_discovery_searches.findUniqueOrThrow({ where: { id: searchId } });
        assert.ok(["superseded", "expired"].includes(expired.status));
        assert.equal(await prisma.meetup_discovery_results.count({ where: { search_id: searchId } }), 4);
      } finally {
        for (const socket of sockets) socket.disconnect();
        bindChatEmitter(null);
        await io.close();
      }
    });
  } finally {
    await prisma.outings.deleteMany({ where: { created_by: ids.owner, group_id: groupId } });
    await prisma.groups.deleteMany({ where: { id: groupId } });
    await clearFixtureAccounts(Object.values(ids));
    await prisma.places.deleteMany({ where: { category_id: { in: categories } } });
    await removeMeetupFixtureCategories(categories);
    await prisma.place_categories.deleteMany({ where: { id: { in: categories } } });
    await prisma.$disconnect();
    await deleteApp(firebase);
  }
});
