import type {
  notification_events_channel,
  notification_delivery_logs,
  notification_events_status,
  notification_events,
} from "@prisma/client";

export type NotificationEvent = notification_events;
export type NotificationDeliveryLog = notification_delivery_logs;
export type NotificationChannel = notification_events_channel;
export type NotificationEventStatus = notification_events_status;
export const notificationEventTypes = [
  "group_created", "group_updated", "member_joined", "member_left", "member_removed", "membership_activated",
  "outing_created", "outing_reminder", "voting_started", "voting_deadline_approaching",
  "voting_closed", "voting_deadline_updated", "rsvp_opened", "venue_reminder", "arrival_reminder", "arrival_changed",
  "chat_updated", "chat_deleted", "conversation_read", "invitation_resolved",
  "group_invite", "outing_invite", "outing_updated", "attendance_changed", "chat_message",
  "voting_closed_early", "voting_deadline_reached", "winner_selected", "tie_break_selected",
  "outing_confirmed", "outing_cancelled", "smart_meetup_changed", "meetup_location_requested", "departure_reminder", "password_changed", "system",
] as const;
export type NotificationEventType = typeof notificationEventTypes[number];

export type GroupInvitePayload = {
  whatsappOptIn?: boolean;
  invitationId: string;
  groupId: string;
  groupName: string;
  inviterName: string;
  invitedPhone: string;
  deepLink: string;
  appDeepLink: string;
  body: string;
};

