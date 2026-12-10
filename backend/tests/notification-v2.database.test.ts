import { isolatedDatabase } from "./support/isolated-database.js";
import assert from "node:assert/strict";
import { randomInt, randomUUID } from "node:crypto";
import { test } from "node:test";
import { deleteApp, initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { prisma } from "../src/config/database.js";
import { NotificationEventDatasource } from "../src/datasources/notifications/notification-event.datasource.js";
import { enqueueDueDepartureReminders } from "../src/jobs/notification-reminders.job.js";
import { NotificationDispatcher } from "../src/services/notifications/dispatch-notification.js";
import type { NotificationChannelSender } from "../src/services/notifications/channels/notification-channel.js";
import { getTravelMatrixService } from "../src/services/routing/valhalla-route-preview.service.js";
import type { TravelEstimate } from "../src/types/routing/routing-provider.js";
import { responseAssertion, withApi, type OpenApi } from "./support/http-fixture.js";

test("V2 notification leases fence stale workers and keep opted-out recipients out of delivery", {
  skip: !isolatedDatabase,
  timeout: 35_000,
}, async () => {
  const owner = `outbox-fixture-${randomUUID()}`;
  const optedOut = `outbox-opted-out-${randomUUID()}`;
  const idList: string[] = [];
  const events = new NotificationEventDatasource();
  const now = new Date();
  try {
    await prisma.users.createMany({ data: [
      { id: owner, name: "Delivery fixture", phone: `+2010${randomInt(10000000, 99999999)}` },
      { id: optedOut, name: "Opted-out fixture", phone: `+2011${randomInt(10000000, 99999999)}` },
    ] });
    await prisma.user_notification_preferences.update({ where: { user_id: optedOut }, data: { push_enabled: false } });
    const pending = (uid: string, expiry = new Date(now.getTime() + 60_000)) => prisma.notification_events.create({
      data: {
        event_key: `v2-notification-fixture:${randomUUID()}`, event_type: "system", recipient_user_id: uid,
        channel: "push", status: "pending", payload: { type: "system" },
        next_attempt_at: new Date(now.getTime() - 1_000), expires_at: expiry,
      },
    });
    const [authorized, blocked, expires] = await Promise.all([
      pending(owner), pending(optedOut), pending(owner, new Date(now.getTime() - 1_000)),
    ]);
    idList.push(authorized.id, blocked.id, expires.id);

    const leases = (await Promise.all([events.claimDue(100, now), events.claimDue(100, now)])).flat();
    const matching = leases.filter(row => idList.includes(row.id));
    assert.deepEqual(matching.map(row => row.id), [authorized.id]);
    const leased = matching[0];
    assert.ok(leased?.lease_token);
    assert.equal(leased.attempts, 1);
    assert.equal((await prisma.notification_events.findUniqueOrThrow({ where: { id: expires.id } })).status, "cancelled");

    await assert.rejects(prisma.notification_events.update({
      where: { id: authorized.id }, data: { lease_expires_at: new Date(0), status: "failed", lease_token: null },
    }));
    await events.markAttemptFailed(authorized.id, "Synthetic transient failure", new Date(0), false, leased.lease_token);
    const [retried] = (await events.claimDue(100)).filter(row => row.id === authorized.id);
    assert.ok(retried?.lease_token);
    assert.notEqual(retried.lease_token, leased.lease_token);
    await events.markSent(authorized.id, new Date(), leased.lease_token);
    assert.equal((await prisma.notification_events.findUniqueOrThrow({ where: { id: authorized.id } })).status, "processing");
    await events.markAttemptFailed(authorized.id, "Synthetic backoff", new Date(0), false, retried.lease_token);

    const sends: string[] = [];
    const provider: NotificationChannelSender = {
      channel: "push",
      async send(input) {
        if (idList.includes(input.eventId)) sends.push(input.eventId);
        return { provider: "synthetic", status: "sent", providerMessageId: input.eventId };
      },
    };
    await new NotificationDispatcher(events, [provider]).processBatch();
    assert.deepEqual(sends, [authorized.id]);
    const completed = await prisma.notification_events.findUniqueOrThrow({ where: { id: authorized.id } });
    assert.equal(completed.status, "sent");
    assert.equal(completed.attempts, 3);
    assert.equal(completed.lease_token, null);
    assert.equal(await prisma.notification_delivery_logs.count({ where: { event_id: authorized.id, status: "sent" } }), 1);
    assert.equal((await prisma.notification_events.findUniqueOrThrow({ where: { id: blocked.id } })).status, "pending");
  } finally {
    await prisma.notification_events.deleteMany({ where: { recipient_user_id: { in: [owner, optedOut] } } });
    await prisma.users.deleteMany({ where: { id: { in: [owner, optedOut] } } });
    await prisma.$disconnect();
  }
});

test("authenticated V2 departure reminders require consent and enqueue a private push", {
  skip: !isolatedDatabase, timeout: 35_000,
}, async t => {
  const owner = `departure-fixture-${randomUUID()}`;
  const outsider = `departure-outsider-${randomUUID()}`;
  const outing = randomUUID();
  const start = new Date(Date.now() + 45 * 60_000);
  const firebase = initializeApp({ projectId: "demo-yalla-v2-departure" });
  t.mock.method(getAuth(firebase), "verifyIdToken", async (token: string) => ({
    uid: token === "owner" ? owner : outsider, firebase: { sign_in_provider: "custom" },
  }));
  const originalEnabled = process.env.VALHALLA_ENABLED;
  const originalUrl = process.env.VALHALLA_BASE_URL;
  process.env.VALHALLA_ENABLED = "true";
  process.env.VALHALLA_BASE_URL = "http://127.0.0.1:9";
  const matrix = t.mock.method(getTravelMatrixService(), "estimate", async (): Promise<TravelEstimate[]> => [{
    participant_id: owner, place_id: outing, transportation_mode: "CAR",
    duration_seconds: 600, distance_meters: 3500, status: "REACHABLE", reason_code: null,
    estimate_quality: "ESTIMATED", calculated_at: new Date().toISOString(), routing_graph_version: "fixture",
  }]);

  try {
    await prisma.$transaction(async tx => {
      await tx.users.createMany({ data: [
        { id: owner, name: "Departure fixture", phone: `+2010${randomInt(10000000, 99999999)}` },
        { id: outsider, name: "Outsider fixture", phone: `+2011${randomInt(10000000, 99999999)}` },
      ] });
      const group = await tx.groups.create({ data: { name: "Departure fixture", owner_id: owner } });
      await tx.group_members.create({ data: { group_id: group.id, user_id: owner } });
      await tx.outings.create({ data: {
        id: outing, group_id: group.id, created_by: owner, title: "Departure fixture",
        outing_type: "group", occasion: "none", status: "confirmed", scheduled_at: start,
        location_name: "Fixture venue", location_latitude: 30.01, location_longitude: 31.21,
      } });
      await tx.outing_participants.create({ data: {
        outing_id: outing, user_id: owner, status: "accepted", participation_source: "creator", accepted_at: new Date(),
      } });
      await tx.outing_attendance.create({ data: { outing_id: outing, user_id: owner, status: "going" } });
    });
    const { default: app } = await import("../src/app.js");
    await withApi(app, async base => {
      const spec: OpenApi = await (await fetch(base + "/api-docs/openapi.json")).json();
      const request = async (method: string, route: string, status: number, body?: unknown, token = "owner") => {
        const response = await fetch(base + route.replace("{outingId}", outing), {
          method, headers: { authorization: `Bearer ${token}`, "content-type": "application/json" },
          body: body === undefined ? undefined : JSON.stringify(body),
        });
        const result = await response.json();
        assert.equal(response.status, status, `${method} ${route}: ${JSON.stringify(result)}`);
        const operation = spec.paths[route]?.[method.toLowerCase()];
        assert.ok(operation);
        responseAssertion(spec, operation, status, response.headers.get("content-type")?.split(";")[0] ?? "", result);
        return result.data;
      };
      const prefs = "/api/users/me/departure-reminder-preferences";
      const reminder = "/api/outings/{outingId}/my-departure-reminder";
      const location = "/api/outings/{outingId}/my-starting-location";
      await request("GET", reminder, 403, undefined, "outsider");
      await request("PATCH", prefs, 200, { enabled: true, preparation_buffer_minutes: 5 });
      assert.equal((await request("GET", prefs, 200)).preparation_buffer_minutes, 5);
      const policy = await request("GET", location, 200);
      const point = { location_source: "MANUAL_POINT", latitude: 30.03, longitude: 31.28,
        transportation_mode: "CAR", consent_policy_version: policy.consent_policy_version };
      await request("PUT", location, 200, point);
      assert.equal((await request("PUT", reminder, 200)).status, "ROUTING_CONSENT_REQUIRED");
      assert.equal(matrix.mock.callCount(), 0);
      await request("PUT", location, 200, { ...point, routing_consent_policy_version: policy.routing_consent_policy_version });
      const scheduled = await request("PUT", reminder, 200);
      assert.equal(scheduled.status, "SCHEDULED");
      assert.equal(scheduled.estimated_journey_seconds, 600);
      assert.equal(Object.hasOwn(scheduled.starting_location, "latitude"), false);
      assert.equal((await request("GET", reminder, 200)).scheduled_send_at, scheduled.scheduled_send_at);
      await request("DELETE", reminder, 200);
      assert.equal(await prisma.departure_reminders.count({ where: { outing_id: outing, status: "pending" } }), 0);
      assert.equal((await request("PUT", reminder, 200)).status, "SCHEDULED");
      await enqueueDueDepartureReminders(new Date(start.getTime() - 14 * 60_000));
      const processing = await prisma.departure_reminders.findFirstOrThrow({ where: { outing_id: outing, status: "processing" } });
      assert.ok(processing.notification_event_id);
      const event = await prisma.notification_events.findUniqueOrThrow({ where: { id: processing.notification_event_id } });
      assert.equal(event.recipient_user_id, owner);
      assert.equal(event.channel, "push");
      assert.equal(event.event_type, "departure_reminder");

      // Turning the master switch off stops departure reminders without clearing
      // the category preference or the scheduled reminder history.
      await prisma.departure_reminders.deleteMany({ where: { outing_id: outing } });
      await prisma.user_notification_preferences.update({
        where: { user_id: owner }, data: { push_enabled: false },
      });
      const muted = await request("PUT", reminder, 200);
      assert.equal(muted.status, "NOTIFICATIONS_DISABLED");
      assert.equal(await prisma.departure_reminders.count({ where: { outing_id: outing } }), 0);
      assert.equal((await request("GET", prefs, 200)).enabled, true);
      await prisma.user_notification_preferences.update({
        where: { user_id: owner }, data: { push_enabled: true },
      });
      assert.equal((await request("PUT", reminder, 200)).status, "SCHEDULED");
    });
  } finally {
    if (originalEnabled === undefined) delete process.env.VALHALLA_ENABLED;
    else process.env.VALHALLA_ENABLED = originalEnabled;
    if (originalUrl === undefined) delete process.env.VALHALLA_BASE_URL;
    else process.env.VALHALLA_BASE_URL = originalUrl;
    const group = await prisma.outings.findUnique({ where: { id: outing }, select: { group_id: true } });
    await prisma.outings.deleteMany({ where: { id: outing } });
    if (group?.group_id) await prisma.groups.delete({ where: { id: group.group_id } });
    await prisma.users.deleteMany({ where: { id: { in: [owner, outsider] } } });
    await prisma.$disconnect();
    await deleteApp(firebase);
  }
});
