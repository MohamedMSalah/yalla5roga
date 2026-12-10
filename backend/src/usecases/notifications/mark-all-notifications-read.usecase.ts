import type { INotificationRepository } from "../../repositories/notifications/i-notification.repository.js";
import { NotificationRepository } from "../../repositories/notifications/notification.repository.js";

export type MarkAllNotificationsReadResult = {
  count: number;
};

export class MarkAllNotificationsReadUseCase {
  constructor(
    private readonly notifications: INotificationRepository = new NotificationRepository(),
  ) {}

  /** Offline requests can restrict the update to notifications already seen. */
  async execute(callerUid: string, throughCursor?: bigint): Promise<MarkAllNotificationsReadResult> {
    return this.notifications.markAllRead(callerUid, throughCursor);
  }
}
