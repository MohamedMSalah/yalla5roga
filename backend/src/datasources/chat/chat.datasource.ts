import { Prisma } from "@prisma/client";
import { randomUUID } from "node:crypto";
import { prisma } from "../../config/database.js";
import {
  chatParticipantIds,
  mentionedUserIds,
} from "../../services/chat/chat-mentions.js";
import {
  persistNotifications,
  persistNotificationControl,
} from "../../services/notifications/persist-notification.js";
import { ConflictError, NotFoundError, ValidationError } from "../../utils/errors.js";
import { entityImageSelect, entityImageUrl } from "../../services/media/entity-image.js";
import { buildMediaReference } from "../../services/media/media.service.js";
import { assertCanChat, assertChatParticipant } from "../../services/chat/chat-access.js";
import { deletedAccountPlaceholder } from "../../services/users/account-deletion-access.js";
import type {
  ChatDeliveryStatus,
  ChatMessage,
  ChatMessageReceiptDetail,
  ChatMessageStatusUpdate,
  ChatMessageType,
  ChatReplyPreview,
  ChatHistoryPage,
  ChatRead,
  StoredChatRead,
  CreateChatMessageInput,
  UpsertChatReadInput,
} from "../../types/chat/chat.types.js";

const senderUserSelect = {
  name: true,
  status: true,
  media_assets_ref: { select: entityImageSelect },
} satisfies Prisma.usersSelect;

const senderProfile = {
  outing_participants_ref: { select: { users_via_user_id: { select: senderUserSelect } } },
  reply_to_message: {
    select: {
      id: true,
      sender_id: true,
      message_type: true,
      text: true,
      audio_duration_ms: true,
      deleted_at: true,
      outing_participants_ref: {
        select: { users_via_user_id: { select: { name: true, status: true } } },
      },
    },
  },
} satisfies Prisma.chat_messagesInclude;

function normalizeWaveform(raw: Prisma.JsonValue | null | undefined): number[] | null {
  if (!Array.isArray(raw)) return null;
  const out: number[] = [];
  for (const item of raw.slice(0, 64)) {
    if (typeof item === "number" && Number.isFinite(item)) {
      out.push(Math.max(0, Math.min(100, Math.round(item))));
    }
  }
  return out;
}

function deriveDeliveryStatus(
  totalRecipients: number,
  deliveredCount: number,
  readCount: number,
): ChatDeliveryStatus {
  if (totalRecipients > 0 && readCount >= totalRecipients) return "read";
  if (totalRecipients > 0 && deliveredCount >= totalRecipients) return "delivered";
  return "sent";
}

function projectReplyPreview(
  reply: Prisma.chat_messagesGetPayload<{ include: typeof senderProfile }>["reply_to_message"],
): ChatReplyPreview | null {
  if (!reply) return null;
  const user = reply.outing_participants_ref.users_via_user_id;
  const isDeletedAccount = user.status === "deletion_pending" || user.status === "deleted";
  const isDeleted = Boolean(reply.deleted_at) || isDeletedAccount;
  const replyType: ChatMessageType = reply.message_type === "voice" ? "voice" : "text";
  return {
    id: reply.id,
    sender_id: isDeletedAccount ? deletedAccountPlaceholder : reply.sender_id,
    sender: isDeletedAccount ? "Deleted account" : user.name,
    message_type: replyType,
    text: isDeleted ? "" : (reply.text ?? ""),
    audio_duration_ms: isDeleted ? null : reply.audio_duration_ms,
    is_deleted: isDeleted,
  };
}

