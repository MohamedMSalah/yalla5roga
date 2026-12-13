import assert from "node:assert/strict";
import { randomInt, randomUUID } from "node:crypto";
import { once } from "node:events";
import { test } from "node:test";
import { deleteApp, initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { io as connect } from "socket.io-client";
import app from "../src/app.js";
import { prisma } from "../src/config/database.js";
import { attachRealtime } from "../src/realtime/socket-server.js";
import { bindChatEmitter } from "../src/realtime/chat-emitter.js";
import { meetupRealtimeRoom } from "../src/realtime/rooms.js";
import { MeetupEventPublisher } from "../src/services/meetups/meetup-event-publisher.js";
import { meetupOptimizationPolicyVersion } from "../src/types/meetups/meetup-result.js";
import { locationUsagePolicyVersion } from "../src/types/users/location-privacy.types.js";
import { isolatedDatabase } from "./support/isolated-database.js";
import { clearFixtureAccounts, createFixtureGroups, createFixturePlaces } from "./support/meetups-v2-fixtures.js";
import { responseAssertion, withApi, type OpenApi } from "./support/http-fixture.js";

test("committed Meetup hints use current socket authorization and Swagger returns authoritative versions",
  { skip: !isolatedDatabase, timeout: 30_000 }, async t => {
  const ids = { owner: randomUUID(), member: randomUUID(), outsider: randomUUID() };
  type Identity = keyof typeof ids;
  const groupId = randomUUID();
  const otherGroupId = randomUUID();
  const placeId = randomUUID();
  const unrelatedPlace = randomUUID();
  const sessions: string[] = [];
  const firebase = initializeApp({ projectId: "demo-yalla-meetup-realtime" });
  t.mock.method(getAuth(firebase), "verifyIdToken", async (token: string) => {
    const uid = ids[token as Identity];
    if (typeof uid !== "string") throw new Error("Bad test token");
    return { uid, firebase: { sign_in_provider: "custom" } };
  });

  try {
    await prisma.users.createMany({ data: Object.entries(ids).map(([name, id], i) => ({
      id, name, phone: `+201${i}${randomInt(10000000, 99999999)}`,
    })) });
    await createFixtureGroups([
      { id: groupId, name: "Realtime fixture", owner: ids.owner },
      { id: otherGroupId, name: "Separate realtime fixture", owner: ids.owner },
    ]);
    await prisma.$transaction(tx => createFixturePlaces(tx,
      [placeId, unrelatedPlace].map(id => ({ id, name: "Fixture venue", latitude: 30.05, longitude: 31.23 }))));
    const point = await prisma.saved_locations.create({ data: {
      user_id: ids.member, name: "Private reference", address: "Private address",
      location_type: "home", latitude: 30.0123, longitude: 31.0456,
    } });
    const unusedPoint = await prisma.saved_locations.create({ data: {
      user_id: ids.member, name: "Unused location", location_type: "work", latitude: 29, longitude: 31,
    } });

    await withApi(app, async (origin, http) => {
      const socketServer = attachRealtime(http);
      const clients: ReturnType<typeof connect>[] = [];
      const client = (who?: Identity) => {
        const socket = connect(origin, {
          autoConnect: false, reconnection: false, forceNew: true, transports: ["websocket"],
          auth: who ? { token: who } : {},
        });
        clients.push(socket);
        return socket;
      };
      try {
        const spec = await (await fetch(origin + "/api-docs/openapi.json")).json() as OpenApi;
        const call = async (method: string, path: string, who: Identity, options: {
          params?: Record<string, string>; body?: unknown; status?: number;
        } = {}) => {
          const operation = spec.paths[path]?.[method.toLowerCase()];
          assert.ok(operation, `Undocumented operation ${method} ${path}`);
          const url = path.replace(/\{(\w+)\}/g, (_match, id) => options.params?.[id] ?? "");
          const response = await fetch(origin + url, {
            method, headers: { authorization: "Bearer " + who, "content-type": "application/json" },
            body: options.body === undefined ? undefined : JSON.stringify(options.body),
          });
          const json = await response.json();
          assert.equal(response.status, options.status ?? 200, `${method} ${path}`);
          responseAssertion(spec, operation, response.status, "application/json", json);
          return json.data;
        };
        const sessionPath = "/api/smart-meetups/{sessionId}";
        const group = await call("POST", "/api/groups/{groupId}/smart-meetup", "owner", { params: { groupId } });
        const other = await call("POST", "/api/groups/{groupId}/smart-meetup", "owner", { params: { groupId: otherGroupId } });
        const sessionId = group.id as string, otherSessionId = other.id as string;
        sessions.push(sessionId, otherSessionId);
        const params = { sessionId };

        const anonymous = client();
        const rejected = new Promise<Error>(resolve => anonymous.once("connect_error", resolve));
        anonymous.connect();
        assert.match((await rejected).message, /UNAUTHORIZED/);
        const owner = client("owner"), member = client("member"), outsider = client("outsider");
        await Promise.all([owner, member, outsider].map(async socket => {
          const connected = once(socket, "connect");
          socket.connect();
          await connected;
        }));
        const ack = (socket: typeof owner, action = "join", body = params) =>
          socket.timeout(2000).emitWithAck("meetup:" + action, body);
        assert.deepEqual(await ack(outsider), { ok: false, error: "FORBIDDEN" });
        assert.deepEqual(await ack(member, "join", { sessionId: otherSessionId }), { ok: false, error: "FORBIDDEN" });
        assert.deepEqual(await ack(outsider, "join", { sessionId: meetupRealtimeRoom(sessionId) }),
          { ok: false, error: "INVALID_SESSION_ID" });
        assert.deepEqual(await ack(owner), { ok: true, inputVersion: group.input_version });
        assert.equal((await ack(owner, "join", { sessionId: otherSessionId })).ok, true);
        assert.equal((await ack(owner, "leave", { sessionId: otherSessionId })).ok, true);
        assert.equal(socketServer.sockets.sockets.get(owner.id!)?.rooms.has(meetupRealtimeRoom(otherSessionId)), false);
        assert.equal(socketServer.sockets.sockets.get(owner.id!)?.rooms.has("user:" + ids.owner), true);

        const publisher = new MeetupEventPublisher();
        const events = () => prisma.notification_events.findMany({
          where: { channel: "realtime", payload: { path: ["sessionId"], equals: sessionId } },
          orderBy: { created_at: "desc" },
        });
        async function send(changeType: string, version: number, attempt?: number) {
          const expected = { sessionId, inputVersion: version, changeType,
            ...(attempt !== undefined && { calculationAttempt: attempt }) };
          const rows = (await events()).filter(row => {
            const payload = row.payload as typeof expected;
            return payload.changeType === changeType && payload.inputVersion === version &&
              payload.calculationAttempt === attempt;
          });
          const row = rows.find(row => row.recipient_user_id === ids.owner);
          assert.ok(row);
          assert.deepEqual(row.payload, expected);
          const received = once(owner, "smart_meetup:" + changeType.toLowerCase());
          const result = await publisher.send({ eventId: row.id, channel: "realtime",
            recipientPhone: null, recipientUserId: ids.owner, payload: expected });
          assert.equal(result.status, "sent");
          assert.deepEqual((await received)[0], expected);
        }

        await prisma.$transaction(async tx => {
          await tx.group_members.create({ data: { group_id: groupId, user_id: ids.member } });
          await publisher.enqueueGroupReadiness(tx, groupId, ids.member);
          await publisher.enqueueGroupReadiness(tx, groupId, ids.member);
        });
        const joined = await prisma.meetup_sessions.findUniqueOrThrow({ where: { id: sessionId } });
        assert.equal(joined.input_version, group.input_version + 1);
        const joinedEvents = (await events()).filter(({ payload }) => {
          return payload !== null && typeof payload === "object" && !Array.isArray(payload) &&
            payload.inputVersion === joined.input_version && payload.changeType === "READINESS_CHANGED";
        });
        assert.deepEqual(new Set(joinedEvents.map(row => row.recipient_user_id)), new Set([ids.owner, ids.member]));
        assert.equal(joinedEvents.length, 2);
        const enrolled = await call("GET", sessionPath, "owner", { params });
        await send("READINESS_CHANGED", enrolled.input_version);
        assert.deepEqual(await ack(member), { ok: true, inputVersion: enrolled.input_version });
        assert.equal((await call("GET", sessionPath + "/readiness", "owner", { params })).intended, 2);

        await call("PUT", "/api/users/me/location-consent", "member", {
          body: { consent_policy_version: locationUsagePolicyVersion },
        });
        await call("PUT", "/api/users/me/default-starting-location", "member", {
          body: { source: "saved_location", referenceId: point.id },
        });
        const ready = await call("GET", sessionPath, "owner", { params });
        await send("READINESS_CHANGED", ready.input_version);
        assert.equal(ready.readiness.usable, 1);
        assert.doesNotMatch(JSON.stringify(ready), /Private reference|Private address|30\.0123|31\.0456/);
        assert.equal((await call("GET", sessionPath, "owner", { params: { sessionId: otherSessionId } })).input_version, other.input_version);
        await prisma.saved_locations.update({ where: { id: unusedPoint.id }, data: { name: "Unused rename" } });
        const refreshed = await call("GET", sessionPath, "owner", { params });
        assert.ok(refreshed.input_version > ready.input_version);

        const beforeRollback = (await events()).length;
        await assert.rejects(prisma.$transaction(async tx => {
          await tx.saved_locations.update({ where: { id: point.id }, data: { name: "Rollback" } });
          throw new Error("Fixture rollback");
        }), /Fixture rollback/);
        assert.equal((await events()).length, beforeRollback);
        assert.equal((await call("GET", sessionPath, "owner", { params })).input_version, refreshed.input_version);
        const invalidPayload = await publisher.send({ eventId: (await events())[0].id, channel: "realtime",
          recipientPhone: null, recipientUserId: ids.owner,
          payload: { sessionId, inputVersion: refreshed.input_version, changeType: "READINESS_CHANGED", privateField: true } });
        assert.equal(invalidPayload.status, "failed");

        const preferences = await call("PUT", sessionPath + "/preferences", "owner", { params,
          body: { ...ready.preferences, cityIds: ["EG-C"], minimumRating: 4 } });
        await send("PREFERENCES_CHANGED", preferences.input_version);
        assert.equal((await events()).filter(row => row.recipient_user_id === ids.owner &&
          (row.payload as { inputVersion: number; changeType: string }).inputVersion === preferences.input_version &&
          (row.payload as { changeType: string }).changeType === "PREFERENCES_CHANGED").length, 1);

        // Seed a terminal attempt with catalog dependency only. No routing adapter runs.
        const planning = await prisma.meetup_sessions.findUniqueOrThrow({ where: { id: sessionId } });
        const calculation = await prisma.meetup_calculations.create({ data: {
          meetup_session_id: sessionId, input_version: planning.input_version, attempt: 1,
          input_fingerprint: planning.input_fingerprint!, optimization_policy_version: meetupOptimizationPolicyVersion,
          status: "no_matching_venues", completed_at: new Date(), expires_at: new Date(Date.now() + 5 * 60_000),
          candidate_count: 1, intended_participant_count: 2, included_participant_count: 1, unavailable_participant_count: 1,
        } });
        await prisma.meetup_calculation_candidates.create({ data: {
          calculation_id: calculation.id, place_id: placeId, candidate_order: 1, routing_status: "unreachable",
        } });
        await prisma.$transaction(tx => publisher.enqueue(tx, {
          sessionId, inputVersion: planning.input_version, changeType: "CALCULATION_COMPLETED", calculationAttempt: 1,
        }));
        await send("CALCULATION_COMPLETED", planning.input_version, 1);
        const resultPath = sessionPath + "/results";
        const result = await call("GET", resultPath, "member", { params });
        assert.equal(result.calculation.attempt, 1);
        assert.equal(result.sessionStatus, "ACTIVE");
        await prisma.places.update({ where: { id: unrelatedPlace }, data: { operational_status: "permanently_closed", publication_status: "archived" } });
        assert.equal((await prisma.meetup_calculations.findUniqueOrThrow({ where: { id: calculation.id } })).status, "no_matching_venues");
        await prisma.places.update({ where: { id: placeId }, data: { operational_status: "permanently_closed", publication_status: "archived" } });
        const staleResult = await call("GET", resultPath, "owner", { params });
        assert.equal(staleResult.status, "STALE");
        await prisma.$transaction(tx => publisher.enqueue(tx, {
          sessionId, inputVersion: staleResult.inputVersion, changeType: "RESULTS_INVALIDATED", calculationAttempt: 1,
        }));
        await send("RESULTS_INVALIDATED", staleResult.inputVersion, 1);

        await call("DELETE", "/api/users/me/location-consent", "member");
        const withdrawal = await call("GET", sessionPath, "owner", { params });
        await send("READINESS_CHANGED", withdrawal.input_version);
        assert.equal(withdrawal.readiness.usable, 0);
        assert.equal(socketServer.sockets.sockets.get(member.id!)?.rooms.has(meetupRealtimeRoom(sessionId)), true);
        const revocation = once(member, "smart_meetup:subscription_revoked");
        let removedMemberHints = 0;
        member.on("smart_meetup:readiness_changed", (event: { inputVersion: number }) => {
          if (event.inputVersion > withdrawal.input_version) removedMemberHints++;
        });
        await prisma.$transaction(async tx => {
          await tx.group_members.delete({ where: { group_id_user_id: { group_id: groupId, user_id: ids.member } } });
          await publisher.enqueueGroupReadiness(tx, groupId);
        });
        const removed = await call("GET", sessionPath, "owner", { params });
        await send("READINESS_CHANGED", removed.input_version);
        assert.deepEqual((await revocation)[0], { sessionId });
        assert.equal(removedMemberHints, 0);
        assert.equal(socketServer.sockets.sockets.get(member.id!)?.rooms.has(meetupRealtimeRoom(sessionId)), false);
        assert.deepEqual(await ack(member), { ok: false, error: "FORBIDDEN" });
        await call("GET", sessionPath, "member", { params, status: 403 });
        assert.equal((await call("GET", sessionPath + "/readiness", "owner", { params })).intended, 1);

        const reconnected = once(owner, "connect");
        owner.disconnect().connect();
        await reconnected;
        assert.deepEqual(await ack(owner), { ok: true, inputVersion: removed.input_version });
        await prisma.meetup_sessions.update({ where: { id: sessionId }, data: { expires_at: new Date(0) } });
        const expired = await call("GET", sessionPath, "owner", { params });
        assert.equal(expired.status, "EXPIRED");
        await send("SESSION_EXPIRED", expired.input_version);
        assert.equal((await call("GET", resultPath, "owner", { params })).sessionStatus, "EXPIRED");
        assert.deepEqual(await ack(owner), { ok: false, error: "CLOSED" });
      } finally {
        clients.forEach(socket => socket.close());
        await socketServer.close();
        bindChatEmitter(null);
      }
    });
  } finally {
    await prisma.groups.deleteMany({ where: { id: { in: [groupId, otherGroupId] } } });
    await clearFixtureAccounts(Object.values(ids));
    await prisma.places.deleteMany({ where: { id: { in: [placeId, unrelatedPlace] } } });
    for (const sessionId of sessions) {
      await prisma.notification_events.deleteMany({ where: { channel: "realtime", payload: { path: ["sessionId"], equals: sessionId } } });
    }
    await deleteApp(firebase);
  }
});
