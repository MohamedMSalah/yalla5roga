import type {
  ChatMessage,
  ChatMessageReceiptDetail,
  ChatMessageStatusUpdate,
  ChatHistoryPage,
  StoredChatRead,
  CreateChatMessageInput,
  UpsertChatReadInput,
} from "../../types/chat/chat.types.js";

export interface IChatRepository {
  findMessageByClientId(outingId: string, senderId: string, clientMessageId: string): Promise<ChatMessage | null>;
  findMessageById(id: string): Promise<ChatMessage | null>;
  findMessagesByOutingId(outingId: string, page?: ChatHistoryPage): Promise<ChatMessage[]>;
  createMessage(data: CreateChatMessageInput): Promise<ChatMessage>;
  upsertRead(data: UpsertChatReadInput): Promise<StoredChatRead>;
  deleteMessage(id: string): Promise<ChatMessage>;
  markMessagesDelivered(outingId: string, recipientId: string, messageIds: string[]): Promise<ChatMessageStatusUpdate[]>;
  markMessagesRead(outingId: string, recipientId: string, messageIds: string[]): Promise<{ updates: ChatMessageStatusUpdate[]; newestMessageId: string | null }>;
  markReceiptsReadThrough(outingId: string, recipientId: string, throughMessageId?: string): Promise<ChatMessageStatusUpdate[]>;
  getMessageReceipts(outingId: string, messageId: string): Promise<ChatMessageReceiptDetail[]>;
}
