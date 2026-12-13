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
import { ConflictError, NotFoundError } from "../../utils/errors.js";
import { entityImageSelect, entityImageUrl } from "../../services/media/entity-image.js";
import { assertCanChat, assertChatParticipant } from "../../services/chat/chat-access.js";
import { deletedAccountPlaceholder } from "../../services/users/account-deletion-access.js";
import type {
  ChatMessage,
  ChatHistoryPage,
  ChatRead,
  StoredChatRead,
  CreateChatMessageInput,
  UpsertChatReadInput,
} from "../../types/chat/chat.types.js";

const senderProfile = {
  outing_participants_ref: { select: { users_via_user_id: { select: {
    name: true, status: true, media_assets_ref: { select: entityImageSelect },
  } } } },
} satisfies Prisma.chat_messagesInclude;

function withSender(row: Prisma.chat_messagesGetPayload<{ include: typeof senderProfile }>): ChatMessage {
  const { outing_participants_ref, text, edited_at, deleted_at, updated_at, ...message } = row;
  const user = outing_participants_ref.users_via_user_id;
  if (user.status === "deletion_pending" || user.status === "deleted") {
    return { ...message, sender_id: deletedAccountPlaceholder, text: "", sender: "Deleted account", avatar: null };
  }
  return { ...message, text: text ?? "", sender: user.name, avatar: entityImageUrl(user.media_assets_ref) };
}

function isUniqueViolation(error: unknown): boolean {
  return (
    error instanceof Prisma.PrismaClientKnownRequestError &&
    error.code === "P2002"
  );
}

export class ChatDatasource {
  async findMessageById(id: string): Promise<ChatMessage | null> {
    const message = await prisma.chat_messages.findUnique({
      where: { id },
      include: senderProfile,
    });
    return message ? withSender(message) : null;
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
    return message ? withSender(message) : null;
  }

  findMessagesByOutingId(outingId: string, page?: ChatHistoryPage,
  ): Promise<ChatMessage[]> {
    return prisma.chat_messages.findMany({
      where: { outing_id: outingId },
      include: senderProfile,
      orderBy: [{ sent_at: page ? "desc" : "asc" }, { id: page ? "desc" : "asc" },
        ],
      ...(page && { take: page.limit }),
      ...(page?.before && { cursor: { outing_id_id: { id: page.before, outing_id: outingId } }, skip: 1,
        }),
    }).then((rows) => (page ? rows.reverse() : rows).map(withSender));
  }

  /**
   * Inserts the message. When the client sent a client_message_id and the
   * same (outing, sender, client_message_id) already exists, the retry hits
   * uq_chat_messages_client_msg and the stored row is returned instead.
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
        const message = withSender(await tx.chat_messages.create({
          data: { ...data, client_message_id: data.client_message_id ?? randomUUID() }, include: senderProfile,
        }),
        );
        const recipients = audience.filter((id) => id !== data.sender_id);
        const mentions = new Set(mentionedUserIds(message.text));
        for (const mentioned of [false, true]) {
          await persistNotifications(tx, {
            recipients: recipients.filter(
              (id) => mentions.has(id) === mentioned,
            ),
            eventKey: `chat_message:${message.id}`,
            eventType: "chat_message",
            type: "chat",
            title: `${message.sender} — ${outing.title}`,
            body: message.text.replace(
              /<@[^|<>]+\|([^<>]*)>/g,
              (_, name: string) => `@${decodeURIComponent(name)}`,
            ),
            outingId: outing.id,
            groupId: outing.group_id,
            messageId: message.id,
            data: {
              senderName: message.sender ?? "",
              senderId: message.sender_id,
              conversationTitle: outing.title,
              mention: String(mentioned),
              messageSentAt: message.sent_at.toISOString(),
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
      const changed = await tx.chat_messages.updateMany({
        where: { id, deleted_at: null, ...(text && { sent_at: { gt: new Date(Date.now() - 60_000) } }) },
        data: text ? { text } : { text: null, deleted_at: new Date() },
      });
      const saved = withSender(await tx.chat_messages.findUniqueOrThrow({
          where: { id },
          include: senderProfile,
        }),
      );
      if (!changed.count) {
        if (!text && !saved.text) return saved;
        throw new ConflictError(saved.text ? "MESSAGE_EDIT_WINDOW_EXPIRED" : "MESSAGE_DELETED");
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
