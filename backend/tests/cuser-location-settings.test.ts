import assert from "node:assert/strict";
import { randomInt, randomUUID } from "node:crypto";
import { test } from "node:test";
import { deleteApp, initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { prisma } from "../src/config/database.js";
import { routingCapabilities } from "../src/types/users/transportation.types.js";
import { CurrentUserLocationPreferencesUseCase } from "../src/usecases/users/location-privacy.usecases.js";
import { responseAssertion, withApi, type OpenApi } from "./support/http-fixture.js";
import { isolatedDatabase } from "./support/isolated-database.js";
import { createFixtureGroups } from "./support/meetups-v2-fixtures.js";

const { default: app } = await import("../src/app.js");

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
    await withApi(app, async url => {
      const spec = await (await fetch(url + "/api-docs/openapi.json")).json() as OpenApi;
      async function call(
        method: string, path: string, status: number, identity: Identity, body?: unknown, locationId?: string,
      ) {
        const actual = path.replace("{groupId}", groupId).replace("{locationId}", locationId ?? randomUUID());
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
      await call("DELETE", locations + "/{locationId}", 404, "owner", undefined, first.id);
      await call("PUT", locations + "/default", 404, "owner", { locationId: first.id });
      await Promise.all([first.id, second.id, first.id, second.id].map(locationId =>
        call("PUT", locations + "/default", 200, "member", { locationId })));
      const snapshot = await call("GET", locations, 200, "member");
      assert.equal(snapshot.locations.filter((item: { is_default: boolean }) => item.is_default).length, 1);
      assert.equal(snapshot.locations[0].id, snapshot.defaultLocationId);
      assert.equal(snapshot.defaultLocation.reference_id, snapshot.defaultLocationId);
      assert.equal(snapshot.locationOnboardingCompleted, true);
      await assert.rejects(prisma.default_starting_locations.delete({ where: { user_id: ids.member } }));
      const remaining = snapshot.defaultLocationId === first.id ? second.id : first.id;
      const afterDelete = await call("DELETE", locations + "/{locationId}", 200, "member", undefined, snapshot.defaultLocationId);
      assert.equal(afterDelete.defaultLocationId, remaining);
      const empty = await call("DELETE", locations + "/{locationId}", 200, "member", undefined, remaining);
      assert.equal(empty.defaultLocationId, null);
      assert.equal((await call("GET", preferences, 200, "member")).locationOnboardingCompleted, true);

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
      assert.equal((await call("PUT", preferences + "/private-routing", 200, "member", { enabled: false })).privateRoutingEnabled, false);
      await call("PUT", group, 200, "member", { privacy: "HIDDEN" });
      await prisma.group_members.delete({ where: { group_id_user_id: { group_id: groupId, user_id: ids.member } } });
      await call("GET", group, 403, "member");
      await call("DELETE", group, 403, "member");
      assert.equal(await prisma.group_location_privacy_overrides.count({ where: { group_id: groupId, user_id: ids.member } }), 0);
    });
  } finally {
    await prisma.groups.deleteMany({ where: { id: groupId } });
    await prisma.users.deleteMany({ where: { id: { in: Object.values(ids) } } });
    await deleteApp(firebase);
    await prisma.$disconnect();
  }
});
