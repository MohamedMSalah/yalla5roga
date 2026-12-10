import assert from "node:assert/strict";
import { randomInt, randomUUID } from "node:crypto";
import { test } from "node:test";
import { deleteApp, initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { prisma } from "../src/config/database.js";
import { resolvePush } from "../src/services/notifications/resolve-push.js";
import { isolatedDatabase } from "./support/isolated-database.js";
import { responseAssertion, withApi, type OpenApi } from "./support/http-fixture.js";

const { default: app } = await import("../src/app.js");

test("notification preferences persist the master switch and categories while gating optional pushes", {
  skip: !isolatedDatabase, timeout: 30_000,
}, async t => {
  const owner = `notification-preferences-${randomUUID()}`;
  const firebase = initializeApp({ projectId: "demo-yalla-notification-preferences" });
  t.mock.method(getAuth(firebase), "verifyIdToken", async () => ({
    uid: owner, firebase: { sign_in_provider: "custom" },
  }));
  try {
    await prisma.users.create({ data: {
      id: owner, name: "Preference fixture", phone: `+2010${randomInt(10000000, 99999999)}`,
    } });
    await withApi(app, async url => {
      const spec = await (await fetch(url + "/api-docs/openapi.json")).json() as OpenApi;
      const path = "/api/notifications/preferences";
      const call = async (method: string, status: number, body?: unknown) => {
        const operation = spec.paths[path][method.toLowerCase()];
        assert.ok(operation);
        const response = await fetch(url + path, {
          method,
          headers: {
            authorization: "Bearer owner",
            ...(body === undefined ? {} : { "content-type": "application/json" }),
          },
          body: body === undefined ? undefined : JSON.stringify(body),
        });
        const payload = await response.json();
        assert.equal(response.status, status, `${method} ${path}: ${JSON.stringify(payload)}`);
        responseAssertion(spec, operation, status, "application/json", payload);
        return payload.data;
      };

      const defaults = await call("GET", 200);
      assert.equal(defaults.pushEnabled, true);
      assert.equal(defaults.invitationNotifications, true);
      assert.equal(defaults.smartMeetup, true);
      assert.equal(defaults.reminders, true);
      await call("PATCH", 400, { pushEnabled: "off" });
      await call("PATCH", 400, { unknownPreference: true });

      const muted = await call("PATCH", 200, {
        pushEnabled: false, invitationNotifications: false, smartMeetup: false,
      });
      assert.equal(muted.pushEnabled, false);
      assert.equal(muted.invitationNotifications, false);
      assert.equal(muted.smartMeetup, false);
      assert.equal(muted.reminders, true);
      assert.deepEqual(await call("GET", 200), muted);

      // Master off suppresses optional pushes but never drops control payloads,
      // and the stored category choices remain available for when it is re-enabled.
      assert.equal(await resolvePush(owner, { type: "system" }), null);
      const control = await resolvePush(owner, { type: "conversation_read", notificationId: randomUUID() });
      assert.equal(typeof control, "object");
      await call("PATCH", 200, { pushEnabled: true });
      assert.equal(typeof await resolvePush(owner, { type: "system" }), "object");
      assert.equal(await resolvePush(owner, {
        type: "group_invite", invitationId: randomUUID(),
      }), null);
      const restored = await call("GET", 200);
      assert.equal(restored.pushEnabled, true);
      assert.equal(restored.invitationNotifications, false);
      assert.equal(restored.smartMeetup, false);
    });
  } finally {
    await prisma.users.deleteMany({ where: { id: owner } });
    await deleteApp(firebase);
  }
});
