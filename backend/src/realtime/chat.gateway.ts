import { observeSocketAck } from "../monitoring/socket.js";
import { increment } from "../monitoring/metrics.js";
import { report } from "../monitoring/issues.js";
import type { Server, Socket } from "socket.io";
import { z } from "zod";
import { prisma } from "../config/database.js";
import { assertCanChat, assertChatParticipant } from "../services/chat/chat-access.js";
import { ConflictError } from "../utils/errors.js";
import { outingRealtimeUsers } from "./data-changes.js";
import { outingChatRoom } from "./rooms.js";

const outingIdSchema = z.object({
  outingId: z.uuid(),
});

const typingPayloadSchema = z.object({
  outingId: z.uuid(),
  isTyping: z.boolean(),
});

export type ChatGatewayDeps = {
  assertParticipant?: typeof assertChatParticipant;
  assertCanChat?: typeof assertCanChat;
  listAudience?: (outingId: string) => Promise<string[]>;
  lookupDisplayName?: (uid: string) => Promise<string | null>;
  now?: () => number;
  typingMinIntervalMs?: number;
};

type Ack = (payload: {
  ok: boolean;
  error?: string;
  room?: string;
}) => void;

function safeAck(ack: unknown, payload: Parameters<Ack>[0]) {
  if (typeof ack === "function") {
    (ack as Ack)(payload);
  }
}

function uidOf(socket: Socket): string | null {
  const uid = socket.data?.uid;
  return typeof uid === "string" && uid.length > 0 ? uid : null;
}

async function defaultLookupDisplayName(uid: string): Promise<string | null> {
  const user = await prisma.users.findFirst({
    where: { id: uid, status: "active" },
    select: { name: true },
  });
  return user?.name ?? null;
}

/**
 * Registers outing chat room join/leave and ephemeral typing handlers.
 * Membership is always checked server-side; clients cannot self-authorize rooms
 * or spoof typing sender identity/display names.
 */
