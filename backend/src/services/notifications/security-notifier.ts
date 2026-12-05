import { randomUUID } from "node:crypto";
import { prisma } from "../../config/database.js";
import { logger } from "../../monitoring/logger.js";
import { persistNotifications } from "./persist-notification.js";

/** Called after a successful credential change. Notification failure cannot undo it. */
export async function notifyPasswordChanged(uid: string) {
  try {
    await prisma.$transaction(tx => persistNotifications(tx, {
      recipients: [uid], eventKey: `password_changed:${randomUUID()}`, eventType: "password_changed", type: "system",
      title: "Password changed", body: "Your Yalla 5roga password was changed. If this was not you, secure your account.",
    }));
  } catch {
    logger.warn({ event: "security_notification_enqueue_failed" }, "Security notification could not be queued");
  }
}
