import assert from "node:assert/strict";
import { randomInt, randomUUID } from "node:crypto";
import { test } from "node:test";
import { performance } from "node:perf_hooks";
import { once } from "node:events";
import { deleteApp, initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { io as connectSocket } from "socket.io-client";
import { prisma } from "../src/config/database.js";
import { routingCapabilities } from "../src/types/users/transportation.types.js";
import { CurrentUserLocationPreferencesUseCase } from "../src/usecases/users/location-privacy.usecases.js";
import { responseAssertion, withApi, type OpenApi } from "./support/http-fixture.js";
import { isolatedDatabase } from "./support/isolated-database.js";
import { createFixtureGroups } from "./support/meetups-v2-fixtures.js";
import { metricsText } from "../src/monitoring/metrics.js";
import { attachRealtime } from "../src/realtime/socket-server.js";
import { bindChatEmitter } from "../src/realtime/chat-emitter.js";

const { default: app } = await import("../src/app.js");

async function measureLocationReadPaths(baseUrl: string) {
  const legacy = ["/api/users/me/saved-locations", "/api/users/me/default-starting-location"];
  const cases = [
    { name: "legacy saved reads", paths: legacy },
    { name: "legacy saved and preference reads", paths: [...legacy, "/api/users/me/location-privacy", "/api/users/me/transportation-preferences"] },
    { name: "cuser aggregate", paths: ["/api/users/cuser/locations"] },
  ];
  const measure = async (requests: string[]) => {
    const engine = () => {
      const metrics = metricsText();
      const read = (unit: string) => Number(metrics.match(
        new RegExp(`^yalla_db_engine_query_seconds_${unit}\\{[^}]*\\} (.*)$`, "m"),
      )?.[1] ?? 0);
      return { count: read("count"), milliseconds: read("sum") * 1000 };
    };
    const before = engine();
    const start = performance.now();
    await Promise.all(requests.map(async path => {
      const response = await fetch(baseUrl + path, { headers: { authorization: "Bearer member" } });
      assert.equal(response.status, 200);
      await response.arrayBuffer();
    }));
    const elapsed = performance.now() - start;
    const after = engine();
    return { elapsed, queries: after.count - before.count, databaseMs: after.milliseconds - before.milliseconds };
  };
  for (const entry of cases) await measure(entry.paths);
  const samples = 20;
  const runs: Awaited<ReturnType<typeof measure>>[][] = cases.map(() => []);
  for (let sample = 0; sample < samples; sample++) {
    for (const offset of cases.keys()) {
      const index = (sample + offset) % cases.length;
      runs[index]!.push(await measure(cases[index]!.paths));
    }
  }
  return runs.map((run, index) => {
    const latencies = run.map(row => row.elapsed).sort((a, b) => a - b);
    const round = (value: number) => Number(value.toFixed(2));
    return {
      path: cases[index]!.name,
      samples, requestsPerRead: cases[index]!.paths.length,
      p50Ms: round(latencies[Math.ceil(samples * .50) - 1]!),
      p95Ms: round(latencies[Math.ceil(samples * .95) - 1]!),
      meanEngineQueries: round(run.reduce((sum, row) => sum + row.queries, 0) / samples),
      meanEngineMs: round(run.reduce((sum, row) => sum + row.databaseMs, 0) / samples),
    };
  });
}

test("cuser location routes are registered and require a verified user", async () => {
  await withApi(app, async url => {
    const openApi = await (await fetch(url + "/api-docs/openapi.json")).json() as OpenApi;
    const user = "/api/users/cuser";
    const collection = user + "/locations";
    const preferences = user + "/location-preferences";
    const group = "/api/groups/{groupId}/cuser/location-privacy";
    const operations = [
      ["GET", collection], ["POST", collection], ["GET", collection + "/{locationId}"],
      ["PATCH", collection + "/{locationId}"], ["DELETE", collection + "/{locationId}"],
      ["PUT", collection + "/default"], ["GET", preferences], ["PATCH", preferences],
      ["PUT", preferences + "/transportation"], ["PUT", preferences + "/privacy"],
      ["PUT", preferences + "/private-routing"], ["GET", user + "/group-location-privacy"],
      ["GET", preferences + "/private-routing/excluded-groups"],
      ["PUT", preferences + "/private-routing/excluded-groups/{groupId}"],
      ["DELETE", preferences + "/private-routing/excluded-groups/{groupId}"],
      ["GET", group], ["PUT", group], ["DELETE", group],
    ];
    for (const [method, path] of operations) {
      const operation = openApi.paths[path]?.[method.toLowerCase()];
      assert.ok(operation, `${method} ${path} missing from OpenAPI`);
      assert.deepEqual(operation.security, [{ bearerAuth: [] }]);
      const response = await fetch(url + path.replace(/\{(groupId|locationId)\}/, randomUUID()), { method });
      assert.equal(response.status, 401);
      responseAssertion(openApi, operation, 401, "application/json", await response.json());
    }
  });
});

test("cuser settings enforce default, ownership, membership, and reconciliation invariants", {
  skip: !isolatedDatabase, timeout: 60_000,
}, async t => {
  const identities = ["owner", "member", "pending"] as const;
  type Identity = typeof identities[number];
  const ids = Object.fromEntries(identities.map(name => [name, "cuser-location-" + randomUUID()])) as Record<Identity, string>;
  const phones = Object.fromEntries(identities.map((name, i) =>
    [name, `+201${i}${randomInt(10_000_000, 99_999_999)}`])) as Record<Identity, string>;
  const firebase = initializeApp({ projectId: "demo-yalla-cuser-location-settings" });
  t.mock.method(getAuth(firebase), "verifyIdToken", async (token: Identity) => ({
    uid: ids[token], firebase: { sign_in_provider: "custom" },
  }));
  const groupId = randomUUID();
  const locations = "/api/users/cuser/locations";
  const preferences = "/api/users/cuser/location-preferences";
  const groups = "/api/users/cuser/group-location-privacy";
  const group = "/api/groups/{groupId}/cuser/location-privacy";
  try {
    await prisma.users.createMany({ data: identities.map(name => ({ id: ids[name], name, phone: phones[name] })) });
    await createFixtureGroups([{ id: groupId, name: "Fixture group", owner: ids.owner, members: [ids.member] }]);
    await prisma.group_invitations.create({ data: {
      group_id: groupId, invitee_user_id: ids.pending, invited_by_user_id: ids.owner, status: "pending",
      invited_phone: phones.pending, expires_at: new Date(Date.now() + 60_000),
    } });
    await withApi(app, async (url, server) => {
      const spec = await (await fetch(url + "/api-docs/openapi.json")).json() as OpenApi;
      async function call(
        method: string, path: string, status: number, identity: Identity, body?: unknown, resourceId?: string,
      ) {
        const actual = path.replace("{groupId}", groupId).replace(/\{(?:locationId|sessionId)\}/, resourceId ?? randomUUID());
        const response = await fetch(url + actual, {
          method,
          headers: {
            authorization: "Bearer " + identity,
            ...(body && { "content-type": "application/json" }),
          },
          body: body === undefined ? undefined : JSON.stringify(body),
        });
        const payload = await response.json();
        assert.equal(response.status, status, `${method} ${path}`);
        responseAssertion(spec, spec.paths[path][method.toLowerCase()], status, "application/json", payload);
        if (response.ok) assert.equal(response.headers.get("cache-control"), "private, no-store");
        return payload.data;
      }
      const before = await call("GET", locations, 200, "member");
      assert.deepEqual(before.locations, []);
      assert.equal(before.defaultLocationId, null);
      assert.equal(before.defaultTransportation, "CAR");
      assert.equal(before.globalPrivacy, "APPROXIMATE");
      assert.equal(before.privateRoutingEnabled, false);
      assert.equal(before.locationOnboardingCompleted, false);
      const input = { name: "Downtown", type: "HOME", latitude: 30, longitude: 31, setAsDefault: false };
      await call("POST", locations, 400, "member", { ...input, user_id: ids.owner });
      const first = await call("POST", locations, 201, "member", input);
      assert.equal(first.is_default, true);
      assert.equal(first.name, "Downtown");
      const second = await call("POST", locations, 201, "member", { ...input, name: "Office", type: "WORK" });
      assert.equal(second.is_default, false);
      await call("GET", locations + "/{locationId}", 404, "owner", undefined, first.id);
      await call("PATCH", locations + "/{locationId}", 404, "owner", { name: "forbidden" }, first.id);
      assert.equal((await call("GET", locations + "/{locationId}", 200, "member", undefined, first.id)).name, "Downtown");
      assert.equal((await call("PATCH", locations + "/{locationId}", 200, "member",
        { name: "Updated" }, first.id)).name, "Updated");
      await call("PATCH", preferences, 200, "member", { privacy: "APPROXIMATE" });
      await call("PUT", preferences + "/transportation", 200, "member", { transportation: "CAR" });
      await call("DELETE", locations + "/{locationId}", 404, "owner", undefined, first.id);
      await call("PUT", locations + "/default", 404, "owner", { locationId: first.id });
      await Promise.all([first.id, second.id, first.id, second.id].map(locationId =>
        call("PUT", locations + "/default", 200, "member", { locationId })));
      const snapshot = await call("GET", locations, 200, "member");
      assert.equal(snapshot.locations.filter((item: { is_default: boolean }) => item.is_default).length, 1);
      assert.equal(snapshot.locations[0].id, snapshot.defaultLocationId);
      assert.equal(snapshot.defaultLocation.reference_id, snapshot.defaultLocationId);
      assert.equal(snapshot.locationOnboardingCompleted, true);
      if (process.env.YALLA_BENCHMARK_LOCATION_SETTINGS === "1") {
        t.diagnostic(JSON.stringify(await measureLocationReadPaths(url)));
      }
      await assert.rejects(prisma.default_starting_locations.delete({ where: { user_id: ids.member } }));
      const remaining = snapshot.defaultLocationId === first.id ? second.id : first.id;
      const afterDelete = await call("DELETE", locations + "/{locationId}", 200, "member", undefined, snapshot.defaultLocationId);
      assert.equal(afterDelete.defaultLocationId, remaining);
      const empty = await call("DELETE", locations + "/{locationId}", 200, "member", undefined, remaining);
      assert.equal(empty.defaultLocationId, null);
      assert.equal((await call("GET", preferences, 200, "member")).locationOnboardingCompleted, false);

      assert.deepEqual((await call("GET", groups, 200, "pending")).groups, []);
      assert.equal((await call("GET", group, 200, "member")).isInherited, true);
      await call("PUT", group, 403, "pending", { privacy: "EXACT" });
      await call("PUT", group, 400, "owner", { privacy: "EXACT", user_id: ids.member });
      await call("PUT", preferences + "/transportation", 409, "member", { transportation: "METRO" });
      const configured = new CurrentUserLocationPreferencesUseCase(undefined, () =>
        routingCapabilities.map(capability => ({
          ...capability, supports_matrices: capability.mode === "WALKING" || capability.mode === "BICYCLE",
        })));
      const walking = await configured.update(ids.member, { transportation: "WALKING", expectedTransportation: "CAR" });
      assert.equal(walking.defaultTransportation, "WALKING");
      await assert.rejects(configured.update(ids.member, { transportation: "BICYCLE", expectedTransportation: "CAR" }),
        { statusCode: 409 });
      await call("PUT", preferences + "/privacy", 200, "member", { privacy: "EXACT", expectedPrivacy: "APPROXIMATE" });
      await call("PUT", preferences + "/privacy", 409, "member", { privacy: "HIDDEN", expectedPrivacy: "APPROXIMATE" });
      await call("PUT", group, 200, "member", { privacy: "HIDDEN", expectedPrivacy: "EXACT" });
      await call("PUT", group, 409, "member", { privacy: "APPROXIMATE", expectedPrivacy: "EXACT" });
      assert.equal((await call("GET", group, 200, "owner")).effectivePrivacy, "APPROXIMATE");
      assert.equal((await call("GET", groups, 200, "member")).groups[0].effectivePrivacy, "HIDDEN");
      const exclusion = preferences + "/private-routing/excluded-groups";
      await call("PUT", exclusion + "/{groupId}", 200, "member");
      assert.equal((await call("DELETE", group, 200, "member")).effectivePrivacy, "EXACT");
      assert.equal((await call("DELETE", group, 200, "member")).isInherited, true);
      assert.equal((await call("GET", exclusion, 200, "member"))[0].group_id, groupId);
      await call("DELETE", exclusion + "/{groupId}", 200, "member");
      await call("PUT", preferences + "/private-routing", 409, "member", { enabled: true });
      const consented = await call("PUT", preferences + "/private-routing", 200, "member",
        { enabled: true, consentPolicyVersion: "smart-meetup-location-v1" });
      assert.equal(consented.privateRoutingEnabled, true);
      assert.equal(consented.globalPrivacy, "EXACT");
      await call("POST", locations, 201, "member", input);
      assert.equal((await call("GET", preferences, 200, "member")).locationOnboardingCompleted, true);
      await call("PUT", group, 200, "member", { privacy: "APPROXIMATE" });
      const session = await call("POST", "/api/groups/{groupId}/smart-meetup", 200, "owner");
      const other = (view: typeof session) => view.readiness.participants.find(
        (participant: { is_self: boolean }) => !participant.is_self,
      );
      assert.equal(other(session).starting_point.accuracy_meters, 4000);

      const io = attachRealtime(server);
      const client = (token: Identity) => connectSocket(url, {
        auth: { token }, transports: ["websocket"], autoConnect: false, reconnection: false, forceNew: true,
      });
      const [ownerSocket, memberSocket, pendingSocket] = [client("owner"), client("member"), client("pending")] as const;
      const sockets = [ownerSocket, memberSocket, pendingSocket];
      try {
        await Promise.all(sockets.map(async socket => {
          const connected = once(socket, "connect", { signal: AbortSignal.timeout(5_000) });
          socket.connect();
          await connected;
        }));
        const join = (socket: typeof ownerSocket) => socket.timeout(5_000).emitWithAck("meetup:join", { sessionId: session.id });
        assert.equal((await join(ownerSocket)).ok, true);
        assert.equal((await join(pendingSocket)).error, "FORBIDDEN");
        const foreignPersonalNotices: unknown[] = [];
        for (const socket of [ownerSocket, pendingSocket]) {
          socket.on("data:changed", notice => {
            if (notice.kind === "personal_locations") foreignPersonalNotices.push(notice);
          });
        }
        const personalNotice = once(memberSocket, "data:changed", { signal: AbortSignal.timeout(5_000) });
        const meetupNotice = once(ownerSocket, "smart_meetup:readiness_changed", { signal: AbortSignal.timeout(5_000) });
        const notices = Promise.all([personalNotice, meetupNotice]);
        const update = call("PUT", group, 200, "member", { privacy: "HIDDEN" });
        const [[[personal], [meetup]]] = await Promise.all([notices, update]);
        assert.equal(personal.kind, "personal_locations");
        assert.deepEqual(Object.keys(personal).sort(), ["cursor", "kind"]);
        assert.deepEqual(foreignPersonalNotices, []);
        assert.deepEqual(Object.keys(meetup).sort(), ["changeType", "inputVersion", "sessionId"]);
        assert.equal(meetup.sessionId, session.id);
        assert.ok(meetup.inputVersion > session.input_version);
        const refreshed = await call("GET", "/api/smart-meetups/{sessionId}", 200, "owner", undefined, session.id);
        assert.equal(other(refreshed).visibility, "HIDDEN");
        assert.equal(other(refreshed).starting_point, null);
        assert.equal((await call("PUT", preferences + "/private-routing", 200, "member", { enabled: false })).privateRoutingEnabled, false);
        await prisma.group_members.delete({ where: { group_id_user_id: { group_id: groupId, user_id: ids.member } } });
        await call("GET", group, 403, "member");
        await call("DELETE", group, 403, "member");
        assert.equal(await prisma.group_location_privacy_overrides.count({ where: { group_id: groupId, user_id: ids.member } }), 0);
      } finally {
        sockets.forEach(socket => socket.disconnect());
        bindChatEmitter(null);
        await io.close();
      }
    });
  } finally {
    await prisma.groups.deleteMany({ where: { id: groupId } });
    await prisma.users.deleteMany({ where: { id: { in: Object.values(ids) } } });
    await deleteApp(firebase);
    await prisma.$disconnect();
  }
});
