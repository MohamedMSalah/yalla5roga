import { notificationData, type Notification } from "../../types/notifications/notification.types.js";
import { localizePush } from "./native-push-payload.js";
import { notificationTarget } from "./notification-target.js";

export function notificationResponse(row: Notification, preferredLanguage?: string) {
  const target = notificationTarget(row.event_key, row.type);
  const data = notificationData(row.data);
  const eventType = typeof data.notificationType === "string" ? data.notificationType : target.type;
  const messageId = typeof data.messageId === "string" ? data.messageId : target.messageId;
  const localized = preferredLanguage
    ? localizePush({ ...data, type: eventType, title: row.title, body: row.body }, preferredLanguage)
    : null;
  return {
    ...data,
    ...row,
    eventType,
    messageId,
    title: typeof localized?.title === "string" ? localized.title : row.title,
    body: typeof localized?.body === "string" ? localized.body : row.body,
  };
}
