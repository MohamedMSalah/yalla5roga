import { randomUUID } from "node:crypto";
import { prisma } from "../../config/database.js";
import {
  notificationView,
  type CreateNotificationInput,
  type Notification,
  type UpdateNotificationInput,
} from "../../types/notifications/notification.types.js";
import type {
  NotificationPage,
  NotificationPageResult,
} from "../../repositories/notifications/i-notification.repository.js";
import { ValidationError } from "../../utils/errors.js";
import { notificationPreferences, notificationPreferenceUpdate, type NotificationPreferences } from "../../services/notifications/notification-preferences.js";
import { persistNotificationControl } from "../../services/notifications/persist-notification.js";

export class NotificationDatasource {
  async summary(uid: string) {
    const user = await prisma.users.findUniqueOrThrow({
      where: { id: uid },
      select: {
        user_notification_preferences_via_user_id: true,
        _count: { select: { notifications_via_user_id: { where: { read_at: null } } } },
      },
    });
    return {
      unreadCount: user._count.notifications_via_user_id,
      preferences: notificationPreferences(user.user_notification_preferences_via_user_id),
    };
  }

  async updatePreferences(uid: string, patch: Partial<NotificationPreferences>) {
    const updated = await prisma.user_notification_preferences.update({
      where: { user_id: uid }, data: notificationPreferenceUpdate(patch),
    });
    return notificationPreferences(updated);
  }
  async findById(id: string): Promise<Notification | null> {
    const row = await prisma.notifications.findUnique({ where: { id } });
    return row && notificationView(row);
  }

  async findByUserId(userId: string): Promise<Notification[]> {
    return (await prisma.notifications.findMany({
      where: { user_id: userId },
      orderBy: { created_at: "desc" },
    })).map(notificationView);
  }

  /**
   * Keyset pagination on `(created_at desc, id desc)` so rows inserted while
   * the client pages do not shift the window. The cursor is the id of the last
   * row the caller received and must belong to the same user.
   */
  async findPageByUserId(
    userId: string,
    page: NotificationPage,
  ): Promise<NotificationPageResult> {
    let cursorId: string | undefined;
    if (page.cursor) {
      try {
        cursorId = Buffer.from(page.cursor, "base64url").toString("utf8");
        if (!/^[0-9a-f-]{36}$/i.test(cursorId) || Buffer.from(cursorId).toString("base64url") !== page.cursor) throw new Error();
      } catch { throw new ValidationError("Invalid notification cursor"); }
    }
    const anchor = cursorId
      ? await prisma.notifications.findFirst({
          where: { id: cursorId, user_id: userId },
          select: { id: true, created_at: true },
        })
      : null;
    if (page.cursor && !anchor) {
      throw new ValidationError("Invalid notification cursor");
    }

    const rows = await prisma.notifications.findMany({
      where: {
        user_id: userId,
      },
      ...(anchor ? { cursor: { id: anchor.id }, skip: 1 } : {}),
      orderBy: [{ created_at: "desc" }, { id: "desc" }],
      take: page.limit + 1,
    });

    const hasMore = rows.length > page.limit;
    const items = hasMore ? rows.slice(0, page.limit) : rows;
    return {
      items: items.map(notificationView),
      nextCursor: hasMore && items.length ? Buffer.from(items[items.length - 1]!.id).toString("base64url") : null,
    };
  }

  async create({ image_url, event_key, type = "system", ...input }: CreateNotificationInput): Promise<Notification> {
    return notificationView(await prisma.notifications.create({
      data: { ...input, type, event_key: event_key ?? `inbox:${randomUUID()}`, data: image_url ? { image_url } : undefined },
    }));
  }

  update(id: string, data: UpdateNotificationInput): Promise<Notification> {
    return prisma.$transaction(async (tx) => {
      const { is_read, ...patch } = data;
      const [prior] = await tx.$queryRaw<Array<{ read_at: Date | null }>>`
        SELECT read_at FROM notifications WHERE id = ${id}::uuid FOR UPDATE
      `;
      const row = await tx.notifications.update({
        where: { id },
        data: { ...patch, read_at: is_read === undefined ? undefined : is_read ? prior?.read_at ?? new Date() : null },
      });
      if (is_read && !prior?.read_at)
        await persistNotificationControl(tx, {
          recipients: [row.user_id],
          type: "conversation_read",
          eventKey: `notification_read:${id}`,
          data: { notificationId: id },
        });
      return notificationView(row);
    });
  }

  markAllRead(userId: string, throughCursor?: bigint): Promise<{ count: number }> {
    return prisma.$transaction(async (tx) => {
      const now = new Date();
      const result = throughCursor === undefined
        ? await tx.notifications.updateMany({
            where: { user_id: userId, read_at: null, created_at: { lte: now } },
            data: { read_at: now },
          })
        : { count: await tx.$executeRaw`
            UPDATE notifications n SET read_at = ${now}
            WHERE n.user_id = ${userId} AND n.read_at IS NULL AND (
              SELECT max(cursor) FROM notification_sync_changes
              WHERE user_id = n.user_id AND notification_id = n.id AND kind = 'new'
            ) <= ${throughCursor}
          ` };
      if (result.count)
        await persistNotificationControl(tx, {
          recipients: [userId],
          type: "conversation_read",
          eventKey: `notifications_read:${userId}:${now.toISOString()}`,
          data: throughCursor === undefined
            ? { readAll: "true", createdAt: now.toISOString() }
            : { readAll: "true", readThroughCursor: throughCursor.toString() },
        });
      return result;
    });
  }

  async delete(id: string): Promise<Notification> {
    return notificationView(await prisma.notifications.delete({ where: { id } }));
  }
}
