import type { chat_messages, chat_reads } from "@prisma/client";

export type ChatMessage = Omit<chat_messages, "text" | "edited_at" | "deleted_at" | "updated_at"> & {
  text: string;
  sender?: string;
  avatar?: string | null;
};
export type ChatHistoryPage = { limit: number; before?: string };
export type ChatRead = Pick<chat_reads, "outing_id" | "user_id" | "last_read_at">;
export type StoredChatRead = ChatRead & { unchanged?: true };

export type CreateChatMessageInput = {
  outing_id: string;
  sender_id: string;
  text: string;
  /** Client-generated UUID that makes a retried send idempotent. */
  client_message_id?: string | null;
};

export type UpsertChatReadInput = {
  outing_id: string;
  user_id: string;
  last_read_at?: Date;
  through_message_id?: string;
};