function withSender(row: Prisma.chat_messagesGetPayload<{ include: typeof senderProfile }>): ChatMessage {
  const {
    outing_participants_ref,
    reply_to_message,
    reply_to_message_id,
    text,
    message_type,
    audio_media_id,
    audio_duration_ms,
    audio_waveform,
    edited_at,
    deleted_at,
    updated_at,
    ...message
  } = row;
  const normalizedType: ChatMessageType = message_type === "voice" ? "voice" : "text";
  const user = outing_participants_ref.users_via_user_id;
  const replyTo = projectReplyPreview(reply_to_message);
  if (user.status === "deletion_pending" || user.status === "deleted") {
    return {
      ...message,
      sender_id: deletedAccountPlaceholder,
      message_type: normalizedType,
      text: "",
      audio_url: null,
      audio_duration_ms: null,
      audio_waveform: null,
      reply_to_message_id: reply_to_message_id ?? null,
      reply_to: replyTo,
      delivery_status: "sent",
      total_recipients: 0,
      delivered_count: 0,
      read_count: 0,
      sender: "Deleted account",
      avatar: null,
    };
  }
  const deleted = Boolean(deleted_at);
  return {
    ...message,
    message_type: normalizedType,
    text: deleted ? "" : (text ?? ""),
    audio_url: deleted || !audio_media_id ? null : buildMediaReference(audio_media_id),
    audio_duration_ms: deleted ? null : audio_duration_ms,
    audio_waveform: deleted ? null : normalizeWaveform(audio_waveform),
    reply_to_message_id: reply_to_message_id ?? null,
    reply_to: deleted ? null : replyTo,
    delivery_status: "sent",
    total_recipients: 0,
    delivered_count: 0,
    read_count: 0,
    sender: user.name,
    avatar: entityImageUrl(user.media_assets_ref),
  };
}

function isUniqueViolation(error: unknown): boolean {
  return (
    error instanceof Prisma.PrismaClientKnownRequestError &&
    error.code === "P2002"
  );
}

type ReceiptStatsRow = {
  message_id: string;
  total_recipients: number;
  delivered_count: number;
  read_count: number;
};

async function queryReceiptStats(
  db: Prisma.TransactionClient,
  outingId: string,
  messageIds: readonly string[],
): Promise<Map<string, ChatMessageStatusUpdate>> {
  const uniqueIds = [...new Set(messageIds)];
  if (uniqueIds.length === 0) return new Map();
  const rows = await db.$queryRaw<ReceiptStatsRow[]>`
    SELECT r.message_id,
           COUNT(*)::int AS total_recipients,
           COUNT(r.delivered_at)::int AS delivered_count,
           COUNT(r.read_at)::int AS read_count
    FROM chat_message_receipts r
    JOIN users u ON u.id = r.recipient_id AND u.status = 'active'
    WHERE r.outing_id = ${outingId}::uuid
      AND r.message_id = ANY(${uniqueIds}::uuid[])
      AND v2_can_participate(r.outing_id, r.recipient_id)
    GROUP BY r.message_id
  `;
  const map = new Map<string, ChatMessageStatusUpdate>();
  for (const row of rows) {
    map.set(row.message_id, {
      message_id: row.message_id,
      delivery_status: deriveDeliveryStatus(
        row.total_recipients,
        row.delivered_count,
        row.read_count,
      ),
      total_recipients: row.total_recipients,
      delivered_count: row.delivered_count,
      read_count: row.read_count,
    });
  }
  return map;
}

async function hydrateReceiptStats(
  outingId: string,
  messages: ChatMessage[],
): Promise<ChatMessage[]> {
  if (messages.length === 0) return messages;
  const stats = await queryReceiptStats(
    prisma,
    outingId,
    messages.map((m) => m.id),
  );
  return messages.map((m) => {
    const s = stats.get(m.id);
    if (!s) return m;
    return {
      ...m,
      delivery_status: s.delivery_status,
      total_recipients: s.total_recipients,
      delivered_count: s.delivered_count,
      read_count: s.read_count,
    };
  });
}

export class ChatDatasource {
  async findMessageById(id: string): Promise<ChatMessage | null> {
    const message = await prisma.chat_messages.findUnique({
      where: { id },
      include: senderProfile,
    });
    if (!message) return null;
    const [hydrated] = await hydrateReceiptStats(message.outing_id, [withSender(message)]);
    return hydrated ?? null;
  }

  async findMessageByClientId(
    outingId: string, senderId: string, clientMessageId: string,
  ): Promise<ChatMessage | null> {
    const message = await prisma.chat_messages.findUnique({
      where: {
        outing_id_sender_id_client_message_id: {
          outing_id: outingId, sender_id: senderId, client_message_id: clientMessageId,
        },
      },
      include: senderProfile,
    });
    if (!message) return null;
    const [hydrated] = await hydrateReceiptStats(outingId, [withSender(message)]);
    return hydrated ?? null;
  }

