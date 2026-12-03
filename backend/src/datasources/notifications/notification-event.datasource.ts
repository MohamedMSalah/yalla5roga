import { Prisma } from "@prisma/client";
import { prisma } from "../../config/database.js";
import type { INotificationEventRepository } from "../../repositories/notifications/i-notification-event.repository.js";
import type { NotificationEvent } from "../../types/notifications/notification-event.types.js";

export class NotificationEventDatasource implements INotificationEventRepository {
  constructor(private readonly db = prisma) {}

  claimDue(batchSize: number, now = new Date()): Promise<NotificationEvent[]> {
    return this.db.$transaction(async tx => {
      await tx.$queryRaw`SELECT v2_restore_abandoned_leases()`;
      await tx.$executeRaw`
        WITH expired AS (
          SELECT id FROM notification_events WHERE status IN ('pending','failed')
            AND expires_at <= clock_timestamp()
          ORDER BY expires_at LIMIT 500 FOR UPDATE SKIP LOCKED
        )
        UPDATE notification_events SET status='cancelled',last_error='Delivery expired'
        WHERE id IN (SELECT id FROM expired)
      `;
      // Filter before claiming so one revoked invitation or consent cannot block other deliveries.
      return tx.$queryRaw<NotificationEvent[]>`
        WITH eligible AS (
          SELECT e.id FROM notification_events e
          JOIN users u ON u.id=e.recipient_user_id AND u.status='active'
          JOIN user_notification_preferences p ON p.user_id=u.id
          LEFT JOIN group_invitations i ON i.id=e.group_invitation_id
          WHERE e.status IN ('pending','failed') AND e.next_attempt_at <= ${now}
            AND e.attempts < e.max_attempts AND (e.expires_at IS NULL OR e.expires_at > clock_timestamp())
            AND (e.channel <> 'push' OR p.push_enabled)
            AND (e.channel <> 'whatsapp' OR (p.whatsapp_enabled AND p.whatsapp_consent_at <= clock_timestamp() AND e.recipient_phone=u.phone))
            AND CASE
              WHEN e.event_type='group_invite' THEN i.status='pending' AND i.expires_at > clock_timestamp()
                AND i.invited_phone=u.phone AND i.group_id=e.group_id
              WHEN e.group_invitation_id IS NOT NULL OR e.group_id IS NULL OR e.event_type IN ('invitation_resolved','member_left') THEN true
              ELSE EXISTS (SELECT FROM group_members m WHERE m.group_id=e.group_id AND m.user_id=u.id)
            END
            AND (e.outing_id IS NULL OR v2_can_participate(e.outing_id,u.id)
              OR (e.event_type='outing_invite' AND EXISTS (SELECT FROM outing_participants op
                WHERE op.outing_id=e.outing_id AND op.user_id=u.id AND op.participation_source='explicit_invitation'
                  AND op.status='pending' AND op.expires_at > clock_timestamp())))
          ORDER BY e.next_attempt_at,e.id LIMIT ${batchSize} FOR UPDATE OF e SKIP LOCKED
        )
        UPDATE notification_events e SET status='processing',attempts=e.attempts+1,
          lease_token=gen_random_uuid(),lease_expires_at=clock_timestamp()+interval '5 minutes'
        FROM eligible WHERE e.id=eligible.id RETURNING e.*
      `;
    });
  }

  async markSent(eventId: string, sentAt: Date, leaseToken: string): Promise<void> {
    const where = { id: eventId, lease_token: leaseToken, status: "processing" as const };
    const release = { lease_token: null, lease_expires_at: null };
    try {
      await this.db.$transaction(async tx => {
        const result = await tx.notification_events.updateMany({
          where, data: { ...release, status: "sent", sent_at: sentAt, last_error: null },
        });
        if (result.count) {
          await tx.departure_reminders.updateMany({
            where: { notification_event_id: eventId, status: "processing" }, data: { status: "sent", sent_at: sentAt },
          });
        }
      });
    } catch (error) {
      if (!(error instanceof Prisma.PrismaClientKnownRequestError) ||
          (error.code !== "P2004" && !(error.code === "P2010" && error.meta?.code === "23514"))) throw error;
      await this.db.notification_events.updateMany({
        where, data: { ...release, status: "cancelled", last_error: "Delivery authorization changed" },
      });
    }
  }

  async markAttemptFailed(eventId: string, error: string, nextAttemptAt: Date, dead: boolean, leaseToken: string): Promise<void> {
    await this.db.$transaction(async tx => {
      const changed = await tx.notification_events.updateMany({
        where: { id: eventId, lease_token: leaseToken, status: "processing" },
        data: {
          status: dead ? "dead" : "failed", next_attempt_at: nextAttemptAt,
          lease_token: null, lease_expires_at: null, last_error: error.slice(0, 1000),
        },
      });
      if (dead && changed.count) {
        await tx.departure_reminders.updateMany({
          where: { notification_event_id: eventId, status: "processing" }, data: { status: "failed" },
        });
      }
    });
  }

  async addDeliveryLog(input: Parameters<INotificationEventRepository["addDeliveryLog"]>[0]): Promise<void> {
    await this.db.notification_delivery_logs.createMany({
      data: {
        event_id: input.eventId, provider: input.provider, provider_message_id: input.providerMessageId,
        status: input.status, response: input.response,
      },
      skipDuplicates: true,
    });
  }
}
