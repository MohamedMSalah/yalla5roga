import { NotificationEventDatasource } from "../../datasources/notifications/notification-event.datasource.js";
import type { NotificationEvent } from "../../types/notifications/notification-event.types.js";
import type { INotificationEventRepository } from "./i-notification-event.repository.js";

export class NotificationEventRepository implements INotificationEventRepository {
  constructor(
    private readonly datasource = new NotificationEventDatasource(),
  ) {}

  claimDue(batchSize: number, now?: Date): Promise<NotificationEvent[]> {
    return this.datasource.claimDue(batchSize, now);
  }

  markSent(eventId: string, sentAt: Date, leaseToken: string): Promise<void> {
    return this.datasource.markSent(eventId, sentAt, leaseToken);
  }

  markAttemptFailed(
    eventId: string,
    error: string,
    nextAttemptAt: Date,
    dead: boolean,
    leaseToken: string,
  ): Promise<void> {
    return this.datasource.markAttemptFailed(
      eventId,
      error,
      nextAttemptAt,
      dead,
      leaseToken,
    );
  }

  addDeliveryLog(input: Parameters<INotificationEventRepository["addDeliveryLog"]>[0]): Promise<void> {
    return this.datasource.addDeliveryLog(input);
  }
}
