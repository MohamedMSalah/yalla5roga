import { logger } from "../monitoring/logger.js";
import { observeSocketAck } from "../monitoring/socket.js";
import { increment } from "../monitoring/metrics.js";
import { report } from "../monitoring/issues.js";
import type { Server, Socket } from "socket.io";
import { z } from "zod";
import { prisma } from "../config/database.js";
import { assertCanChat, assertChatParticipant } from "../services/chat/chat-access.js";
import {
  MAX_CHAT_AUDIO_DURATION_MS,
  MIN_CHAT_AUDIO_DURATION_MS,
} from "../services/media/audio-validation.js";
import { AcknowledgeMessagesUseCase } from "../usecases/chat/acknowledge-messages.usecase.js";
import { SendMessageUseCase } from "../usecases/chat/send-message.usecase.js";
import { voiceWaveformSchema } from "../validators/chat/chat.validator.js";
import type { ChatMessage, ChatMessageStatusUpdate } from "../types/chat/chat.types.js";
import { ConflictError, ForbiddenError, NotFoundError, ValidationError } from "../utils/errors.js";
import { serializeChatMessage } from "./chat-emitter.js";
import { outingRealtimeUsers } from "./data-changes.js";
import { outingChatRoom } from "./rooms.js";

const outingIdSchema = z.object({
  outingId: z.uuid(),
});

const typingPayloadSchema = z.object({
  outingId: z.uuid(),
  isTyping: z.boolean(),
});

const recordingPayloadSchema = z.object({
  outingId: z.uuid(),
  isRecording: z.boolean(),
});

const sendVoicePayloadSchema = z.object({
  outingId: z.uuid(),
  audioMediaId: z.uuid(),
  audioDurationMs: z
    .number()
    .int()
    .min(MIN_CHAT_AUDIO_DURATION_MS)
    .max(MAX_CHAT_AUDIO_DURATION_MS),
  audioWaveform: voiceWaveformSchema.optional(),
  replyToMessageId: z.uuid().optional().nullable(),
  clientMessageId: z.uuid().optional(),
});

const receiptAckPayloadSchema = z.object({
  outingId: z.uuid(),
  messageIds: z.array(z.uuid()).min(1).max(100),
});

export type ChatGatewayDeps = {
  assertParticipant?: typeof assertChatParticipant;
  assertCanChat?: typeof assertCanChat;
  listAudience?: (outingId: string) => Promise<string[]>;
  lookupDisplayName?: (uid: string) => Promise<string | null>;
  sendVoiceMessage?: (input: {
    outingId: string;
    senderId: string;
    audioMediaId: string;
    audioDurationMs: number;
    audioWaveform?: number[];
    replyToMessageId?: string | null;
    clientMessageId?: string;
  }) => Promise<ChatMessage>;
  acknowledgeDelivered?: (
    outingId: string,
    userId: string,
    messageIds: string[],
  ) => Promise<ChatMessageStatusUpdate[]>;
  acknowledgeRead?: (
    outingId: string,
    userId: string,
    messageIds: string[],
  ) => Promise<ChatMessageStatusUpdate[]>;
  now?: () => number;
  typingMinIntervalMs?: number;
  recordingMinIntervalMs?: number;
};

