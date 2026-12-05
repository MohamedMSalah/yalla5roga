import { isolatedDatabase } from "./support/isolated-database.js";
import assert from "node:assert/strict";
import { randomInt, randomUUID } from "node:crypto";
import { once } from "node:events";
import { test } from "node:test";
import { deleteApp, initializeApp } from "firebase-admin/app";
import { getAuth, type DecodedIdToken } from "firebase-admin/auth";
import { io as connect, type Socket } from "socket.io-client";
import { prisma } from "../src/config/database.js";
import { attachRealtime } from "../src/realtime/socket-server.js";
import { bindChatEmitter } from "../src/realtime/chat-emitter.js";
import { UnauthorizedError } from "../src/utils/errors.js";
import { withApi } from "./support/http-fixture.js";
import { endVotingRound, futureSchedule, seedOutingGroup } from "./support/outing-v2-fixtures.js";

function activityEvent(socket: Socket, id: string): Promise<void> {
  return new Promise((resolve, reject) => {
    const signal = AbortSignal.timeout(8_000);
    function onEvent(change: { kind: string; id?: string }) {
      if (change.kind !== "group_activity" || change.id !== id) return;
      socket.off("data:changed", onEvent);
      resolve();
    }
    signal.addEventListener("abort", () => {
      socket.off("data:changed", onEvent);
      reject(signal.reason);
    }, { once: true });
    socket.on("data:changed", onEvent);
  });
}

