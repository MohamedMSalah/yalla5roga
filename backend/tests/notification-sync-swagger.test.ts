import assert from "node:assert/strict";
import { randomInt, randomUUID } from "node:crypto";
import { once } from "node:events";
import { test } from "node:test";
import { setTimeout as delay } from "node:timers/promises";
import { deleteApp, initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { getMessaging, type MulticastMessage } from "firebase-admin/messaging";
import { io as connect } from "socket.io-client";
import app from "../src/app.js";
import { prisma } from "../src/config/database.js";
import { dependencyState } from "../src/monitoring/health.js";
import { bindChatEmitter } from "../src/realtime/chat-emitter.js";
import { startDatabaseChangeListener } from "../src/realtime/database-change-listener.js";
import { attachRealtime } from "../src/realtime/socket-server.js";
import { persistNotifications } from "../src/services/notifications/persist-notification.js";
import { PushChannel } from "../src/services/notifications/channels/push.channel.js";
import { buildNativePush, nativeNotificationKind } from "../src/services/notifications/native-push-payload.js";
import { notificationEventTypes } from "../src/types/notifications/notification-event.types.js";
import { responseAssertion, withApi, type OpenApi } from "./support/http-fixture.js";
import { isolatedDatabase } from "./support/isolated-database.js";

const feed = "/api/notifications/sync";
const markAll = "/api/notifications/read";
const markOne = "/api/notifications/{id}/read";
const bearer = (token: string) => ({ Authorization: `Bearer ${token}` });

test("served notification Swagger declares authenticated sync, scoped mark-all, and preferences", async () => {
  await withApi(app, async (base) => {
    const spec: OpenApi = await (await fetch(base + "/api-docs/openapi.json")).json();
    for (const [route, method, id] of [
      [feed, "get", "syncNotifications"],
      [markAll, "patch", "markAllNotificationsRead"],
      [markOne, "patch", "markNotificationRead"],
      ["/api/notifications/preferences", "get", "getNotificationPreferences"],
      ["/api/notifications/{id}/system-payload", "get", "getNotificationSystemPayload"],
    ] as const) {
      const operation = spec.paths[route]?.[method];
      assert.equal(operation?.operationId, id);
      const response = await fetch(base + route.replace("{id}", randomUUID()), { method: method.toUpperCase() });
      assert.equal(response.status, 401);
      responseAssertion(spec, operation!, 401, "application/json", await response.json());
    }
  });
});

test("committed inbox mutations replay through Swagger and reach only the recipient's devices", {
  skip: !isolatedDatabase, timeout: 45_000,
}, async t => {
  const owner = randomUUID(), other = randomUUID();
  const firebase = initializeApp({ projectId: "demo-yalla-notification-sync" });
  t.mock.method(getAuth(firebase), "verifyIdToken", async (token: string) => ({
    uid: token === "owner" ? owner : other, firebase: { sign_in_provider: "custom" },
  }));
  try {
    await prisma.users.createMany({ data: [
      { id: owner, name: "Inbox fixture", phone: `+2010${randomInt(10000000, 99999999)}`, preferred_language: "ar" },
      { id: other, name: "Different inbox", phone: `+2011${randomInt(10000000, 99999999)}` },
    ] });
    await withApi(app, async (base, server) => {
      const io = attachRealtime(server);
      const sockets = ["owner", "owner", "other"].map(token => connect(base, {
        auth: { token }, autoConnect: false, reconnection: false, transports: ["websocket"],
      }));
      const [device, secondDevice, otherAccount] = sockets;
      const outsideFrames: unknown[] = [];
      otherAccount.onAny((event, data) => {
        if (["notification:new", "notification:updated", "notification:deleted"].includes(event)) outsideFrames.push(data);
      });
      const stopListener = startDatabaseChangeListener();
      const nextFrame = (socket: typeof device, event: string) => once(socket, event, { signal: AbortSignal.timeout(7_000) });
      const open = (socket: typeof device) => {
        const connected = nextFrame(socket, "connect");
        socket.connect();
        return connected;
      };
      try {
        await Promise.all(sockets.map(open));
        for (let i = 0; dependencyState("catalog_listener") !== "ready" && i < 200; i++) await delay(25);
        assert.equal(dependencyState("catalog_listener"), "ready");
        const spec: OpenApi = await (await fetch(base + "/api-docs/openapi.json")).json();
        const sync = async (cursor: string, limit: number, token = "owner", status = 200) => {
          const response = await fetch(`${base}${feed}?cursor=${encodeURIComponent(cursor)}&limit=${limit}`, { headers: bearer(token) });
          assert.equal(response.status, status);
          const data = await response.json();
          responseAssertion(spec, spec.paths[feed].get, status, "application/json", data);
          if (status === 200) assert.equal(response.headers.get("cache-control"), "no-store");
          return data.data;
        };
        const eventKey = `sync-fixture:${randomUUID()}`;
        const notification = {
          recipients: [owner], eventKey, eventType: "system" as const, type: "system" as const,
          title: "Fixture notice", body: "Fixture copy.",
        };
        let committedFrames = 0;
        device.on("notification:new", () => committedFrames++);
        const expectedNew = [nextFrame(device, "notification:new"), nextFrame(secondDevice, "notification:new")];
        const [first] = await prisma.$transaction(async tx => {
          const rows = await persistNotifications(tx, notification);
          assert.deepEqual((await sync("0", 2)).events, []);
          assert.equal(committedFrames, 0);
          return rows;
        });
        const [[firstFrame], [sameFrame]] = await Promise.all(expectedNew);
        assert.deepEqual(firstFrame, sameFrame);
        assert.equal(firstFrame.user_id, owner);
        assert.equal(firstFrame.notification_id, first.notificationId);
        assert.equal(firstFrame.cursor, "1");
        assert.equal(firstFrame.notification.revision, "1");
        assert.equal(firstFrame.notification.title, notification.title);
        await prisma.$transaction(tx => persistNotifications(tx, notification));
        assert.equal((await sync("0", 5)).events.length, 1);
        await assert.rejects(prisma.$transaction(async tx => {
          await persistNotifications(tx, { ...notification, eventKey: eventKey + ":rolled-back" });
          throw new Error("synthetic rollback");
        }), /synthetic rollback/);
        const secondFrame = nextFrame(device, "notification:new");
        const [later] = await prisma.$transaction(tx => persistNotifications(tx, {
          ...notification, eventKey: eventKey + ":later",
        }));
        assert.equal((await secondFrame)[0].cursor, "2");
        const firstPage = await sync("0", 1);
        assert.equal(firstPage.has_more, true);
        assert.equal(firstPage.events[0].notification.id, first.notificationId);
        const nextPage = await sync(firstPage.cursor, 1);
        assert.equal(nextPage.has_more, false);
        assert.equal(nextPage.events[0].notification_id, later.notificationId);
        assert.deepEqual((await sync("0", 10, "other")).events, []);
        await sync("invalid", 10, "owner", 400);
        await sync("9223372036854775808", 10, "owner", 400);

        const updated = [nextFrame(device, "notification:updated"), nextFrame(secondDevice, "notification:updated")];
        const response = await fetch(base + markAll, {
          method: "PATCH", headers: { ...bearer("owner"), "Content-Type": "application/json" },
          body: JSON.stringify({ through_cursor: "1" }),
        });
        const marked = await response.json();
        assert.equal(response.status, 200);
        responseAssertion(spec, spec.paths[markAll].patch, 200, "application/json", marked);
        assert.equal(marked.data.count, 1);
        for (const [changed] of await Promise.all(updated)) {
          assert.equal(changed.cursor, "3");
          assert.equal(changed.notification_id, first.notificationId);
          assert.equal(changed.notification.is_read, true);
        }
        assert.equal((await prisma.notifications.findUniqueOrThrow({ where: { id: later.notificationId } })).read_at, null);
        const forbidden = await fetch(base + markOne.replace("{id}", first.notificationId), {
          method: "PATCH", headers: bearer("other"),
        });
        assert.equal(forbidden.status, 403);
        responseAssertion(spec, spec.paths[markOne].patch, 403, "application/json", await forbidden.json());

        secondDevice.disconnect();
        const deleted = nextFrame(device, "notification:deleted");
        await prisma.notifications.delete({ where: { id: first.notificationId } });
        assert.deepEqual((await deleted)[0], {
          cursor: "4", kind: "deleted", user_id: owner, notification_id: first.notificationId, notification: null,
        });
        await open(secondDevice);
        assert.deepEqual((await sync("3", 10)).events, await deleted.then(([event]) => [event]));
        assert.equal((await sync("0", 10)).events[0].notification, null);
        assert.deepEqual(outsideFrames, []);

        const fanoutKey = eventKey + ":concurrent";
        const fanoutFrames = sockets.map(socket => nextFrame(socket, "notification:new"));
        await Promise.all([
          prisma.$transaction(tx => persistNotifications(tx, { ...notification, recipients: [owner, other], eventKey: fanoutKey })),
          prisma.$transaction(tx => persistNotifications(tx, { ...notification, recipients: [other, owner], eventKey: fanoutKey })),
        ]);
        await Promise.all(fanoutFrames);
        assert.equal((await sync("4", 10)).events.length, 1);
        const otherFeed = await sync("0", 10, "other");
        assert.equal(otherFeed.events.length, 1);
        assert.equal(otherFeed.events[0].cursor, "1");
        assert.equal(otherFeed.events[0].notification.user_id, other);

        const securityAlert = nextFrame(device, "notification:new");
        const securityKey = eventKey + ":security";
        const [security] = await prisma.$transaction(tx => persistNotifications(tx, {
          ...notification, eventKey: securityKey, eventType: "password_changed",
        }));
        assert.equal((await securityAlert)[0].notification.title, "تم تغيير كلمة المرور");

        const tokenRoute = "/api/users/cuser/fcm-token";
        const tokenRequest = async (method: "POST" | "DELETE", body: Record<string, string>, status: number) => {
          const result = await fetch(base + tokenRoute, {
            method, headers: { ...bearer("owner"), "Content-Type": "application/json" }, body: JSON.stringify(body),
          });
          assert.equal(result.status, status);
          const json = await result.json();
          responseAssertion(spec, spec.paths[tokenRoute][method.toLowerCase()], status, "application/json", json);
          return json.data;
        };
        const previousToken = `retired-${randomUUID()}`;
        const android = `android-${randomUUID()}`;
        const ios = `ios-${randomUUID()}`;
        await tokenRequest("POST", { token: previousToken, platform: "android" }, 201);
        await tokenRequest("POST", { token: android, platform: "android", previousToken }, 201);
        await tokenRequest("POST", { token: ios, platform: "ios" }, 201);
        assert.ok((await prisma.user_fcm_tokens.findUniqueOrThrow({ where: { token: previousToken } })).invalidated_at);
        const messaging = getMessaging(firebase);
        t.mock.method(messaging, "sendEachForMulticast", async (message: MulticastMessage) => {
          assert.deepEqual(new Set(message.tokens), new Set([android, ios]));
          assert.equal(message.data?.notificationId, security.notificationId);
          assert.equal(message.data?.isRead, "false");
          assert.equal(message.data?.createdCursor, "6");
          return { responses: message.tokens.map(token => token === ios
            ? { success: true, messageId: "synthetic-delivery" }
            : { success: false, error: Object.assign(new Error("synthetic invalid token"), {
                code: "messaging/registration-token-not-registered",
              }) }) };
        });
        const delivery = await new PushChannel(() => messaging).send({
          channel: "push", recipientPhone: null, recipientUserId: owner, eventId: security.eventId,
          inboxEventKey: securityKey + ":" + owner, payload: { type: "password_changed" },
        });
        assert.equal(delivery.status, "sent");
        assert.ok((await prisma.user_fcm_tokens.findUniqueOrThrow({ where: { token: android } })).invalidated_at);
        assert.equal((await prisma.user_fcm_tokens.findUniqueOrThrow({ where: { token: ios } })).invalidated_at, null);
        assert.equal((await tokenRequest("DELETE", { token: ios }, 200)).deleted, 1);

        const acceptance = await prisma.notification_events.createMany({
          data: notificationEventTypes.map(type => ({
            event_key: `${eventKey}:accepted:${type}`, event_type: type, channel: "push",
            status: "pending", recipient_user_id: owner, payload: { type }, next_attempt_at: new Date(),
          })),
        });
        assert.equal(acceptance.count, notificationEventTypes.length);
      } finally {
        sockets.forEach(socket => socket.disconnect());
        await stopListener();
        await io.close();
        bindChatEmitter(null);
      }
    });
  } finally {
    await prisma.notification_events.deleteMany({ where: { recipient_user_id: { in: [owner, other] } } });
    await prisma.users.deleteMany({ where: { id: { in: [owner, other] } } });
    await prisma.$disconnect();
    await deleteApp(firebase);
  }
});

test("every outbox type produces one platform display or an explicitly silent control", () => {
  const controls = new Set(["chat_updated", "chat_deleted", "conversation_read", "invitation_resolved"]);
  const displayVariants = [
    "group_invite_declined", "group_invite_cancelled", "group_invite_expired",
    "outing_invite_accepted", "outing_invite_declined", "smart_meetup_results", "smart_meetup_cancelled",
  ];
  for (const type of [...notificationEventTypes, ...displayVariants]) {
    const control = controls.has(type);
    const id = randomUUID();
    const kind = nativeNotificationKind(type);
    const message = buildNativePush({
      type, notificationId: id, recipientUserId: "account", lockScreenPreview: "false",
      inboxType: "system", updatedAt: "2026-12-10T05:00:00.000Z", revision: "3", createdCursor: "1",
    }, control);
    assert.equal(message.data?.notificationId, id);
    assert.equal(message.data?.createdCursor, "1");
    assert.equal(message.data?.revision, "3");
    assert.equal(message.apns?.payload?.aps.contentAvailable, true);
    assert.equal(message.apns?.headers?.["apns-push-type"], control ? "background" : "alert");
    if (control) {
      assert.equal(message.notification, undefined);
      assert.equal(message.android?.notification, undefined);
    } else {
      assert.equal(message.apns?.headers?.["apns-collapse-id"], id);
      assert.equal(message.apns?.payload?.aps.category, kind.category);
      assert.equal(message.android?.notification?.icon, kind.icon);
      assert.equal(message.android?.notification?.channelId, `yalla_${kind.channel}_v1`);
      assert.equal(message.data?.redacted, "true");
    }
  }
});