  async findMessagesByOutingId(outingId: string, page?: ChatHistoryPage,
  ): Promise<ChatMessage[]> {
    const rows = await prisma.chat_messages.findMany({
      where: { outing_id: outingId },
      include: senderProfile,
      orderBy: [{ sent_at: page ? "desc" : "asc" }, { id: page ? "desc" : "asc" }],
      ...(page && { take: page.limit }),
      ...(page?.before && { cursor: { outing_id_id: { id: page.before, outing_id: outingId } }, skip: 1 }),
    });
    const ordered = (page ? rows.reverse() : rows).map(withSender);
    return hydrateReceiptStats(outingId, ordered);
  }

  /**
   * Inserts the message and seeds per-recipient delivery/read receipts inside
   * the same transaction. When client_message_id hits uniqueness on retry,
   * returns the previously stored message with current receipt stats.
   */
  async createMessage(data: CreateChatMessageInput): Promise<ChatMessage> {
    try {
      return await prisma.$transaction(async (tx) => {
        await tx.$queryRaw`SELECT id FROM outings WHERE id = ${data.outing_id}::uuid FOR SHARE`;
        const outing = await tx.outings.findUniqueOrThrow({
          where: { id: data.outing_id },
        });
        await assertCanChat(data.outing_id, data.sender_id, tx);
        const audience = await chatParticipantIds(outing, tx);
        if (data.reply_to_message_id) {
          const target = await tx.chat_messages.findUnique({
            where: {
              outing_id_id: { outing_id: data.outing_id, id: data.reply_to_message_id },
            },
            select: { id: true },
          });
          if (!target) {
            throw new NotFoundError("Reply target message");
          }
        }
        const isVoice = data.message_type === "voice";
        if (isVoice) {
          if (!data.audio_media_id) {
            throw new ValidationError("audio_media_id is required for voice messages");
          }
          const audioAsset = await tx.media_assets.findUnique({
            where: { id: data.audio_media_id },
            include: {
              chat_messages_via_audio_media_id: {
                select: { id: true, outing_id: true, sender_id: true, client_message_id: true },
                take: 1,
              },
            },
          });
          if (!audioAsset) throw new NotFoundError("Media asset");
          if (audioAsset.owner_user_id !== data.sender_id) {
            throw new ConflictError("Media asset belongs to another user");
          }
          if (audioAsset.purpose !== "chat" || audioAsset.status !== "ready" || !audioAsset.mime_type?.startsWith("audio/")) {
            throw new ValidationError("Voice message requires a confirmed chat audio asset");
          }
          const linked = audioAsset.chat_messages_via_audio_media_id[0];
          if (linked) {
            if (linked.outing_id !== data.outing_id) {
              throw new ConflictError("Audio asset belongs to another outing");
            }
            if (
              linked.sender_id !== data.sender_id ||
              !data.client_message_id ||
              linked.client_message_id !== data.client_message_id
            ) {
              throw new ConflictError("Audio asset is already attached to another message");
            }
          }
        }
        const created = withSender(await tx.chat_messages.create({
          data: {
            outing_id: data.outing_id,
            sender_id: data.sender_id,
            message_type: isVoice ? "voice" : "text",
            text: data.text?.trim() ? data.text.trim() : null,
            audio_media_id: isVoice ? data.audio_media_id ?? null : null,
            audio_duration_ms: isVoice ? data.audio_duration_ms ?? null : null,
            audio_waveform: isVoice && data.audio_waveform ? data.audio_waveform : undefined,
            reply_to_message_id: data.reply_to_message_id ?? null,
            client_message_id: data.client_message_id ?? randomUUID(),
          },
          include: senderProfile,
        }));
        const recipients = audience.filter((id) => id !== data.sender_id);
        if (recipients.length > 0) {
          await tx.chat_message_receipts.createMany({
            data: recipients.map((recipient_id) => ({
              message_id: created.id,
              outing_id: data.outing_id,
              recipient_id,
            })),
            skipDuplicates: true,
          });
        }
        const message: ChatMessage = {
          ...created,
          delivery_status: "sent",
          total_recipients: recipients.length,
          delivered_count: 0,
          read_count: 0,
        };
        const mentions = new Set(mentionedUserIds(message.text));
        const notificationBody = isVoice && !message.text
          ? "Voice message"
          : message.text.replace(
              /<@[^|<>]+\|([^<>]*)>/g,
              (_, name: string) => `@${decodeURIComponent(name)}`,
            );
        for (const mentioned of [false, true]) {
          await persistNotifications(tx, {
            recipients: recipients.filter(
              (id) => mentions.has(id) === mentioned,
            ),
            eventKey: `chat_message:${message.id}`,
            eventType: "chat_message",
            type: "chat",
            title: `${message.sender} — ${outing.title}`,
            body: notificationBody,
            outingId: outing.id,
            groupId: outing.group_id,
            messageId: message.id,
            data: {
              senderName: message.sender ?? "",
              senderId: message.sender_id,
              conversationTitle: outing.title,
              messageType: message.message_type,
              mention: String(mentioned),
              messageSentAt: message.sent_at.toISOString(),
              ...(message.reply_to_message_id
                ? { replyToMessageId: message.reply_to_message_id }
                : {}),
            },
          });
        }
        return message;
      });
    } catch (error) {
      if (!isUniqueViolation(error) || !data.client_message_id) throw error;

      const existing = await this.findMessageByClientId(
        data.outing_id, data.sender_id, data.client_message_id,
      );
      if (!existing) throw error;
      return existing;
    }
  }

