import { prisma } from "../config/database.js";

// Conservative look-ahead exceeds the maximum quiet period. Preserve leases,
// retries, the one-hour reminder window and the original delivery checks.
export async function hasUpcomingWork() {
  const [row] = await prisma.$queryRaw<Array<{ busy: boolean }>>`
    WITH horizon AS (SELECT now() + interval '16 minutes' AS stop_at)
    SELECT
      EXISTS (SELECT FROM notification_events WHERE status IN ('pending','processing','failed'))
      OR EXISTS (SELECT FROM whatsapp_dispatch WHERE state='queued')
      OR EXISTS (SELECT FROM account_deletions WHERE completed_at IS NULL)
      OR EXISTS (SELECT FROM departure_reminders, horizon
        WHERE status='pending' AND scheduled_send_at <= stop_at)
      OR EXISTS (SELECT FROM group_invitations, horizon
        WHERE status='pending' AND expires_at <= stop_at)
      OR EXISTS (SELECT FROM outing_voting_rounds, horizon
        WHERE status='active' AND ends_at <= stop_at + interval '1 hour')
      OR EXISTS (SELECT FROM outings, horizon
        WHERE (status IN ('voting','confirmed')
          AND scheduled_at BETWEEN now() - interval '24 hours' AND stop_at + interval '1 hour')
          OR (status='confirmed' AND COALESCE(ends_at, scheduled_at + interval '6 hours') <= stop_at))
      AS busy
  `;
  return row?.busy !== false;
}
