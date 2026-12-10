import { Prisma, type notifications } from "@prisma/client";
import { prisma } from "../../config/database.js";
import { notificationResponse } from "../../services/notifications/notification-response.js";
import { notificationView } from "../../types/notifications/notification.types.js";

type Kind = "new" | "updated" | "deleted";
type SyncRow = notifications & {
  cursor: string;
  kind: Kind;
  notification_id: string;
  preferred_language: string;
  revision: string | null;
  created_cursor: string | null;
};

export class NotificationSyncDatasource {
  async changes(userId: string, cursor: bigint, limit: number, transactionId?: bigint) {
    const transaction = transactionId === undefined
      ? Prisma.empty
      : Prisma.sql`AND transaction_id = ${transactionId}`;
    // Project the current authoritative row. Tracking only identity and kind
    // means stale or deleted message content never survives in the journal.
    const rows = await prisma.$queryRaw<SyncRow[]>`
      WITH batch AS (
        SELECT cursor, kind, notification_id
        FROM notification_sync_changes
        WHERE user_id = ${userId} AND cursor > ${cursor} ${transaction}
        ORDER BY cursor
        LIMIT ${limit + 1}
      )
      SELECT n.*, b.cursor::text, b.kind, b.notification_id, u.preferred_language,
        version.revision::text, version.created_cursor::text
      FROM batch b
      JOIN users u ON u.id = ${userId} AND u.status = 'active'
      LEFT JOIN notifications n ON n.id = b.notification_id AND n.user_id = u.id
        AND b.kind <> 'deleted'
      LEFT JOIN LATERAL (
        SELECT max(cursor) AS revision, max(cursor) FILTER (WHERE kind = 'new') AS created_cursor
        FROM notification_sync_changes
        WHERE user_id = u.id AND notification_id = n.id
      ) version ON n.id IS NOT NULL
      ORDER BY b.cursor
    `;
    const events = rows.slice(0, limit).map(row => {
      const { cursor, kind, notification_id, preferred_language, revision, created_cursor, ...item } = row;
      return {
        cursor,
        kind: item.id === null ? "deleted" as const : kind,
        user_id: userId,
        notification_id,
        notification: item.id === null ? null : {
          ...notificationResponse(notificationView(item), preferred_language),
          revision,
          created_cursor,
        },
      };
    });
    return {
      events,
      cursor: events.at(-1)?.cursor ?? cursor.toString(),
      has_more: rows.length > limit,
    };
  }

  async findForPush(userId: string, key: string) {
    const [row] = await prisma.$queryRaw<Array<notifications & { revision: string; createdCursor: string }>>`
      SELECT n.*, version.revision::text, version.created_cursor::text AS "createdCursor"
      FROM notifications n
      CROSS JOIN LATERAL (
        SELECT max(cursor) AS revision, max(cursor) FILTER (WHERE kind = 'new') AS created_cursor
        FROM notification_sync_changes WHERE user_id = n.user_id AND notification_id = n.id
      ) version
      WHERE n.user_id = ${userId} AND n.event_key = ${key}
    `;
    return row;
  }
}
