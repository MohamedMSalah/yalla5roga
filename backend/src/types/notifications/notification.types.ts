import type { notifications } from "@prisma/client";

export type Notification = notifications & { is_read: boolean; image_url: string | null };
export type NotificationType =
  "outing" | "group" | "chat" | "vote" | "invitation" | "system" | "smart_meetup" | "departure_reminder";

export function notificationData(value: notifications["data"]) {
  return value && typeof value === "object" && !Array.isArray(value) ? value : {};
}

export function notificationView(row: notifications): Notification {
  const { image_url } = notificationData(row.data);
  return { ...row, is_read: row.read_at !== null, image_url: typeof image_url === "string" ? image_url : null };
}

export type CreateNotificationInput = {
  user_id: string;
  body: string;
  image_url?: string | null;
  type?: NotificationType;
  outing_id?: string | null;
  group_id?: string | null;
  action_required?: boolean;
  event_key?: string | null;
};

export type UpdateNotificationInput = {
  is_read?: boolean;
  action_required?: boolean;
};
