import { prisma } from "../../config/database.js";
import { mentionedUserIds } from "../chat/chat-mentions.js";
import { arrivalWindowOpen } from "../outings/arrival-policy.js";
import { MeetupSubscriptionAuthorizationPolicy } from "../meetups/meetup-subscription-authorization.policy.js";
import { LocationRequestAuthorizationPolicy } from "../meetups/location-request-authorization.policy.js";
import { AppError } from "../../utils/errors.js";
import { notificationTarget, pushNotificationType } from "./notification-target.js";
import { notificationPreferences } from "./notification-preferences.js";
import { notificationData } from "../../types/notifications/notification.types.js";
import { localizePush } from "./native-push-payload.js";
import { DepartureReminderEligibilityPolicy, fingerprint } from "./departure-reminder-eligibility.policy.js";
import { NotificationSyncDatasource } from "../../datasources/notifications/notification-sync.datasource.js";

const notificationSync = new NotificationSyncDatasource();

export const controlTypes = new Set([
  "chat_updated",
  "chat_deleted",
  "conversation_read",
  "invitation_resolved",
]);

/** Revalidate the current recipient, resource, content and preferences before delivery. */
export async function resolvePush(
  uid: string,
  payload: Record<string, unknown>,
  inboxEventKey?: string | null,
  options?: { allowSentDepartureReminder?: boolean },
) {
  const payloadType = String(payload.type ?? payload.notificationType ?? "system");
  // Previously stored acceptance notifications reused the pending-invitation type.
  const type = pushNotificationType(payloadType, notificationTarget(inboxEventKey ?? null, payloadType).type);
  const control = controlTypes.has(type);
  const user = await prisma.users.findUnique({
    where: { id: uid, status: "active" },
    select: { preferred_language: true, user_notification_preferences_via_user_id: true },
  });
  if (!user) return null;
  const prefs = notificationPreferences(user.user_notification_preferences_via_user_id);
  const messageId =
    typeof payload.messageId === "string" ? payload.messageId : null;
  const key = inboxEventKey ?? (messageId ? `chat_message:${messageId}:${uid}` : null);
  const inbox = key ? await notificationSync.findForPush(uid, key) : null;
  if (!control && inboxEventKey && !inbox) return null;
  const metadata = notificationData(inbox?.data ?? null);
  const data: Record<string, unknown> = {
    ...metadata,
    ...payload,
    type,
    notificationType: type,
    ...(inbox
      ? {
          notificationId: inbox.id,
          createdAt: inbox.created_at.toISOString(),
          updatedAt: inbox.updated_at.toISOString(),
          inboxType: inbox.type,
          isRead: String(inbox.read_at !== null),
          actionRequired: String(inbox.action_required),
          revision: inbox.revision,
          createdCursor: inbox.createdCursor,
        }
      : {}),
    lockScreenPreview: String(prefs.lockScreenPreview),
    unreadCount: String(
      await prisma.notifications.count({
        where: { user_id: uid, read_at: null },
      }),
    ),
  };
  if (!prefs.pushEnabled && !control) return null;
  if (!control && type === "outing_invite" && !prefs.invitationNotifications) return null;
  const localized = () => localizePush(data, user.preferred_language);
  // Dismissal controls can erase content for a user who no longer has access.
  if (control && type !== "chat_updated") return localized();
  if (!control && inbox?.read_at) return null;
  if (type === "group_invite_cancelled" || type === "group_invite_expired") {
    if (!prefs.groupEvents || !prefs.invitationNotifications || typeof data.invitationId !== "string") return null;
    const invitation = await prisma.group_invitations.findUnique({ where: { id: data.invitationId } });
    return invitation?.invitee_user_id === uid && invitation.status === (type === "group_invite_cancelled" ? "revoked" : "expired")
      ? localized() : null;
  }
  if (type === "smart_meetup_cancelled") {
    if ((data.groupId && !prefs.groupEvents) || !prefs.smartMeetup ||
        typeof data.sessionId !== "string" || !inbox) return null;
    const policy = new MeetupSubscriptionAuthorizationPolicy();
    const state = await policy.current(data.sessionId);
    return policy.permits(state, uid) && state.status === "CANCELLED" && state.input_version === Number(data.inputVersion)
      ? localized() : null;
  }
  if (type === "smart_meetup_results") {
    const { sessionId, inputVersion, calculationAttempt } = data;
    const attempt = Number(calculationAttempt);
    if ((data.groupId && !prefs.groupEvents) || !prefs.smartMeetup ||
        !inbox || typeof sessionId !== "string" || !Number.isSafeInteger(attempt) || attempt < 1) return null;
    const policy = new MeetupSubscriptionAuthorizationPolicy();
    const state = await policy.current(sessionId, attempt);
    if (!policy.permits(state, uid) || !state.active || state.private_attempt ||
        state.input_version !== Number(inputVersion) || state.attempt !== attempt ||
        (state.calculation_status !== "READY" && state.calculation_status !== "PARTIAL")) return null;
    return localized();
  }
  if (type === "meetup_location_requested") {
    const { sessionId, requesterId, expiresAt } = data;
    const now = new Date();
    if (user.user_notification_preferences_via_user_id?.meetup_notifications === false ||
        !inbox || typeof sessionId !== "string" || typeof requesterId !== "string" ||
        typeof expiresAt !== "string" || !(Date.parse(expiresAt) > now.getTime())) return null;
    try {
      const { eligible } = await prisma.$transaction(tx =>
        new LocationRequestAuthorizationPolicy().check(tx, sessionId, requesterId, uid, now));
      return eligible ? localized() : null;
    } catch (error) {
      if (error instanceof AppError && [403, 404, 409].includes(error.statusCode)) return null;
      throw error;
    }
  }
  if (data.outingId) {
    const outing = await prisma.outings.findUnique({
      where: { id: String(data.outingId) },
      include: { outing_voting_rounds_ref: true },
    });
    if (!outing) return null;
    data.outingTitle = outing.title;
    if (outing.scheduled_at) data.scheduledAt = outing.scheduled_at.toISOString();
    if (outing.location_name) data.venueName = outing.location_name;
    if (outing.group_id) {
      const group = await prisma.groups.findUnique({ where: { id: outing.group_id }, select: { name: true } });
      if (group) data.groupName = group.name;
    }
    if (type === "outing_invite" && !(await prisma.outing_participants.findFirst({
      where: { outing_id: outing.id, user_id: uid, participation_source: "explicit_invitation", status: "pending", expires_at: { gt: new Date() } },
    }))) return null;
    const [access] = await prisma.$queryRaw<Array<{ allowed: boolean }>>`
      SELECT v2_can_participate(${outing.id}::uuid,${uid}) AS allowed
    `;
    if (!access?.allowed) {
      if (
        type !== "outing_invite" ||
        !(await prisma.outing_participants.findFirst({
          where: { outing_id: outing.id, user_id: uid, participation_source: "explicit_invitation",
            status: "pending", expires_at: { gt: new Date() } },
        }))
      )
        return null;
    }
    if (type === "venue_reminder" && outing.location_name) data.venueName = outing.location_name;
    const round = outing.outing_voting_rounds_ref;
    if (data.roundNumber && Number(data.roundNumber) !== outing.current_round_number) return null;
    if (data.votingState === "tie_pending" &&
      (outing.status !== "voting" || (round?.close_reason !== "tie" && round?.close_reason !== "zero_votes"))) return null;
    const reminder =
      type.includes("reminder") ||
      type.includes("approaching") ||
      type === "rsvp_opened";
    if (reminder && ["cancelled", "past"].includes(outing.status)) return null;
    if (reminder && !prefs.reminders) return null;
    if (type === "voting_started" || type === "voting_deadline_approaching" || type === "voting_deadline_updated") {
      if (
        outing.status !== "voting" ||
        round?.status !== "active" ||
        round.ends_at <= new Date() ||
        (data.deadline && data.deadline !== round.ends_at.toISOString())
      )
        return null;
    }
    if (
      ["outing_reminder", "venue_reminder", "rsvp_opened"].includes(type) &&
      outing.scheduled_at &&
      outing.scheduled_at <= new Date()
    )
      return null;
    if (type === "voting_deadline_approaching" && outing.current_round_number != null && await prisma.outing_votes.findFirst({
      where: { outing_id: outing.id, round_number: outing.current_round_number, user_id: uid }, select: { user_id: true },
    })) return null;
    if (data.schedule && data.schedule !== outing.scheduled_at?.toISOString())
      return null;
    if (type === "departure_reminder") {
      const valid = await prisma.$transaction(async tx => {
        const reminder = await tx.departure_reminders.findFirst({
          where: {
            user_id: uid,
            outing_id: outing.id,
            notification_event_id: String(data.eventId ?? ""),
            status: options?.allowSentDepartureReminder
              ? { in: ["processing", "sent"] }
              : "processing",
          },
        });
        if (!reminder) return false;
        const current = await new DepartureReminderEligibilityPolicy().resolve(tx, uid, outing.id, new Date());
        return current.start && current.inputs && reminder.travel_input_version === current.travelInputVersion &&
          reminder.input_fingerprint === fingerprint([current.inputs, current.view.preparation_buffer_minutes, current.travelInputVersion]);
      });
      if (!valid) return null;
    }
    if (
      type === "arrival_reminder" &&
      (!arrivalWindowOpen(outing, new Date()) ||
        (await prisma.outing_arrivals.findUnique({
          where: { outing_id_user_id: { outing_id: outing.id, user_id: uid } },
        })))
    )
      return null;
    if (messageId) {
      const message = await prisma.chat_messages.findFirst({
        where: { id: messageId, outing_id: outing.id },
        include: { outing_participants_ref: { select: { users_via_user_id: { select: { name: true } } } } },
      });
      if (!message?.text || message.deleted_at || inbox?.read_at || message.sender_id === uid) return null;
      const mentioned = mentionedUserIds(message.text).includes(uid);
      if (!(mentioned ? prefs.mentions : prefs.chatMessages)) return null;
      const sender = message.outing_participants_ref.users_via_user_id;
      Object.assign(data, {
        title: `${sender.name} — ${outing.title}`,
        body: message.text
          .replace(
            /<@[^|<>]+\|([^<>]*)>/g,
            (_, name: string) => `@${decodeURIComponent(name)}`,
          )
          .slice(0, 500),
        senderName: sender.name,
        senderId: message.sender_id,
        conversationTitle: outing.title,
        messageSentAt: message.sent_at.toISOString(),
        directMention: String(mentioned),
        mention: String(mentioned && prefs.mentionPriority),
        chatOpen: String(
          !["cancelled", "past"].includes(outing.status) &&
            (!outing.scheduled_at ||
              outing.scheduled_at.getTime() + 7_200_000 > Date.now()),
        ),
      });
    }
    if (type.startsWith("voting") || type.includes("selected")) {
      if (!prefs.voting) return null;
    } else if (reminder) {
      if (!prefs.reminders) return null;
    } else if (type.includes("attendance") || type === "arrival_changed") {
      if (!prefs.attendance) return null;
    } else if (!type.startsWith("chat") && type !== "outing_invite" && !prefs.outings) return null;
  } else if (data.groupId && type !== "group_invite") {
    if (
      !prefs.groupEvents ||
      !(await prisma.group_members.findUnique({
        where: {
          group_id_user_id: { group_id: String(data.groupId), user_id: uid },
        },
      }))
    )
      return null;
  }
  if (type === "group_invite") {
    if (!prefs.groupEvents || !prefs.invitationNotifications || !data.invitationId) return null;
    const invitation = await prisma.group_invitations.findUnique({
      where: { id: String(data.invitationId) },
    });
    if (
      !invitation ||
      invitation.invitee_user_id !== uid ||
      invitation.status !== "pending" ||
      invitation.expires_at <= new Date()
    )
      return null;
  }
  return localized();
}
