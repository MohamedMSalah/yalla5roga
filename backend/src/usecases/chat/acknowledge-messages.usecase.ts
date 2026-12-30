import type { IChatRepository } from "../../repositories/chat/i-chat.repository.js";
import { ChatRepository } from "../../repositories/chat/chat.repository.js";
import { assertChatParticipant } from "../../services/chat/chat-access.js";
import { emitOutingMessageStatus, emitOutingRead } from "../../realtime/chat-emitter.js";
import { emitDataChange, emitGroupActivity } from "../../realtime/data-changes.js";
import type {
  ChatMessageReceiptDetail,
  ChatMessageStatusUpdate,
} from "../../types/chat/chat.types.js";
import { NotFoundError } from "../../utils/errors.js";

export class AcknowledgeMessagesUseCase {
  constructor(
    private readonly chat: IChatRepository = new ChatRepository(),
    private readonly guard: typeof assertChatParticipant = assertChatParticipant,
  ) {}

  async markDelivered(
    outingId: string,
    userId: string,
    messageIds: string[],
  ): Promise<ChatMessageStatusUpdate[]> {
    await this.guard(outingId, userId);
    const updates = await this.chat.markMessagesDelivered(outingId, userId, messageIds);
    if (updates.length > 0) {
      await emitOutingMessageStatus(outingId, updates);
    }
    return updates;
  }

  async markRead(
    outingId: string,
    userId: string,
    messageIds: string[],
  ): Promise<ChatMessageStatusUpdate[]> {
    const outing = await this.guard(outingId, userId);
    const { updates, newestMessageId } = await this.chat.markMessagesRead(
      outingId,
      userId,
      messageIds,
    );
    if (newestMessageId) {
      const read = await this.chat.upsertRead({
        outing_id: outingId,
        user_id: userId,
        through_message_id: newestMessageId,
      });
      const { unchanged, ...cursor } = read;
      if (!unchanged) {
        await emitOutingRead(outingId, cursor);
        emitDataChange({ kind: "inbox" }, [userId]);
        emitGroupActivity(outing?.group_id, [userId]);
      }
    }
    if (updates.length > 0) {
      await emitOutingMessageStatus(outingId, updates);
    }
    return updates;
  }

  async getReceipts(
    outingId: string,
    messageId: string,
    userId: string,
  ): Promise<ChatMessageReceiptDetail[]> {
    await this.guard(outingId, userId);
    const message = await this.chat.findMessageById(messageId);
    if (!message || message.outing_id !== outingId) {
      throw new NotFoundError("Message");
    }
    return this.chat.getMessageReceipts(outingId, messageId);
  }
}
