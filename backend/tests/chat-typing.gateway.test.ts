import assert from "node:assert/strict";
import { createServer } from "node:http";
import { once } from "node:events";
import test from "node:test";
import { Server } from "socket.io";
import { io as connect, type Socket as ClientSocket } from "socket.io-client";
import { watchSocketServer } from "../src/monitoring/socket.js";
import { registerChatGateway } from "../src/realtime/chat.gateway.js";
import { outingChatRoom } from "../src/realtime/rooms.js";
import { eventBudget } from "../src/realtime/socket-server.js";
import { ConflictError, ForbiddenError } from "../src/utils/errors.js";

const outingA = "11111111-1111-4111-8111-111111111111";
const outingB = "22222222-2222-4222-8222-222222222222";

type TypingEvent = {
  outing_id: string;
  user_id: string;
  display_name: string;
  is_typing: boolean;
  timestamp: string;
};

async function startHarness(t: test.TestContext, options?: {
  members?: Record<string, Set<string>>;
  closed?: Set<string>;
  names?: Record<string, string>;
  now?: () => number;
  typingMinIntervalMs?: number;
}) {
  const members = options?.members ?? {
    [outingA]: new Set(["alice", "bob"]),
    [outingB]: new Set(["charlie"]),
  };
  const closed = options?.closed ?? new Set<string>();
  const names = options?.names ?? {
    alice: "Ahmed",
    bob: "Mohamed",
    charlie: "Sara",
    mallory: "Mallory",
  };

  const http = createServer();
  const io = new Server(http);
  io.use((socket, next) => {
    const uid = socket.handshake.auth?.uid;
    if (typeof uid !== "string" || !uid) return next(new Error("UNAUTHORIZED"));
    socket.data.uid = uid;
    next();
  });
  watchSocketServer(io);
  registerChatGateway(io, {
    assertParticipant: async (outingId, uid) => {
      if (!members[outingId]?.has(uid)) throw new ForbiddenError("NOT_A_PARTICIPANT");
      return { status: "confirmed", scheduled_at: null, group_id: null, eligible: true };
    },
    assertCanChat: async (outingId, uid) => {
      if (!members[outingId]?.has(uid)) throw new ForbiddenError("NOT_A_PARTICIPANT");
      if (closed.has(outingId)) throw new ConflictError("CHAT_CLOSED");
    },
    listAudience: async (outingId) => [...(members[outingId] ?? [])],
    lookupDisplayName: async (uid) => names[uid] ?? null,
    now: options?.now,
    typingMinIntervalMs: options?.typingMinIntervalMs,
  });

  http.listen(0, "127.0.0.1");
  await once(http, "listening");
  const address = http.address();
  assert.ok(address && typeof address !== "string");
  const url = `http://127.0.0.1:${address.port}`;

  const clients: ClientSocket[] = [];
  const open = async (uid: string) => {
    const client = connect(url, { transports: ["websocket"], auth: { uid } });
    clients.push(client);
    await once(client, "connect");
    return client;
  };

  t.after(() => {
    for (const c of clients) c.close();
    io.close();
  });

  return { io, open, members, closed };
}

function waitForNoEvent(socket: ClientSocket, event: string, ms = 120): Promise<void> {
  return new Promise((resolve, reject) => {
    const onEvent = (payload: unknown) => {
      clearTimeout(timer);
      reject(new Error(`Unexpected ${event}: ${JSON.stringify(payload)}`));
    };
    const timer = setTimeout(() => {
      socket.off(event, onEvent);
      resolve();
    }, ms);
    socket.once(event, onEvent);
  });
}

test("typing broadcasts server-derived identity only to other participants in the same outing", { timeout: 5000 }, async (t) => {
  const { open } = await startHarness(t);
  const alice = await open("alice");
  const bob = await open("bob");
  const charlie = await open("charlie");

  assert.equal((await alice.emitWithAck("outing:join", { outingId: outingA })).ok, true);
  assert.equal((await bob.emitWithAck("outing:join", { outingId: outingA })).ok, true);
  assert.equal((await charlie.emitWithAck("outing:join", { outingId: outingB })).ok, true);

  const bobEvent = once(bob, "outing:typing") as Promise<[TypingEvent]>;
  const aliceEcho = waitForNoEvent(alice, "outing:typing");
  const charlieIsolation = waitForNoEvent(charlie, "outing:typing");

  // Client attempts to spoof userId and displayName; server must ignore them.
  const ack = await alice.emitWithAck("outing:typing", {
    outingId: outingA,
    isTyping: true,
    userId: "charlie",
    displayName: "Spoofed Name",
  });
  assert.equal(ack.ok, true);

  const [payload] = await bobEvent;
  assert.equal(payload.outing_id, outingA);
  assert.equal(payload.user_id, "alice");
  assert.equal(payload.display_name, "Ahmed");
  assert.equal(payload.is_typing, true);
  assert.ok(Number.isFinite(Date.parse(payload.timestamp)));

  await Promise.all([aliceEcho, charlieIsolation]);
});

