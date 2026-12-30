import type { IChatRepository } from "../../repositories/chat/i-chat.repository.js";
import { ChatRepository } from "../../repositories/chat/chat.repository.js";
import { assertChatParticipant } from "../../services/chat/chat-access.js";
import { emitOutingMessageStatus, emitOutingRead } from "../../realtime/chat-emitter.js";
import type { ChatRead } from "../../types/chat/chat.types.js";
import { emitDataChange, emitGroupActivity } from "../../realtime/data-changes.js";

export class MarkChatReadUseCase {
  constructor(
    private readonly chat: IChatRepository = new ChatRepository(),
    private readonly guard: typeof assertChatParticipant = assertChatParticipant,
  ) {}

  /**
   * Advances the caller's outing cursor through the displayed message and
   * updates per-recipient message receipts through the same boundary.
   */
  async execute(outingId: string, userId: string, throughMessageId?: string): Promise<ChatRead> {
    const outing = await this.guard(outingId, userId);
    const read = await this.chat.upsertRead({
      outing_id: outingId,
      user_id: userId,
      through_message_id: throughMessageId,
    });
    const receiptUpdates = await this.chat.markReceiptsReadThrough(
      outingId,
      userId,
      throughMessageId,
    );
    const { unchanged, ...cursor } = read;
    if (!unchanged) {
      await emitOutingRead(outingId, cursor);
      emitDataChange({ kind: "inbox" }, [userId]);
      emitGroupActivity(outing?.group_id, [userId]);
    }
    if (receiptUpdates.length > 0) {
      await emitOutingMessageStatus(outingId, receiptUpdates);
    }
    return cursor;
  }
}
