import type { notification_delivery_logs_status, Prisma } from "@prisma/client";
import type { NotificationEvent } from "../../types/notifications/notification-event.types.js";

export interface INotificationEventRepository {
  claimDue(batchSize: number, now?: Date): Promise<NotificationEvent[]>;
  markSent(eventId: string, sentAt: Date, leaseToken: string): Promise<void>;
  markAttemptFailed(
    eventId: string,
    error: string,
    nextAttemptAt: Date,
    dead: boolean,
    leaseToken: string,
  ): Promise<void>;
  addDeliveryLog(input: {
    eventId: string;
    provider: string;
    providerMessageId?: string;
    status: notification_delivery_logs_status;
    response?: Prisma.InputJsonValue;
  }): Promise<void>;
}
