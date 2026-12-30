import { errorCode, logger } from "../monitoring/logger.js";
import type { Server } from "socket.io";
import type { ChatMessage, ChatMessageStatusUpdate, ChatRead } from "../types/chat/chat.types.js";
import { outingChatRoom, userRealtimeRoom } from "./rooms.js";

let io: Server | null = null;
let resolveCurrentAudience: ((outingId: string) => Promise<string[]>) | null = null;

export function bindChatEmitter(
  server: Server | null,
  options?: { resolveAudience?: (outingId: string) => Promise<string[]> },
): void {
  io = server;
  resolveCurrentAudience = server ? (options?.resolveAudience ?? null) : null;
}

async function currentOutingAudience(outingId: string): Promise<Set<string>> {
  if (resolveCurrentAudience) {
    return new Set(await resolveCurrentAudience(outingId));
  }
  const { outingRealtimeUsers } = await import("./data-changes.js");
  return new Set(await outingRealtimeUsers(outingId, false));
}

export function getChatIo(): Server | null {
  return io;
}

/** JSON-safe message payload mirroring REST Prisma rows. */
export function serializeChatMessage(message: ChatMessage) {
  return {
    id: message.id,
    outing_id: message.outing_id,
    sender_id: message.sender_id,
    sender: message.sender,
    avatar: message.avatar,
    message_type: message.message_type,
    text: message.text,
    audio_url: message.audio_url ?? null,
    audio_duration_ms: message.audio_duration_ms ?? null,
    audio_waveform: message.audio_waveform ?? null,
    reply_to_message_id: message.reply_to_message_id ?? null,
    reply_to: message.reply_to ?? null,
    delivery_status: message.delivery_status ?? "sent",
    total_recipients: message.total_recipients ?? 0,
    delivered_count: message.delivered_count ?? 0,
    read_count: message.read_count ?? 0,
    sent_at:
      message.sent_at instanceof Date
        ? message.sent_at.toISOString()
        : message.sent_at,
    client_message_id: message.client_message_id,
  };
}

export function serializeChatRead(read: ChatRead) {
  return {
    outing_id: read.outing_id,
    user_id: read.user_id,
    last_read_at:
      read.last_read_at instanceof Date
        ? read.last_read_at.toISOString()
        : read.last_read_at,
  };
}

/**
 * Fan-out after REST persistence. Delivery only — never persists.
 * Clients dedupe by message `id`.
 */
export async function emitOutingMessage(
  outingId: string, message: ChatMessage, audience: readonly string[],
): Promise<void> {
  if (!io || audience.length === 0) return;
  const authorized = new Set(audience);
  // Room membership can outlive a removed group/outing membership.
  const payload = serializeChatMessage(message);
  try {
    const sockets = await io.in(outingChatRoom(outingId)).fetchSockets();
    if (!sockets.length) return;
    const current = await currentOutingAudience(outingId);
    for (const socket of sockets) {
      if (!current.has(socket.data.uid)) await socket.leave(outingChatRoom(outingId));
      else if (authorized.has(socket.data.uid)) socket.emit("outing:message", payload);
    }
  } catch (error) {
    logger.warn({ errorCode: errorCode(error) }, "Chat event delivery failed");
  }
}

export async function emitOutingRead(outingId: string, read: ChatRead): Promise<void> {
  if (!io) return;
  try {
    const sockets = await io.in(outingChatRoom(outingId)).fetchSockets();
    if (sockets.length === 0) return;
    const audience = await currentOutingAudience(outingId);
    for (const socket of sockets) {
      if (audience.has(socket.data.uid)) socket.emit("outing:read", serializeChatRead(read));
      else await socket.leave(outingChatRoom(outingId));
    }
  } catch (error) {
    logger.warn({ errorCode: errorCode(error) }, "Chat read event delivery failed");
  }
}

export async function emitOutingMessageStatus(
  outingId: string,
  updates: readonly ChatMessageStatusUpdate[],
): Promise<void> {
  if (!io || updates.length === 0) return;
  try {
    const sockets = await io.in(outingChatRoom(outingId)).fetchSockets();
    if (sockets.length === 0) return;
    const audience = await currentOutingAudience(outingId);
    const payload = { outing_id: outingId, updates };
    for (const socket of sockets) {
      if (audience.has(socket.data.uid)) socket.emit("outing:message_status", payload);
      else await socket.leave(outingChatRoom(outingId));
    }
  } catch (error) {
    logger.warn({ errorCode: errorCode(error) }, "Chat status event delivery failed");
  }
}

/** Invalidates the roster for currently authorized participants. */
export function emitOutingArrivalChanged(outingId: string, participantIds: string[]): void {
  if (participantIds.length === 0) return;
  io?.to(participantIds.map(userRealtimeRoom)).emit("outing:arrival_changed", { outing_id: outingId });
}
