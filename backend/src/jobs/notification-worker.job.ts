import {dispatchOne} from "../services/whatsapp/invitations.js";
import {metric} from "../services/whatsapp/verification.js";
import { cleanupWhatsApp } from "../services/whatsapp/verification.js";
import { scheduleJob } from "../monitoring/jobs.js";
import { getNotificationConfig } from "../config/notifications.js";
import { NotificationDispatcher } from "../services/notifications/dispatch-notification.js";
import { enqueueDueNotificationReminders } from "./notification-reminders.job.js";
import { prisma } from "../config/database.js";

/**
 * Background consumer for the notification outbox. Mirrors the architecture
 * diagram's Notification Worker: claim → deliver (WhatsApp) → log → retry.
 */
export function startNotificationWorker(
  dispatcher = new NotificationDispatcher(),
  config = getNotificationConfig(),
) {
  return scheduleJob("notification_worker", config.worker.intervalMs, async () => {
    // A reminder failure must not stop already queued notifications from delivering.
    const reminder = await enqueueDueNotificationReminders().then(() => ({ ok: true } as const),
      (error: unknown) => ({ ok: false, error } as const));
    await dispatcher.processBatch();
    await dispatchOne().catch(()=>metric("worker_error"));
    if (!reminder.ok) throw reminder.error;
  });
}

export function startNotificationRetentionJob() {
  return scheduleJob("notification_retention", 60 * 60_000, async () => {
    await prisma.outing_phone_invitations.deleteMany({where:{expires_at:{lt:new Date()}}});
    await cleanupWhatsApp();
    await prisma.$queryRaw`SELECT v2_purge_invalid_fcm_tokens()`;
  });
}