test("group activity receipts and scoped realtime survive retries and membership boundaries", {
  skip: !isolatedDatabase,
  timeout: 60_000,
}, async (t) => {
  const firebase = initializeApp({ projectId: "demo-group-activity" });
  const actors = ["owner", "reader", "later", "outsider"].map((name, index) => ({
    name, id: `activity-${name}-${randomUUID()}`,
    phone: `+201${index}${randomInt(10_000_000, 99_999_999)}`,
  }));
  const [owner, reader, later, outsider] = actors;
  t.mock.method(getAuth(firebase), "verifyIdToken", async (token: string): Promise<DecodedIdToken> => {
    const uid = actors.find(actor => actor.name === token)?.id;
    if (!uid) throw new UnauthorizedError();
    const seconds = Math.floor(Date.now() / 1000);
    return {
      uid, sub: uid, aud: "demo-group-activity", iss: "https://securetoken.google.com/demo-group-activity",
      auth_time: seconds, iat: seconds, exp: seconds + 3600,
      firebase: { sign_in_provider: "custom", identities: {} },
    };
  });
  const groups: string[] = [];
  try {
    await prisma.users.createMany({ data: actors });
    const group = await seedOutingGroup(prisma, "Activity fixture", owner.id, [reader.id, later.id]);
    groups.push(group.id);
    const foreign = await seedOutingGroup(prisma, "Other group", outsider.id);
    groups.push(foreign.id);
    const app = (await import("../src/app.js")).default;
    await withApi(app, async (base, server) => {
      const io = attachRealtime(server);
      const devices = [1, 2].map(() => connect(base, {
        transports: ["websocket"], reconnection: false, auth: { token: "reader" },
      }));
      const request = async (method: string, path: string, token: string, status: number, body?: object) => {
        const response = await fetch(base + "/api" + path, {
          method,
          headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
          body: body == null ? undefined : JSON.stringify(body),
          signal: AbortSignal.timeout(8_000),
        });
        const json = await response.json();
        assert.equal(response.status, status, JSON.stringify(json));
        return json.data;
      };
      const counts = (value: Record<string, unknown>) => [
        value.unread_messages_count, value.unseen_outings_count, value.unseen_voting_sessions_count,
      ];
      const list = async (token: string) => request("GET", `/groups/cuser?ids=${group.id},${foreign.id}`, token, 200);
      const create = () => request("POST", "/outings", "owner", 201, {
        title: "Activity outing", group_id: group.id, scheduled_at: futureSchedule().toISOString(),
        vote_deadline_hours: 2, create_request_key: randomUUID(),
        initial_vote_options: [{ label: "One", latitude: 30, longitude: 31 },
          { label: "Two", latitude: 30.01, longitude: 31.01 }],
      });
      try {
        await Promise.all(devices.map(socket => once(socket, "connect", { signal: AbortSignal.timeout(8_000) })));
        const creation = devices.map(socket => activityEvent(socket, group.id));
        const first = await create();
        await Promise.all(creation);
        const second = await create();
        const firstPath = `/outings/${first.id}`;
        const secondPath = `/outings/${second.id}`;
        const clientMessageId = randomUUID();
        const send = (text: string, key = randomUUID()) =>
          request("POST", firstPath + "/messages", "owner", 201, { text, clientMessageId: key });
        const messageEvent = devices.map(socket => activityEvent(socket, group.id));
        const message = await send("First", clientMessageId);
        await Promise.all(messageEvent);
        assert.equal((await send("Duplicate", clientMessageId)).id, message.id);
        const newer = await send("Second");
        await request("POST", firstPath + "/messages", "reader", 201, { text: "Own message" });
        assert.deepEqual(counts((await list("reader"))[0]), [2, 2, 2]);
        assert.deepEqual(counts((await list("owner"))[0]), [1, 0, 0]);

        // A late membership cannot count existing outings, rounds, or messages.
        await prisma.group_members.update({
          where: { group_id_user_id: { group_id: group.id, user_id: later.id } },
          data: { joined_at: new Date(Date.now() + 1_000) },
        });
        assert.deepEqual(counts((await list("later"))[0]), [0, 0, 0]);
        const outside = await list("outsider");
        assert.deepEqual(outside.map((item: { id: string }) => item.id), [foreign.id]);
        await request("PATCH", firstPath + "/activity-view", "outsider", 403, {});
        await request("PATCH", firstPath + "/read", "outsider", 403, { through_message_id: message.id });

        assert.deepEqual(counts(await request("GET", `/groups/${group.id}`, "reader", 200)), [2, 2, 2]);
        const receiptEvent = activityEvent(devices[1], group.id);
        await request("PATCH", firstPath + "/read", "reader", 200, { through_message_id: message.id });
        await receiptEvent;
        await request("PATCH", firstPath + "/read", "reader", 200, { through_message_id: message.id });
        assert.deepEqual(counts((await list("reader"))[0]), [1, 2, 2]);

        await request("PATCH", firstPath + "/activity-view", "reader", 200, {});
        await request("PATCH", firstPath + "/activity-view", "reader", 200, {});
        assert.deepEqual(counts((await list("reader"))[0]), [1, 1, 2]);
        await request("PATCH", firstPath + "/activity-view", "reader", 200, { round_number: 1 });
        await request("PATCH", firstPath + "/activity-view", "reader", 200, { round_number: 1 });
        assert.equal(await prisma.outing_votes.count({ where: { outing_id: first.id, user_id: reader.id } }), 0);
        assert.deepEqual(counts((await list("reader"))[0]), [1, 1, 1]);

        await endVotingRound(prisma, second.id);
        assert.deepEqual(counts((await list("reader"))[0]), [1, 1, 0]);
        await request("POST", secondPath + "/cancel", "owner", 200, {});
        await request("DELETE", firstPath + "/messages/" + newer.id, "owner", 200);
        assert.deepEqual(counts((await list("reader"))[0]), [0, 0, 0]);
        await request("DELETE", secondPath, "owner", 200);
        assert.deepEqual(counts((await list("reader"))[0]), [0, 0, 0]);
      } finally {
        devices.forEach(socket => socket.disconnect());
        await io.close();
        bindChatEmitter(null);
      }
    });
  } finally {
    const owned = actors.map(actor => actor.id);
    await prisma.outings.deleteMany({ where: { created_by: { in: owned } } });
    await prisma.groups.deleteMany({ where: { id: { in: groups } } });
    await prisma.users.deleteMany({ where: { id: { in: owned } } });
    await deleteApp(firebase);
    await prisma.$disconnect();
  }
});
