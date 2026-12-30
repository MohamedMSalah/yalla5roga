import { ChatDatasource } from "../../datasources/chat/chat.datasource.js";
import type {
  ChatMessage,
  ChatMessageReceiptDetail,
  ChatMessageStatusUpdate,
  ChatHistoryPage,
  StoredChatRead,
  CreateChatMessageInput,
  UpsertChatReadInput,
} from "../../types/chat/chat.types.js";
import type { IChatRepository } from "./i-chat.repository.js";

export class ChatRepository implements IChatRepository {
  constructor(private readonly datasource = new ChatDatasource()) {}

  findMessageByClientId(outingId: string, senderId: string, clientMessageId: string): Promise<ChatMessage | null> {
    return this.datasource.findMessageByClientId(outingId, senderId, clientMessageId);
  }

  findMessageById(id: string): Promise<ChatMessage | null> {
    return this.datasource.findMessageById(id);
  }

  findMessagesByOutingId(outingId: string, page?: ChatHistoryPage): Promise<ChatMessage[]> {
    return this.datasource.findMessagesByOutingId(outingId, page);
  }

  createMessage(data: CreateChatMessageInput): Promise<ChatMessage> {
    return this.datasource.createMessage(data);
  }

  upsertRead(data: UpsertChatReadInput): Promise<StoredChatRead> {
    return this.datasource.upsertRead(data);
  }

  deleteMessage(id: string): Promise<ChatMessage> {
    return this.datasource.deleteMessage(id);
  }

  updateMessage(id: string, text: string): Promise<ChatMessage> {
    return this.datasource.updateMessage(id, text);
  }

  markMessagesDelivered(
    outingId: string,
    recipientId: string,
    messageIds: string[],
  ): Promise<ChatMessageStatusUpdate[]> {
    return this.datasource.markMessagesDelivered(outingId, recipientId, messageIds);
  }

  markMessagesRead(
    outingId: string,
    recipientId: string,
    messageIds: string[],
  ): Promise<{ updates: ChatMessageStatusUpdate[]; newestMessageId: string | null }> {
    return this.datasource.markMessagesRead(outingId, recipientId, messageIds);
  }

  markReceiptsReadThrough(
    outingId: string,
    recipientId: string,
    throughMessageId?: string,
  ): Promise<ChatMessageStatusUpdate[]> {
    return this.datasource.markReceiptsReadThrough(outingId, recipientId, throughMessageId);
  }

  getMessageReceipts(outingId: string, messageId: string): Promise<ChatMessageReceiptDetail[]> {
    return this.datasource.getMessageReceipts(outingId, messageId);
  }
}