export function registerChatGateway(io: Server, deps: ChatGatewayDeps = {}): void {
  const assertParticipant = deps.assertParticipant ?? assertChatParticipant;
  const canChat = deps.assertCanChat ?? assertCanChat;
  const listAudience = deps.listAudience ?? ((outingId: string) => outingRealtimeUsers(outingId, false));
  const lookupDisplayName = deps.lookupDisplayName ?? defaultLookupDisplayName;
  const now = deps.now ?? Date.now;
  const typingMinIntervalMs = deps.typingMinIntervalMs ?? 500;

  const broadcastTyping = async (
    outingId: string,
    uid: string,
    displayName: string,
    isTyping: boolean,
  ): Promise<void> => {
    const room = outingChatRoom(outingId);
    const sockets = await io.in(room).fetchSockets();
    if (sockets.length === 0) return;
    const audience = new Set(await listAudience(outingId));
    const payload = {
      outing_id: outingId,
      user_id: uid,
      display_name: displayName,
      is_typing: isTyping,
      timestamp: new Date(now()).toISOString(),
    };
    for (const target of sockets) {
      if (!audience.has(target.data.uid)) {
        await target.leave(room);
      } else if (target.data.uid !== uid) {
        target.emit("outing:typing", payload);
      }
    }
  };

  io.on("connection", (socket) => {
    // An authorization query may finish after leave/disconnect. Invalidate its
    // intent before awaiting so a late join cannot resurrect a closed screen.
    const joins = new Map<string, object>();
    const activeTypingOutings = new Set<string>();
    const lastTypingAt = new Map<string, number>();

    const stopActiveTyping = async (outingId: string, uid: string): Promise<void> => {
      if (!activeTypingOutings.delete(outingId)) return;
      lastTypingAt.delete(outingId);
      try {
        const displayName = await lookupDisplayName(uid);
        await broadcastTyping(outingId, uid, displayName?.trim() ?? "", false);
      } catch (error) {
        report(error, "socket", "chat_typing_stop");
      }
    };

    socket.on("disconnect", () => {
      joins.clear();
      const uid = uidOf(socket);
      const outings = [...activeTypingOutings];
      if (uid && outings.length > 0) {
        void Promise.all(outings.map((outingId) => stopActiveTyping(outingId, uid)));
      } else {
        activeTypingOutings.clear();
        lastTypingAt.clear();
      }
    });

    socket.on("outing:join", async (raw: unknown, callback?: unknown) => {
      const ack = observeSocketAck("outing:join", callback);
      const uid = uidOf(socket);
      if (!uid) {
        safeAck(ack, { ok: false, error: "UNAUTHORIZED" });
        return;
      }

      const parsed = outingIdSchema.safeParse(raw);
      if (!parsed.success) {
        safeAck(ack, { ok: false, error: "INVALID_OUTING_ID" });
        return;
      }

      const { outingId } = parsed.data;
      const intent = {};
      if (joins.has(outingId)) increment("socket_overlapping_joins_total", { event: "outing:join" });
      joins.set(outingId, intent);
      try {
        await assertParticipant(outingId, uid);
      } catch (error) {
        report(error, "socket", "chat_join");
        if (!socket.connected || joins.get(outingId) !== intent) return;
        joins.delete(outingId);
        await socket.leave(outingChatRoom(outingId));
        safeAck(ack, { ok: false, error: "FORBIDDEN" });
        return;
      }

      const room = outingChatRoom(outingId);
      if (!socket.connected || joins.get(outingId) !== intent) return;
      await socket.join(room);
      if (!socket.connected || joins.get(outingId) !== intent) {
        if (!joins.has(outingId)) await socket.leave(room);
        return;
      }
      joins.delete(outingId);
      safeAck(ack, { ok: true, room });
    });

    socket.on("outing:leave", async (raw: unknown, callback?: unknown) => {
      const ack = observeSocketAck("outing:leave", callback);
      const parsed = outingIdSchema.safeParse(raw);
      if (!parsed.success) {
        safeAck(ack, { ok: false, error: "INVALID_OUTING_ID" });
        return;
      }

      const { outingId } = parsed.data;
      const room = outingChatRoom(outingId);
      joins.delete(outingId);
      const uid = uidOf(socket);
      if (uid && activeTypingOutings.has(outingId)) {
        await stopActiveTyping(outingId, uid);
      }
      await socket.leave(room);
      safeAck(ack, { ok: true, room });
    });

    socket.on("outing:typing", async (raw: unknown, callback?: unknown) => {
      const ack = observeSocketAck("outing:typing", callback);
      const uid = uidOf(socket);
      if (!uid) {
        safeAck(ack, { ok: false, error: "UNAUTHORIZED" });
        return;
      }

      const parsed = typingPayloadSchema.safeParse(raw);
      if (!parsed.success) {
        safeAck(ack, { ok: false, error: "INVALID_PAYLOAD" });
        return;
      }

      const { outingId, isTyping } = parsed.data;
      if (isTyping) {
        const ts = now();
        const prev = lastTypingAt.get(outingId);
        if (prev !== undefined && ts - prev < typingMinIntervalMs) {
          safeAck(ack, { ok: false, error: "RATE_LIMITED" });
          return;
        }
      }

      const room = outingChatRoom(outingId);
      if (!socket.rooms.has(room)) {
        safeAck(ack, { ok: false, error: "NOT_IN_ROOM" });
        return;
      }

      try {
        if (isTyping) {
          await canChat(outingId, uid);
        } else {
          await assertParticipant(outingId, uid);
        }
      } catch (error) {
        activeTypingOutings.delete(outingId);
        lastTypingAt.delete(outingId);
        if (error instanceof ConflictError) {
          safeAck(ack, { ok: false, error: "CHAT_CLOSED" });
          return;
        }
        report(error, "socket", "chat_typing");
        await socket.leave(room);
        safeAck(ack, { ok: false, error: "FORBIDDEN" });
        return;
      }

      let displayName: string | null = null;
      try {
        displayName = await lookupDisplayName(uid);
      } catch (error) {
        report(error, "socket", "chat_typing_profile");
      }
      const trimmedName = displayName?.trim() ?? "";
      if (!trimmedName) {
        activeTypingOutings.delete(outingId);
        lastTypingAt.delete(outingId);
        await socket.leave(room);
        safeAck(ack, { ok: false, error: "FORBIDDEN" });
        return;
      }

      if (isTyping && (!socket.connected || !socket.rooms.has(room))) {
        safeAck(ack, { ok: false, error: "NOT_IN_ROOM" });
        return;
      }

      if (isTyping) {
        activeTypingOutings.add(outingId);
        lastTypingAt.set(outingId, now());
      } else {
        activeTypingOutings.delete(outingId);
        lastTypingAt.delete(outingId);
      }

      try {
        await broadcastTyping(outingId, uid, trimmedName, isTyping);
      } catch (error) {
        report(error, "socket", "chat_typing_broadcast");
      }
      safeAck(ack, { ok: true });
    });
  });
}