test("typing validates payload, room membership, authorization, and closed chat", { timeout: 5000 }, async (t) => {
  const { io, open, members, closed } = await startHarness(t);
  const alice = await open("alice");
  const bob = await open("bob");

  assert.equal((await alice.emitWithAck("outing:typing", { outingId: "bad", isTyping: "yes" })).error, "INVALID_PAYLOAD");
  assert.equal((await alice.emitWithAck("outing:typing", { outingId: outingA, isTyping: true })).error, "NOT_IN_ROOM");

  assert.equal((await alice.emitWithAck("outing:join", { outingId: outingA })).ok, true);
  assert.equal((await bob.emitWithAck("outing:join", { outingId: outingA })).ok, true);

  // Closed chat rejects starting typing.
  closed.add(outingA);
  const bobNoClosedEvent = waitForNoEvent(bob, "outing:typing");
  assert.equal((await alice.emitWithAck("outing:typing", { outingId: outingA, isTyping: true })).error, "CHAT_CLOSED");
  await bobNoClosedEvent;
  closed.delete(outingA);

  // Revoked member is rejected and evicted from the room.
  members[outingA]!.delete("alice");
  const bobNoRevokedEvent = waitForNoEvent(bob, "outing:typing");
  assert.equal((await alice.emitWithAck("outing:typing", { outingId: outingA, isTyping: true })).error, "FORBIDDEN");
  assert.equal(io.sockets.sockets.get(alice.id!)?.rooms.has(outingChatRoom(outingA)), false);
  await bobNoRevokedEvent;
});

test("leaving or disconnecting automatically emits typing stop to remaining participants", { timeout: 5000 }, async (t) => {
  const { open } = await startHarness(t, { typingMinIntervalMs: 0 });
  const alice = await open("alice");
  const bob = await open("bob");

  assert.equal((await alice.emitWithAck("outing:join", { outingId: outingA })).ok, true);
  assert.equal((await bob.emitWithAck("outing:join", { outingId: outingA })).ok, true);

  const startLeave = once(bob, "outing:typing") as Promise<[TypingEvent]>;
  assert.equal((await alice.emitWithAck("outing:typing", { outingId: outingA, isTyping: true })).ok, true);
  assert.equal((await startLeave)[0].is_typing, true);

  const stopOnLeave = once(bob, "outing:typing") as Promise<[TypingEvent]>;
  await alice.emitWithAck("outing:leave", { outingId: outingA });
  const [leaveStop] = await stopOnLeave;
  assert.equal(leaveStop.user_id, "alice");
  assert.equal(leaveStop.is_typing, false);

  // Rejoin and disconnect abruptly while typing.
  assert.equal((await alice.emitWithAck("outing:join", { outingId: outingA })).ok, true);
  const startDisconnect = once(bob, "outing:typing") as Promise<[TypingEvent]>;
  assert.equal((await alice.emitWithAck("outing:typing", { outingId: outingA, isTyping: true })).ok, true);
  assert.equal((await startDisconnect)[0].is_typing, true);

  const stopOnDisconnect = once(bob, "outing:typing") as Promise<[TypingEvent]>;
  alice.disconnect();
  const [disconnectStop] = await stopOnDisconnect;
  assert.equal(disconnectStop.user_id, "alice");
  assert.equal(disconnectStop.is_typing, false);
});

test("typing enforces per-outing interval and global eventBudget", { timeout: 5000 }, async (t) => {
  let clock = 1_000;
  const { open } = await startHarness(t, {
    now: () => clock,
    typingMinIntervalMs: 500,
  });
  const alice = await open("alice");
  const bob = await open("bob");
  assert.equal((await alice.emitWithAck("outing:join", { outingId: outingA })).ok, true);
  assert.equal((await bob.emitWithAck("outing:join", { outingId: outingA })).ok, true);

  assert.equal((await alice.emitWithAck("outing:typing", { outingId: outingA, isTyping: true })).ok, true);
  clock += 200;
  assert.equal((await alice.emitWithAck("outing:typing", { outingId: outingA, isTyping: true })).error, "RATE_LIMITED");
  // Stop events are not blocked by the start interval.
  assert.equal((await alice.emitWithAck("outing:typing", { outingId: outingA, isTyping: false })).ok, true);
  clock += 400;
  assert.equal((await alice.emitWithAck("outing:typing", { outingId: outingA, isTyping: true })).ok, true);

  const allow = eventBudget();
  for (let i = 0; i < 20; i++) {
    assert.equal(allow("outing:typing", 50_000), true);
  }
  assert.equal(allow("outing:typing", 50_000), false);
});