  async markMessagesDelivered(
    outingId: string,
    recipientId: string,
    messageIds: string[],
  ): Promise<ChatMessageStatusUpdate[]> {
    const uniqueIds = [...new Set(messageIds)];
    if (uniqueIds.length === 0) return [];
    return prisma.$transaction(async (tx) => {
      await assertChatParticipant(outingId, recipientId, tx);
      const updated = await tx.$queryRaw<{ message_id: string }[]>`
        UPDATE chat_message_receipts
        SET delivered_at = COALESCE(delivered_at, statement_timestamp()),
            updated_at = statement_timestamp()
        WHERE outing_id = ${outingId}::uuid
          AND recipient_id = ${recipientId}
          AND message_id = ANY(${uniqueIds}::uuid[])
          AND delivered_at IS NULL
        RETURNING message_id
      `;
      if (updated.length === 0) return [];
      const stats = await queryReceiptStats(
        tx,
        outingId,
        updated.map((r) => r.message_id),
      );
      return [...stats.values()];
    });
  }

  async markMessagesRead(
    outingId: string,
    recipientId: string,
    messageIds: string[],
  ): Promise<{ updates: ChatMessageStatusUpdate[]; newestMessageId: string | null }> {
    const uniqueIds = [...new Set(messageIds)];
    if (uniqueIds.length === 0) return { updates: [], newestMessageId: null };
    return prisma.$transaction(async (tx) => {
      await assertChatParticipant(outingId, recipientId, tx);
      const updated = await tx.$queryRaw<{ message_id: string }[]>`
        UPDATE chat_message_receipts
        SET delivered_at = COALESCE(delivered_at, statement_timestamp()),
            read_at = COALESCE(read_at, statement_timestamp()),
            updated_at = statement_timestamp()
        WHERE outing_id = ${outingId}::uuid
          AND recipient_id = ${recipientId}
          AND message_id = ANY(${uniqueIds}::uuid[])
          AND read_at IS NULL
        RETURNING message_id
      `;
      if (updated.length === 0) return { updates: [], newestMessageId: null };
      const updatedIds = updated.map((r) => r.message_id);
      const [newest] = await tx.$queryRaw<{ id: string }[]>`
        SELECT id FROM chat_messages
        WHERE outing_id = ${outingId}::uuid
          AND id = ANY(${updatedIds}::uuid[])
        ORDER BY sent_at DESC, id DESC
        LIMIT 1
      `;
      const stats = await queryReceiptStats(tx, outingId, updatedIds);
      return {
        updates: [...stats.values()],
        newestMessageId: newest?.id ?? null,
      };
    });
  }