type Ack = (payload: {
  ok: boolean;
  error?: string;
  room?: string;
  message?: ReturnType<typeof serializeChatMessage>;
  updates?: ChatMessageStatusUpdate[];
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
  const sendVoiceMessage =
    deps.sendVoiceMessage ??
    ((input) =>
      new SendMessageUseCase().execute({
        outing_id: input.outingId,
        sender_id: input.senderId,
        message_type: "voice",
        text: "",
        audio_media_id: input.audioMediaId,
        audio_duration_ms: input.audioDurationMs,
        audio_waveform: input.audioWaveform ?? null,
        reply_to_message_id: input.replyToMessageId ?? null,
        client_message_id: input.clientMessageId ?? null,
      }));
  const defaultReceipts = new AcknowledgeMessagesUseCase();
  const acknowledgeDelivered =
    deps.acknowledgeDelivered ??
    ((outingId, userId, messageIds) =>
      defaultReceipts.markDelivered(outingId, userId, messageIds));
  const acknowledgeRead =
    deps.acknowledgeRead ??
    ((outingId, userId, messageIds) =>
      defaultReceipts.markRead(outingId, userId, messageIds));
  const now = deps.now ?? Date.now;
  const typingMinIntervalMs = deps.typingMinIntervalMs ?? 500;
  const recordingMinIntervalMs = deps.recordingMinIntervalMs ?? 500;

  const broadcastPresence = async (
    event: "outing:typing" | "outing:recording",
    stateKey: "is_typing" | "is_recording",
    outingId: string,
    uid: string,
    displayName: string,
    active: boolean,
  ): Promise<void> => {
    const room = outingChatRoom(outingId);
    const sockets = await io.in(room).fetchSockets();
    if (sockets.length === 0) return;
    const audience = new Set(await listAudience(outingId));
    const payload = {
      outing_id: outingId,
      user_id: uid,
      display_name: displayName,
      [stateKey]: active,
      timestamp: new Date(now()).toISOString(),
    };
    for (const target of sockets) {
      if (!audience.has(target.data.uid)) {
        await target.leave(room);
      } else if (target.data.uid !== uid) {
        target.emit(event, payload);
      }
    }
  };

  io.on("connection", (socket) => {
    // An authorization query may finish after leave/disconnect. Invalidate its
    // intent before awaiting so a late join cannot resurrect a closed screen.
    const joins = new Map<string, object>();
    const activeTypingOutings = new Set<string>();
    const lastTypingAt = new Map<string, number>();
    const activeRecordingOutings = new Set<string>();
    const lastRecordingAt = new Map<string, number>();

    const stopActiveTyping = async (outingId: string, uid: string): Promise<void> => {
      if (!activeTypingOutings.delete(outingId)) return;
      lastTypingAt.delete(outingId);
      try {
        const displayName = await lookupDisplayName(uid);
        await broadcastPresence("outing:typing", "is_typing", outingId, uid, displayName?.trim() ?? "", false);
      } catch (error) {
        report(error, "socket", "chat_typing_stop");
      }
    };

    const stopActiveRecording = async (outingId: string, uid: string): Promise<void> => {
      if (!activeRecordingOutings.delete(outingId)) return;
      lastRecordingAt.delete(outingId);
      try {
        const displayName = await lookupDisplayName(uid);
        await broadcastPresence("outing:recording", "is_recording", outingId, uid, displayName?.trim() ?? "", false);
      } catch (error) {
        report(error, "socket", "chat_recording_stop");
      }
    };

    socket.on("disconnect", () => {
      joins.clear();
      const uid = uidOf(socket);
      const typingOutings = [...activeTypingOutings];
      const recordingOutings = [...activeRecordingOutings];
      if (uid && (typingOutings.length > 0 || recordingOutings.length > 0)) {
        void Promise.all([
          ...typingOutings.map((outingId) => stopActiveTyping(outingId, uid)),
          ...recordingOutings.map((outingId) => stopActiveRecording(outingId, uid)),
        ]);
      } else {
        activeTypingOutings.clear();
        lastTypingAt.clear();
        activeRecordingOutings.clear();
        lastRecordingAt.clear();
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
      if (uid && activeRecordingOutings.has(outingId)) {
        await stopActiveRecording(outingId, uid);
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
        await broadcastPresence("outing:typing", "is_typing", outingId, uid, trimmedName, isTyping);
      } catch (error) {
        report(error, "socket", "chat_typing_broadcast");
      }
      safeAck(ack, { ok: true });
    });

    socket.on("outing:recording", async (raw: unknown, callback?: unknown) => {
      const ack = observeSocketAck("outing:recording", callback);
      const uid = uidOf(socket);
      if (!uid) {
        safeAck(ack, { ok: false, error: "UNAUTHORIZED" });
        return;
      }

      const parsed = recordingPayloadSchema.safeParse(raw);
      if (!parsed.success) {
        safeAck(ack, { ok: false, error: "INVALID_PAYLOAD" });
        return;
      }

      const { outingId, isRecording } = parsed.data;
      if (isRecording) {
        const ts = now();
        const prev = lastRecordingAt.get(outingId);
        if (prev !== undefined && ts - prev < recordingMinIntervalMs) {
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
        if (isRecording) {
          await canChat(outingId, uid);
        } else {
          await assertParticipant(outingId, uid);
        }
      } catch (error) {
        activeRecordingOutings.delete(outingId);
        lastRecordingAt.delete(outingId);
        if (error instanceof ConflictError) {
          safeAck(ack, { ok: false, error: "CHAT_CLOSED" });
          return;
        }
        report(error, "socket", "chat_recording");
        await socket.leave(room);
        safeAck(ack, { ok: false, error: "FORBIDDEN" });
        return;
      }

      let displayName: string | null = null;
      try {
        displayName = await lookupDisplayName(uid);
      } catch (error) {
        report(error, "socket", "chat_recording_profile");
      }
      const trimmedName = displayName?.trim() ?? "";
      if (!trimmedName) {
        activeRecordingOutings.delete(outingId);
        lastRecordingAt.delete(outingId);
        await socket.leave(room);
        safeAck(ack, { ok: false, error: "FORBIDDEN" });
        return;
      }

      if (isRecording && (!socket.connected || !socket.rooms.has(room))) {
        safeAck(ack, { ok: false, error: "NOT_IN_ROOM" });
        return;
      }

      if (isRecording) {
        activeRecordingOutings.add(outingId);
        lastRecordingAt.set(outingId, now());
      } else {
        activeRecordingOutings.delete(outingId);
        lastRecordingAt.delete(outingId);
      }

      try {
        await broadcastPresence("outing:recording", "is_recording", outingId, uid, trimmedName, isRecording);
      } catch (error) {
        report(error, "socket", "chat_recording_broadcast");
      }
      safeAck(ack, { ok: true });
    });

    socket.on("outing:send_voice", async (raw: unknown, callback?: unknown) => {
      const ack = observeSocketAck("outing:send_voice", callback);
      const uid = uidOf(socket);
      if (!uid) {
        safeAck(ack, { ok: false, error: "UNAUTHORIZED" });
        return;
      }

      const parsed = sendVoicePayloadSchema.safeParse(raw);
      if (!parsed.success) {
        safeAck(ack, { ok: false, error: "INVALID_PAYLOAD" });
        return;
      }

      const {
        outingId,
        audioMediaId,
        audioDurationMs,
        audioWaveform,
        replyToMessageId,
        clientMessageId,
      } = parsed.data;
      const room = outingChatRoom(outingId);
      if (!socket.rooms.has(room)) {
        logger.warn(
          { event: "socket_send_voice_rejected", outingId, mediaId: audioMediaId, clientMessageId, errorCode: "NOT_IN_ROOM" },
          "Socket voice send rejected because socket is not in room",
        );
        safeAck(ack, { ok: false, error: "NOT_IN_ROOM" });
        return;
      }

      try {
        const saved = await sendVoiceMessage({
          outingId,
          senderId: uid,
          audioMediaId,
          audioDurationMs,
          audioWaveform,
          replyToMessageId: replyToMessageId ?? null,
          clientMessageId,
        });
        if (activeRecordingOutings.has(outingId)) {
          await stopActiveRecording(outingId, uid);
        }
        logger.info(
          {
            event: "socket_send_voice_ok",
            outingId,
            messageId: saved.id,
            mediaId: audioMediaId,
            clientMessageId,
            durationMs: audioDurationMs,
          },
          "Socket voice note persisted and acknowledged",
        );
        safeAck(ack, { ok: true, message: serializeChatMessage(saved) });
      } catch (error) {
        if (error instanceof ForbiddenError) {
          await socket.leave(room);
          safeAck(ack, { ok: false, error: "FORBIDDEN" });
          return;
        }
        if (error instanceof ConflictError) {
          safeAck(ack, { ok: false, error: error.message || "CONFLICT" });
          return;
        }
        if (error instanceof NotFoundError) {
          safeAck(ack, { ok: false, error: "NOT_FOUND" });
          return;
        }
        if (error instanceof ValidationError) {
          safeAck(ack, { ok: false, error: "INVALID_MEDIA" });
          return;
        }
        logger.warn(
          { event: "socket_send_voice_failed", outingId, mediaId: audioMediaId, clientMessageId, errorCode: "SEND_FAILED" },
          "Socket voice note send failed",
        );
        report(error, "socket", "chat_send_voice");
        safeAck(ack, { ok: false, error: "SEND_FAILED" });
      }
    });

    const handleReceiptAck = (
      eventName: "outing:message_delivered" | "outing:message_read",
      handler: (outingId: string, uid: string, messageIds: string[]) => Promise<ChatMessageStatusUpdate[]>,
    ) => {
      socket.on(eventName, async (raw: unknown, callback?: unknown) => {
        const ack = observeSocketAck(eventName, callback);
        const uid = uidOf(socket);
        if (!uid) {
          safeAck(ack, { ok: false, error: "UNAUTHORIZED" });
          return;
        }
        const parsed = receiptAckPayloadSchema.safeParse(raw);
        if (!parsed.success) {
          safeAck(ack, { ok: false, error: "INVALID_PAYLOAD" });
          return;
        }
        const { outingId, messageIds } = parsed.data;
        const room = outingChatRoom(outingId);
        if (!socket.rooms.has(room)) {
          safeAck(ack, { ok: false, error: "NOT_IN_ROOM" });
          return;
        }
        try {
          const updates = await handler(outingId, uid, messageIds);
          safeAck(ack, { ok: true, updates });
        } catch (error) {
          if (error instanceof ForbiddenError) {
            await socket.leave(room);
            safeAck(ack, { ok: false, error: "FORBIDDEN" });
            return;
          }
          if (error instanceof NotFoundError) {
            safeAck(ack, { ok: false, error: "NOT_FOUND" });
            return;
          }
          report(error, "socket", eventName);
          safeAck(ack, { ok: false, error: "ACK_FAILED" });
        }
      });
    };

    handleReceiptAck("outing:message_delivered", acknowledgeDelivered);
    handleReceiptAck("outing:message_read", acknowledgeRead);
  });
}
