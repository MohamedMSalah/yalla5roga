import { NotificationDatasource } from "../../datasources/notifications/notification.datasource.js";
import { NotificationSyncDatasource } from "../../datasources/notifications/notification-sync.datasource.js";
import type { NotificationPreferences } from "../../services/notifications/notification-preferences.js";
import type {
  CreateNotificationInput,
  Notification,
  UpdateNotificationInput,
} from "../../types/notifications/notification.types.js";
import type {
  INotificationRepository,
  NotificationPage,
  NotificationPageResult,
} from "./i-notification.repository.js";

export class NotificationRepository implements INotificationRepository {
  constructor(
    private readonly datasource = new NotificationDatasource(),
    private readonly sync = new NotificationSyncDatasource(),
  ) {}
  changes(uid: string, cursor: bigint, limit: number) {
    return this.sync.changes(uid, cursor, limit);
  }

  summary(uid: string) {
    return this.datasource.summary(uid);
  }
  updatePreferences(uid: string, patch: Partial<NotificationPreferences>) {
    return this.datasource.updatePreferences(uid, patch);
  }

  findById(id: string): Promise<Notification | null> {
    return this.datasource.findById(id);
  }

  findByUserId(userId: string): Promise<Notification[]> {
    return this.datasource.findByUserId(userId);
  }

  findPageByUserId(
    userId: string,
    page: NotificationPage,
  ): Promise<NotificationPageResult> {
    return this.datasource.findPageByUserId(userId, page);
  }

  create(data: CreateNotificationInput): Promise<Notification> {
    return this.datasource.create(data);
  }

  update(id: string, data: UpdateNotificationInput): Promise<Notification> {
    return this.datasource.update(id, data);
  }

  markAllRead(userId: string, throughCursor?: bigint): Promise<{ count: number }> {
    return this.datasource.markAllRead(userId, throughCursor);
  }

  delete(id: string): Promise<Notification> {
    return this.datasource.delete(id);
  }
}