  async markReceiptsReadThrough(
    outingId: string,
    recipientId: string,
    throughMessageId?: string,
  ): Promise<ChatMessageStatusUpdate[]> {
    return prisma.$transaction(async (tx) => {
      await assertChatParticipant(outingId, recipientId, tx);
      let updated: { message_id: string }[];
      if (throughMessageId) {
        updated = await tx.$queryRaw<{ message_id: string }[]>`
          UPDATE chat_message_receipts r
          SET delivered_at = COALESCE(r.delivered_at, statement_timestamp()),
              read_at = COALESCE(r.read_at, statement_timestamp()),
              updated_at = statement_timestamp()
          FROM chat_messages m, chat_messages boundary
          WHERE boundary.outing_id = ${outingId}::uuid
            AND boundary.id = ${throughMessageId}::uuid
            AND m.outing_id = ${outingId}::uuid
            AND m.id = r.message_id
            AND r.outing_id = ${outingId}::uuid
            AND r.recipient_id = ${recipientId}
            AND r.read_at IS NULL
            AND (m.sent_at, m.id) <= (boundary.sent_at, boundary.id)
          RETURNING r.message_id
        `;
      } else {
        updated = await tx.$queryRaw<{ message_id: string }[]>`
          UPDATE chat_message_receipts
          SET delivered_at = COALESCE(delivered_at, statement_timestamp()),
              read_at = COALESCE(read_at, statement_timestamp()),
              updated_at = statement_timestamp()
          WHERE outing_id = ${outingId}::uuid
            AND recipient_id = ${recipientId}
            AND read_at IS NULL
          RETURNING message_id
        `;
      }
      if (updated.length === 0) return [];
      const stats = await queryReceiptStats(
        tx,
        outingId,
        updated.map((r) => r.message_id),
      );
      return [...stats.values()];
    });
  }

  async getMessageReceipts(
    outingId: string,
    messageId: string,
  ): Promise<ChatMessageReceiptDetail[]> {
    const rows = await prisma.$queryRaw<
      Array<{
        recipient_id: string;
        name: string;
        avatar_bucket: string | null;
        avatar_key: string | null;
        avatar_id: string | null;
        delivered_at: Date | null;
        read_at: Date | null;
      }>
    >`
      SELECT r.recipient_id,
             u.name,
             ma.id AS avatar_id,
             ma.bucket AS avatar_bucket,
             ma.object_key AS avatar_key,
             r.delivered_at,
             r.read_at
      FROM chat_message_receipts r
      JOIN users u ON u.id = r.recipient_id AND u.status = 'active'
      LEFT JOIN media_assets ma ON ma.id = u.profile_media_id AND ma.status = 'ready'
      WHERE r.outing_id = ${outingId}::uuid
        AND r.message_id = ${messageId}::uuid
        AND v2_can_participate(r.outing_id, r.recipient_id)
      ORDER BY r.read_at DESC NULLS LAST,
               r.delivered_at DESC NULLS LAST,
               u.name ASC
    `;
    return rows.map((row) => ({
      recipient_id: row.recipient_id,
      name: row.name,
      avatar: row.avatar_id ? buildMediaReference(row.avatar_id) : null,
      delivered_at: row.delivered_at,
      read_at: row.read_at,
    }));
  }

  async upsertRead(data: UpsertChatReadInput): Promise<StoredChatRead> {
    return prisma.$transaction(async (tx) => {
      await tx.$queryRaw`
        SELECT user_id FROM outing_participants
        WHERE outing_id=${data.outing_id}::uuid AND user_id=${data.user_id} FOR SHARE
      `;
      await assertChatParticipant(data.outing_id, data.user_id, tx);
      const readAt = data.last_read_at ?? new Date();
      const [read] = await tx.$queryRaw<ChatRead[]>`
        INSERT INTO chat_reads (outing_id, user_id, last_read_at, last_read_message_id)
        SELECT ${data.outing_id}::uuid, ${data.user_id},
               CASE WHEN ${!data.through_message_id} THEN ${readAt}::timestamptz ELSE m.sent_at END, m.id
        FROM (SELECT 1) singleton
        LEFT JOIN LATERAL (
          SELECT id, sent_at FROM chat_messages
          WHERE outing_id=${data.outing_id}::uuid AND (
            id=${data.through_message_id ?? null}::uuid OR
            (${!data.through_message_id} AND sent_at<=${readAt})
          )
          ORDER BY sent_at DESC,id DESC LIMIT 1
        ) m ON TRUE
        WHERE ${!data.through_message_id} OR m.id IS NOT NULL
        ON CONFLICT (outing_id,user_id) DO UPDATE SET
          last_read_at=EXCLUDED.last_read_at,
          last_read_message_id=EXCLUDED.last_read_message_id
        WHERE (EXCLUDED.last_read_at, COALESCE(EXCLUDED.last_read_message_id, 'ffffffff-ffff-ffff-ffff-ffffffffffff'::uuid))
            > (chat_reads.last_read_at, COALESCE(chat_reads.last_read_message_id, 'ffffffff-ffff-ffff-ffff-ffffffffffff'::uuid))
        RETURNING outing_id,user_id,last_read_at
      `;
      if (!read) {
        if (data.through_message_id && !await tx.chat_messages.findUnique({
          where: { outing_id_id: { outing_id: data.outing_id, id: data.through_message_id } },
          select: { id: true },
        })) throw new NotFoundError("Message");
        const current = await tx.chat_reads.findUniqueOrThrow({
          where: { outing_id_user_id: { outing_id: data.outing_id, user_id: data.user_id } },
          select: { outing_id: true, user_id: true, last_read_at: true },
        });
        return { ...current, unchanged: true as const };
      }
      await tx.notifications.updateMany({
        where: {
          user_id: data.user_id,
          outing_id: data.outing_id,
          type: "chat",
          read_at: null,
          created_at: { lte: read!.last_read_at },
        },
        data: { read_at: read!.last_read_at },
      });
      await persistNotificationControl(tx, {
        recipients: [data.user_id],
        type: "conversation_read",
        outingId: data.outing_id,
        eventKey: `conversation_read:${data.outing_id}:${read!.last_read_at.toISOString()}`,
        data: { readAt: read!.last_read_at.toISOString() },
      });
      return read!;
    });
  }

