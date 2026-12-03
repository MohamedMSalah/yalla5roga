import { z } from "zod";
import type { Prisma, user_notification_preferences } from "@prisma/client";

export const notificationPreferencesSchema = z.object({
  pushEnabled: z.boolean(),
  chatMessages: z.boolean(),
  mentions: z.boolean(),
  mentionPriority: z.boolean(),
  groupEvents: z.boolean(),
  outings: z.boolean(),
  voting: z.boolean(),
  reminders: z.boolean(),
  attendance: z.boolean(),
  lockScreenPreview: z.boolean(),
});
export const defaultNotificationPreferences = {
  pushEnabled: true,
  chatMessages: true,
  mentions: true,
  mentionPriority: true,
  groupEvents: true,
  outings: true,
  voting: true,
  reminders: true,
  attendance: true,
  lockScreenPreview: false,
};
export type NotificationPreferences = z.infer<typeof notificationPreferencesSchema>;

export function notificationPreferences(row: user_notification_preferences | null | undefined): NotificationPreferences {
  if (!row) return { ...defaultNotificationPreferences };
  return {
    pushEnabled: row.push_enabled,
    chatMessages: row.chat_notifications,
    mentions: row.mentions_enabled,
    mentionPriority: row.mention_priority,
    groupEvents: row.group_notifications,
    outings: row.outing_notifications,
    voting: row.voting_notifications,
    reminders: row.reminders_enabled,
    attendance: row.attendance_enabled,
    lockScreenPreview: row.lock_screen_preview,
  };
}

export function notificationPreferenceUpdate(patch: Partial<NotificationPreferences>) {
  return {
    push_enabled: patch.pushEnabled,
    chat_notifications: patch.chatMessages,
    mentions_enabled: patch.mentions,
    mention_priority: patch.mentionPriority,
    group_notifications: patch.groupEvents,
    outing_notifications: patch.outings,
    voting_notifications: patch.voting,
    reminders_enabled: patch.reminders,
    attendance_enabled: patch.attendance,
    lock_screen_preview: patch.lockScreenPreview,
  } satisfies Prisma.user_notification_preferencesUncheckedUpdateInput;
}
