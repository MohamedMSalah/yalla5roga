import assert from "node:assert/strict";
import { randomInt, randomUUID } from "node:crypto";
import { test } from "node:test";
import { deleteApp, initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import app, { swaggerCoverage } from "../src/app.js";
import { prisma } from "../src/config/database.js";
import { locationUsagePolicyVersion } from "../src/types/users/location-privacy.types.js";
import { defaultMeetupPreferences } from "../src/types/meetups/meetup-preferences.js";
import { isolatedDatabase } from "./support/isolated-database.js";
import { createFixtureGroups, createFixtureOutings, createFixturePlaces } from "./support/meetups-v2-fixtures.js";
import { responseAssertion, withApi, type OpenApi } from "./support/http-fixture.js";

const groupPath = "/api/groups/{groupId}/smart-meetup";
const sessionPath = "/api/smart-meetups/{sessionId}";
const standalonePath = "/api/smart-meetups/standalone";
const participantsPath = sessionPath + "/participants";
const participantPath = participantsPath + "/{participantId}";
const preferencesPath = sessionPath + "/preferences";
const resetPath = preferencesPath + "/reset";
const filterOptionsPath = "/api/smart-meetups/filter-options";
const locationRequestsPath = sessionPath + "/location-requests";
const searchesPath = sessionPath + "/searches";
const searchPath = searchesPath + "/{searchId}";
const operations = [
  ["POST", groupPath], ["GET", sessionPath], ["GET", sessionPath + "/readiness"],
  ["POST", sessionPath + "/refresh"], ["PATCH", preferencesPath], ["DELETE", sessionPath],
  ["GET", sessionPath + "/results"], ["POST", sessionPath + "/calculate"],
  ["GET", sessionPath + "/calculations/{calculationId}"],
  ["GET", preferencesPath], ["PUT", preferencesPath], ["POST", resetPath], ["GET", filterOptionsPath],
  ["POST", searchesPath], ["GET", searchesPath + "/current"], ["POST", searchesPath + "/restart"],
  ["GET", searchPath], ["GET", searchPath + "/results"],
  ["GET", sessionPath + "/recommendations/{placeId}/transportation"],
  ["POST", searchPath + "/more"], ["POST", searchPath + "/cancel"],
];

test("served Swagger documents every authenticated Smart Meetup operation", async () => {
  assert.deepEqual(swaggerCoverage.undocumented, []);
  assert.deepEqual(swaggerCoverage.unregistered, []);
  await withApi(app, async url => {
    const spec = await (await fetch(url + "/api-docs/openapi.json")).json() as OpenApi;
    for (const [method, path] of operations) {
      const operation = spec.paths[path][method.toLowerCase()];
      assert.deepEqual(operation.security, [{ bearerAuth: [] }]);
      const response = await fetch(url + path.replace(/\{\w+\}/g, () => randomUUID()), { method });
      assert.equal(response.status, 401);
      responseAssertion(spec, operation, 401, "application/json", await response.json());
    }
  });
});

test("served Swagger omits retired Quick Meetup routes", async () => {
  await withApi(app, async url => {
    const spec = await (await fetch(url + "/api-docs/openapi.json")).json() as OpenApi;
    for (const [method, path] of [
      ["POST", standalonePath], ["POST", participantsPath], ["GET", participantsPath],
      ["PATCH", participantPath], ["DELETE", participantPath],
    ]) {
      assert.equal(spec.paths[path], undefined);
      const response = await fetch(url + path.replace(/\{\w+\}/g, () => randomUUID()), { method });
      assert.equal(response.status, 404);
      assert.deepEqual(await response.json(), { success: false, message: "Route not found" });
    }
  });
});

test("Swagger verifies roster, privacy, concurrent initialization, scope, expiry and invalidation",
  { skip: !isolatedDatabase, timeout: 60_000 }, async t => {
  const names = ["owner", "member", "pending", "outsider"] as const;
  type Identity = typeof names[number];
  const ids = Object.fromEntries(names.map(name => [name, "meetup-" + randomUUID()])) as Record<Identity, string>;
  const phones = Object.fromEntries(names.map((name, i) => [name, `+201${i}${randomInt(10000000, 99999999)}`]));
  const firebase = initializeApp({ projectId: "demo-yalla-meetup" });
  t.mock.method(getAuth(firebase), "verifyIdToken", async (token: Identity) => ({
    uid: ids[token], firebase: { sign_in_provider: "custom" },
  }));
  const groupId = randomUUID();
  const otherGroup = randomUUID();
  const placeId = randomUUID();
  // Interior of the reviewed Maadi polygon in the Egypt fixture.
  const point = { latitude: 29.963425, longitude: 31.367917 };
  try {
    await prisma.users.createMany({ data: names.map(name => ({ id: ids[name], name, phone: phones[name] })) });
    await createFixtureGroups([
      { id: groupId, name: "Meetup fixture", owner: ids.owner, members: [ids.member] },
      { id: otherGroup, name: "Other meetup fixture", owner: ids.owner },
    ]);
    await prisma.group_invitations.create({ data: { group_id: groupId, invitee_user_id: ids.pending,
      invited_by_user_id: ids.owner, invited_phone: phones.pending, expires_at: new Date(Date.now() + 60_000), status: "pending" } });
    const outings = await createFixtureOutings([groupId, groupId, otherGroup].map(group_id => ({
      title: "Meetup fixture", group_id, created_by: ids.owner, members: group_id === groupId ? [ids.member] : [],
    })));
    const originalOutingCount = await prisma.outings.count({ where: { group_id: groupId } });
    await prisma.$transaction(tx => createFixturePlaces(tx, [{ id: placeId, name: "Catalog fixture", district: "Maadi", ...point }]));
    const saved = await prisma.saved_locations.create({ data: { ...point, user_id: ids.member,
      name: "Private home", address: "Private address", approximate_area: "Private area",
      location_type: "home", place_id: placeId, preferred_transport_mode: "METRO" } });
    await prisma.user_location_privacy.update({ where: { user_id: ids.member }, data: {
      automatic_routing_usage: true, consent_at: new Date(),
      consent_policy_version: locationUsagePolicyVersion } });

    await withApi(app, async url => {
      const spec = await (await fetch(url + "/api-docs/openapi.json")).json() as OpenApi;
      async function call(method: string, path: string, who: Identity, status = 200, body?: unknown, id = groupId) {
        const operation = spec.paths[path][method.toLowerCase()];
        const response = await fetch(url + path.replace(/\{\w+\}/, id), { method,
          headers: { authorization: "Bearer " + who, ...(body === undefined ? {} : { "content-type": "application/json" }) },
          ...(body === undefined ? {} : { body: JSON.stringify(body) }) });
        const payload = await response.json();
        assert.equal(response.status, status, `${method} ${path}: ${JSON.stringify(payload)}`);
        responseAssertion(spec, operation, status, "application/json", payload);
        if (response.ok) {
          assert.equal(response.headers.get("cache-control"), "private, no-store");
          // The map contract exposes only the approved cell center to peers.
          // Check it exactly, then reject coordinates anywhere else.
          const projection = structuredClone(payload);
          const roster = projection.data?.readiness ?? projection.data;
          for (const participant of roster?.participants ?? []) {
            if (participant.starting_point == null) continue;
            assert.equal(participant.display_name, "member");
            assert.equal(participant.is_self, false);
            assert.equal(participant.visibility, "APPROXIMATE");
            assert.deepEqual(participant.starting_point,
              { latitude: 29.975, longitude: 31.375, accuracy_meters: 4000 });
            delete participant.starting_point;
          }
          assert.doesNotMatch(JSON.stringify(projection),
            /latitude|longitude|30\.04321|31\.25432|Private home|Private address|Private area|METRO|authorization_revision|input_digest/);
        }
        return payload.data;
      }

      await call("POST", groupPath, "pending", 403);
      await call("POST", groupPath, "outsider", 403);
      await call("POST", groupPath, "member", 400, { participants: [ids.member] });
      await call("POST", groupPath, "member", 404, { outing_id: outings[2].id });
      const concurrent = await Promise.all(Array.from({ length: 6 }, () => call("POST", groupPath, "member")));
      const general = concurrent[0];
      assert.ok(concurrent.every(value => value.id === general.id && value.input_version === general.input_version));
      assert.equal(general.can_manage, true);
      assert.equal(general.calculation_status, "QUEUED");
      assert.deepEqual(general.preferences, {
        ...defaultMeetupPreferences(), countryId: general.preferences.countryId, governorateIds: [], optimization: "BALANCED",
      });
      assert.deepEqual(general.readiness, {
        intended: 2, usable: 1, requiring_setup: 1, status: "PARTIAL",
        participants: [...general.readiness.participants].map(({ display_name }: { display_name: string }) =>
          display_name === "member" ? { display_name, is_self: true, status: "READY", district: "Maadi", visibility: "APPROXIMATE", starting_point: null }
            : { display_name: "owner", is_self: false, status: "SETUP_REQUIRED", district: null,
              visibility: "APPROXIMATE", starting_point: null, request_target_user_id: ids.owner }),
      });
      assert.deepEqual(general.readiness.participants.map((p: { display_name: string }) => p.display_name).sort(), ["member", "owner"]);
      await call("POST", locationRequestsPath, "outsider", 403, { target_user_id: ids.owner }, general.id);
      await call("POST", locationRequestsPath, "member", 403, { target_user_id: ids.member }, general.id);
      assert.deepEqual(await call("POST", locationRequestsPath, "owner", 200, { target_user_id: ids.member }, general.id),
        { status: "UNAVAILABLE", retry_at: null });
      const requests = await Promise.all(Array.from({ length: 2 }, () =>
        call("POST", locationRequestsPath, "member", 200, { target_user_id: ids.owner }, general.id)));
      assert.deepEqual(requests.map(value => value.status).sort(), ["COOLDOWN", "REQUESTED"]);
      assert.ok(requests.find(value => value.status === "COOLDOWN").retry_at);
      const rows = await prisma.meetup_location_requests.findMany({ where: { requested_by: ids.member } });
      assert.equal(rows.length, 1);
      const request = rows[0];
      assert.equal(request.status, "pending");
      assert.ok(request.expires_at <= new Date(general.expires_at));
      const delivery = await prisma.notification_events.findMany({ where: {
        event_type: "meetup_location_requested", recipient_user_id: ids.owner,
      } });
      assert.equal(delivery.length, 1);
      assert.equal(delivery[0].expires_at.getTime(), request.expires_at.getTime());
      assert.equal(await prisma.notifications.count({ where: { type: "smart_meetup", user_id: ids.owner, action_required: true } }), 1);
      assert.doesNotMatch(JSON.stringify(delivery[0].payload), /latitude|longitude|Private home|Private address|Private area/);

      assert.equal((await call("POST", groupPath, "owner")).id, general.id);
      const specific = await Promise.all(outings.slice(0, 2).map(outing =>
        call("POST", groupPath, "owner", 200, { outing_id: outing.id })));
      assert.equal(new Set([general.id, ...specific.map(value => value.id)]).size, 3);
      assert.equal(await prisma.outings.count({ where: { group_id: groupId } }), originalOutingCount);

      await call("GET", sessionPath, "pending", 403, undefined, general.id);
      assert.deepEqual(await call("GET", preferencesPath, "owner", 200, undefined, general.id), general.preferences);
      await call("PUT", preferencesPath, "owner", 403, { ...general.preferences, cityIds: ["EG-C"] }, general.id);
      await call("POST", resetPath, "owner", 403, undefined, general.id);
      await call("PATCH", sessionPath + "/preferences", "owner", 403, { optimization: "BALANCED" }, general.id);
      await call("DELETE", sessionPath, "owner", 403, undefined, general.id);
      await call("POST", sessionPath + "/refresh", "member", 400, { remove: [ids.owner] }, general.id);
      const settings = await call("PATCH", sessionPath + "/preferences", "member", 200,
        { optimization: "SHORTEST_DISTANCE" }, general.id);
      assert.ok(settings.input_version >= general.input_version);
      assert.equal(settings.optimization, "SHORTEST_DISTANCE");
      assert.deepEqual(await call("GET", preferencesPath, "owner", 200, undefined, general.id),
        { ...general.preferences, optimization: "SHORTEST_DISTANCE" });

      await prisma.user_location_privacy.update({ where: { user_id: ids.member }, data: { default_visibility: "hidden" } });
      const hidden = await call("GET", sessionPath + "/readiness", "owner", 200, undefined, general.id);
      assert.equal(hidden.participants.find((p: { display_name: string }) => p.display_name === "member").district, null);
      const hiddenSession = await call("GET", sessionPath, "owner", 200, undefined, general.id);
      assert.equal(hiddenSession.input_version, settings.input_version + 1);
      await prisma.group_location_privacy_overrides.create({ data: {
        user_id: ids.member, group_id: groupId, visibility_override: "hidden", routing_usage_override: false,
      } });
      const excluded = await call("POST", sessionPath + "/refresh", "owner", 200, undefined, general.id);
      assert.ok(excluded.input_version > hiddenSession.input_version);
      assert.equal(excluded.readiness.status, "INSUFFICIENT_DATA");
      await prisma.group_members.delete({ where: { group_id_user_id: { group_id: groupId, user_id: ids.member } } });
      await call("GET", sessionPath, "member", 403, undefined, general.id);
      await call("POST", groupPath, "member", 403);
      const removed = await call("GET", sessionPath, "owner", 200, undefined, general.id);
      assert.ok(removed.input_version > excluded.input_version);
      assert.equal(removed.readiness.intended, 1);
      assert.equal((await call("DELETE", sessionPath, "owner", 200, undefined, specific[0].id)).status, "CANCELLED");
      assert.equal((await call("GET", sessionPath, "owner", 200, undefined, specific[1].id)).status, "ACTIVE");
      await assert.rejects(prisma.outings.update({ where: { id: outings[1].id }, data: { group_id: otherGroup } }));
      await call("POST", groupPath, "owner", 404, { outing_id: outings[1].id }, otherGroup);
      assert.equal((await call("GET", sessionPath, "owner", 200, undefined, specific[1].id)).status, "ACTIVE");

      await prisma.meetup_sessions.update({ where: { id: general.id }, data: { expires_at: new Date(0) } });
      assert.equal((await call("GET", sessionPath, "owner", 200, undefined, general.id)).status, "EXPIRED");
      assert.notEqual((await call("POST", groupPath, "owner")).id, general.id);
    });
  } finally {
    await prisma.$transaction(async tx => {
      await tx.$executeRaw`SET CONSTRAINTS ALL DEFERRED`;
      await tx.outings.deleteMany({ where: { group_id: { in: [groupId, otherGroup] } } });
    });
    await prisma.groups.deleteMany({ where: { id: { in: [groupId, otherGroup] } } });
    await prisma.users.deleteMany({ where: { id: { in: Object.values(ids) } } });
    await prisma.places.deleteMany({ where: { id: placeId } });
    await deleteApp(firebase);
  }
});
