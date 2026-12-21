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
import { isolatedDatabase } from "./support/isolated-database.js";
import { clearFixtureAccounts, createFixtureGroups, createFixtureOutings, createFixturePlaces } from "./support/meetups-v2-fixtures.js";
import { allowMeetupFixtureCategories, removeMeetupFixtureCategories }
  from "./support/meetup-routing-fixture.js";
import { responseAssertion, withApi, type OpenApi } from "./support/http-fixture.js";

type State = {
  searchId: string; status: string; latestBatchId: string; resultCount: number; inputVersion: number;
  canManage: boolean; preferences: ReturnType<typeof defaultMeetupPreferences> | null;
  batch: { batchId: string; status: string; placeIds: string[]; inputVersion: number; failureCode: string | null };
  recommendations: PublicMeetupRecommendation[];
};
const session = "/api/smart-meetups/{sessionId}";
const searches = session + "/searches";
const search = searches + "/{searchId}";

test("served Swagger shares canonical incremental results and keeps private search controls scoped", {
  skip: !isolatedDatabase, timeout: 120_000,
}, async t => {
  process.env.RATE_MEETUP_BURST = "100";
  process.env.RATE_SESSION_BURST = "100";
  process.env.RATE_REST_BURST = "200";
  const ids: Record<string, string> = { owner: randomUUID(), observer: randomUUID(), outsider: randomUUID() };
  const peers = Array.from({ length: 8 }, (_, i) => "peer" + i);
  for (const token of peers) ids[token] = randomUUID();
  const members = ["owner", "observer", ...peers];
  let scans = 0;
  const groupId = randomUUID();
  const categories = [randomUUID(), randomUUID(), randomUUID()];
  const [dense, sparse, tiny] = categories;
  const firebase = initializeApp({ projectId: "demo-yalla-incremental" });
  t.mock.method(getAuth(firebase), "verifyIdToken", async (token: keyof typeof ids) => ({
    uid: ids[token], firebase: { sign_in_provider: "custom" },
  }));
  let failScan = false;
  let scanGate: { entered: () => void; wait: Promise<void> } | undefined;
  const scan = MeetupCandidateFilterService.prototype.withinSharedArea;
  t.mock.method(MeetupCandidateFilterService.prototype, "withinSharedArea", async function (
    this: MeetupCandidateFilterService, ...args: Parameters<typeof scan>
  ) {
    scans++;
    const gate = scanGate;
    if (gate) {
      scanGate = undefined;
      gate.entered();
      await gate.wait;
    }
    if (failScan) throw new Error("Catalog fixture failure");
    return scan.apply(this, args);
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
      id, name, phone: "+201" + (index % 10) + randomInt(10000000, 99999999),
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
      function holdScan() {
        const entered = Promise.withResolvers<void>();
        const released = Promise.withResolvers<void>();
        scanGate = { entered: () => entered.resolve(), wait: released.promise };
        return {
          async waitForScan() {
            const timeout = new AbortController();
            try {
              await Promise.race([entered.promise, delay(15_000, undefined, { signal: timeout.signal }).then(async () => {
                assert.fail("The fixture never reached the candidate stage. Last state " + JSON.stringify(await call("GET", search)));
              })]);
            } finally {
              timeout.abort();
            }
          },
          release: () => { scanGate = undefined; released.resolve(); },
        };
      }

      try {
        sessionId = (await call<{ id: string }>("POST", "/api/groups/{groupId}/smart-meetup")).id;
        await call("PUT", session + "/preferences", prefs(dense));
        const startLocation = session + "/my-starting-location";
        const setPoint = async (latitude = 30.04, token: keyof typeof ids = "owner", longitude = 31.22) => {
          const versions = await call<{ consent_policy_version: string; routing_consent_policy_version: string }>(
            "GET", startLocation, undefined, 200, token);
          return call("PUT", startLocation, {
            location_source: "MANUAL_POINT", latitude, longitude,
            consent_policy_version: versions.consent_policy_version,
            routing_consent_policy_version: versions.routing_consent_policy_version,
          }, 200, token);
        };
        await setPoint();
        await setPoint(30.06, "observer");
        for (const [index, socket] of sockets.entries()) {
          for (const stage of discoveryStages) socket.on("smart_meetup:" + stage, event =>
            (index === 0 ? ownerEvents : observerEvents).push(event));
          const connected = once(socket, "connect");
          socket.connect();
          await connected;
          assert.equal((await socket.timeout(2000).emitWithAck("meetup:join", { sessionId })).ok, true);
        }

        const startKey = { idempotency_key: "start", search_preferences: { categoryIds: [dense] } };
        const firstGate = holdScan();
        const [started, duplicate] = await Promise.all([
          call("POST", searches, startKey, 202), call("POST", searches, startKey, 202),
        ]);
        searchId = started.searchId;
        assert.equal(duplicate.searchId, searchId);
        assert.equal(duplicate.batch.batchId, started.batch.batchId);
        await firstGate.waitForScan();
        await next(started, "too-early", 409);
        assert.equal((await call("GET", search, undefined, 200, "observer")).canManage, false);
        await call("GET", search, undefined, 403, "outsider");
        firstGate.release();
        let state = await terminal("COMPLETED");
        assert.equal(state.resultCount, 10);
        const firstIds = state.batch.placeIds;
        calculationId = state.batch.batchId;
        const firstBatch = await call("GET", search + "/results", undefined, 200, "owner", "?batch_id=" + state.batch.batchId);
        assert.deepEqual(firstBatch.recommendations.map(row => row.placeId), firstIds);
        assert.ok(firstBatch.recommendations.every(row => row.geographicMetrics === undefined));
        assert.equal(firstBatch.canManage, true);
        const observerResult = await call("GET", search + "/results", undefined, 200, "observer");
        assert.equal(observerResult.canManage, false);
        assert.equal(observerResult.preferences, null);
        assert.deepEqual(observerResult.recommendations, firstBatch.recommendations);
        const observerCalculation = await call("GET", session + "/calculations/{calculationId}", undefined, 200, "observer");
        assert.deepEqual(observerCalculation.recommendations, firstBatch.recommendations);
        assert.equal((await call("GET", searches + "/current", undefined, 200, "observer")).searchId, searchId);
        await call("GET", search + "/results", undefined, 403, "outsider");
        assert.equal((await call("POST", searches, startKey, 202)).batch.batchId, state.batch.batchId);

        owner.disconnect();
        assert.equal((await call("GET", searches + "/current")).searchId, searchId);
        assert.deepEqual((await all()).recommendations.map(row => row.placeId), firstIds);
        const reconnected = once(owner, "connect");
        owner.connect();
        await reconnected;
        assert.equal((await owner.timeout(2000).emitWithAck("meetup:join", { sessionId })).ok, true);

        const preserved = firstIds;

        const secondGate = holdScan();
        const pending = await next(state, "cancel");
        await secondGate.waitForScan();
        const cancelBody = { batch_id: pending.batch.batchId };
        await call("POST", search + "/cancel", cancelBody, 403, "observer");
        const cancelled = await call("POST", search + "/cancel", cancelBody);
        assert.equal(cancelled.status, "CANCELLED");
        assert.equal(cancelled.batch.batchId, pending.batch.batchId);
        assert.deepEqual((await all()).recommendations.map(row => row.placeId), preserved);
        secondGate.release();
        state = await terminal("CANCELLED");
        assert.equal(state.resultCount, 10);
        const repeatedCancel = await call("POST", search + "/cancel", cancelBody);
        assert.equal(repeatedCancel.batch.batchId, pending.batch.batchId);
        assert.equal(repeatedCancel.batch.status, "CANCELLED");

        // A V2 search is pinned to the accepted input version. New location inputs
        // require a new search and cannot read or hand off old position rows.
        await setPoint(30.05);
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
        const sharedMore = { idempotency_key: "shared-more", after_batch_id: state.latestBatchId };
        const appended = await call("POST", search + "/more", sharedMore, 202, "observer");
        assert.equal(appended.canManage, false);
        assert.equal((await call("POST", search + "/more", sharedMore, 202, "observer")).batch.batchId,
          appended.batch.batchId);
        await call("POST", search + "/more", sharedMore, 409);
        state = await terminal("COMPLETED");
        assert.equal(state.resultCount, 20);
        assert.deepEqual((await call("GET", search + "/results", undefined, 200, "observer")).recommendations,
          (await all()).recommendations);
        for (let expected = 30; expected <= 40; expected += 10) {
          await next(state);
          state = await terminal("COMPLETED");
          assert.equal(state.resultCount, expected);
        }
        const finalGate = holdScan();
        const beforeLast = state;
        const last = await next(state, "last");
        await finalGate.waitForScan();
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
        assert.ok(retainedPins.recommendations.every(row => row.geographicMetrics === undefined));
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
          status: "running", stage: "candidates_selected", lease_token: randomUUID(), lease_expires_at: new Date(1),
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

        const staleGate = holdScan();
        const staleBatch = await next(workerFailed);
        await staleGate.waitForScan();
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
        assert.ok(observerEvents.some(event => event.stage === "batch_results_ready" && event.batchId === started.batch.batchId));
        assert.ok(observerEvents.every(event => event.stage === "batch_results_ready" || event.batchId === appended.batch.batchId));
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

        await prisma.group_members.createMany({ data: peers.map(token => ({ group_id: groupId, user_id: ids[token] })) });
        const [shared] = await createFixtureOutings([{ title: "Shared search", created_by: ids.owner, group_id: groupId,
          members: members.slice(1).map(token => ids[token]) }]);
        sessionId = (await call<{ id: string }>("POST", "/api/groups/{groupId}/smart-meetup", { outing_id: shared.id })).id;
        await call("PUT", session + "/preferences", prefs(dense));
        for (const token of members) await setPoint(30.0459, token, 31.236);
        assert.equal((await observer.timeout(2000).emitWithAck("meetup:join", { sessionId })).ok, true);
        const held = holdScan();
        const before = scans;
        const start = (token: string) => call("POST", searches, { idempotency_key: randomUUID() }, 202, token);
        const requests = await Promise.all(members.map(start));
        searchId = requests[0].searchId;
        assert.equal(new Set(requests.map(row => row.searchId)).size, 1);
        assert.equal(requests.filter(row => row.canManage).length, 1);
        await held.waitForScan();
        held.release();
        const final = await terminal("COMPLETED");
        const delivered = await Promise.all(members.map(token => call("GET", search + "/results", undefined, 200, token)));
        for (const row of delivered) assert.deepEqual(row.recommendations.map(p => p.placeId), final.batch.placeIds);
        assert.equal(final.batch.placeIds.length, 10);
        assert.equal((await start(members[requests.findIndex(row => !row.canManage)])).searchId, searchId);
        assert.equal(scans - before, 1);
        assert.ok(observerEvents.some(e => e.searchId === searchId && e.stage === "recommendations_ranking"));
        await call("GET", search + "/results", undefined, 403, "outsider");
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
