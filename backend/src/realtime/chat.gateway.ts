import { observeSocketAck } from "../monitoring/socket.js";
import { increment } from "../monitoring/metrics.js";
import { report } from "../monitoring/issues.js";
import type { Server, Socket } from "socket.io";
import { z } from "zod";
import { assertChatParticipant } from "../services/chat/chat-access.js";
import { outingChatRoom } from "./rooms.js";

const outingIdSchema = z.object({
  outingId: z.uuid(),
});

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

/**
 * Registers outing chat room join/leave handlers.
 * Membership is always checked server-side; clients cannot self-authorize rooms.
 */
export function registerChatGateway(io: Server): void {
  io.on("connection", (socket) => {
    // An authorization query may finish after leave/disconnect. Invalidate its
    // intent before awaiting so a late join cannot resurrect a closed screen.
    const joins = new Map<string, object>();
    socket.on("disconnect", () => joins.clear());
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
        await assertChatParticipant(outingId, uid);
      } catch (error) {
          report(error,"socket","chat_join");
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

      const room = outingChatRoom(parsed.data.outingId);
      joins.delete(parsed.data.outingId);
      await socket.leave(room);
      safeAck(ack, { ok: true, room });
    });
  });
}