  deleteMessage(id: string): Promise<ChatMessage> {
    return this.updateMessage(id, "");
  }

  async updateMessage(id: string, text: string): Promise<ChatMessage> {
    return prisma.$transaction(async (tx) => {
      const current = await tx.chat_messages.findUnique({ where: { id } });
      if (!current) throw new NotFoundError("Message");
      await tx.$queryRaw`SELECT id FROM outings WHERE id=${current.outing_id}::uuid FOR SHARE`;
      await assertCanChat(current.outing_id, current.sender_id, tx);
      if (text && current.message_type === "voice") {
        throw new ConflictError("VOICE_MESSAGE_NOT_EDITABLE");
      }
      const changed = await tx.chat_messages.updateMany({
        where: { id, deleted_at: null, ...(text && { sent_at: { gt: new Date(Date.now() - 60_000) } }) },
        data: text
          ? { text }
          : {
              text: null,
              audio_media_id: null,
              audio_duration_ms: null,
              audio_waveform: Prisma.DbNull,
              deleted_at: new Date(),
            },
      });
      const savedRow = await tx.chat_messages.findUniqueOrThrow({
        where: { id },
        include: senderProfile,
      });
      const stats = await queryReceiptStats(tx, current.outing_id, [id]);
      const base = withSender(savedRow);
      const s = stats.get(id);
      const saved: ChatMessage = s
        ? {
            ...base,
            delivery_status: s.delivery_status,
            total_recipients: s.total_recipients,
            delivered_count: s.delivered_count,
            read_count: s.read_count,
          }
        : base;
      if (!changed.count) {
        if (!text && !saved.text && !saved.audio_url) return saved;
        throw new ConflictError(saved.text || saved.audio_url ? "MESSAGE_EDIT_WINDOW_EXPIRED" : "MESSAGE_DELETED");
      }
      if (!text && current.audio_media_id) {
        const remaining = await tx.chat_messages.count({
          where: { audio_media_id: current.audio_media_id },
        });
        if (remaining === 0) {
          await tx.media_assets.updateMany({
            where: { id: current.audio_media_id, status: "ready" },
            data: { status: "archived" },
          });
        }
      }
      const inbox = await tx.notifications.findMany({
        where: { event_key: { startsWith: `chat_message:${id}:` } },
      });
      const preview = text
        .replace(
          /<@[^|<>]+\|([^<>]*)>/g,
          (_, name: string) => `@${decodeURIComponent(name)}`,
        )
        .slice(0, 500);
      for (const row of inbox) {
        const metadata = row.data && typeof row.data === "object" && !Array.isArray(row.data) ? row.data : {};
        await tx.notifications.update({
          where: { id: row.id },
          data: {
            body: text ? preview : "Message deleted",
            read_at: text ? row.read_at : row.read_at ?? new Date(),
            data: {
              ...metadata,
              body: text ? preview : "Message deleted",
              deleted: String(!text),
            },
          },
        });
      }
      await persistNotificationControl(tx, {
        recipients: inbox.map((row) => row.user_id),
        type: text ? "chat_updated" : "chat_deleted",
        outingId: saved.outing_id,
        messageId: id,
        eventKey: `chat_mutation:${id}:${text ? new Date().toISOString() : "deleted"}`,
      });
      return saved;
    });
  }
}
