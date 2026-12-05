/** Recover routing metadata from the durable event key, including older rows. */
export function notificationTarget(eventKey: string | null, fallback: string) {
  const [event, id] = eventKey?.split(":", 3) ?? [];
  let type = event || fallback;
  switch (type) {
    case "attendance":
      type = "attendance_changed";
      break;
    case "outing_initial_vote_options":
      type = "outing_created";
      break;
    case "vote_options_reset":
    case "vote_options_replace":
    case "vote_tie":
      type = "place_vote";
      break;
  }

  return {
    type,
    ...(type === "chat_message" && id ? { messageId: id } : {}),
    ...(type === "group_invite" && id ? { invitationId: id } : {}),
  };
}

/** Keep the database event family while exposing its more specific push type. */
export function pushNotificationType(eventType: string, targetType: string): string {
  switch (targetType) {
    case "outing_invite_accepted":
    case "outing_invite_declined":
      return eventType === "outing_invite" ? targetType : eventType;
    case "group_invite_declined":
    case "group_invite_cancelled":
    case "group_invite_expired":
      return eventType === "system" ? targetType : eventType;
    case "smart_meetup_results":
    case "smart_meetup_cancelled":
      return eventType === "smart_meetup_changed" ? targetType : eventType;
    default:
      return eventType;
  }
}
