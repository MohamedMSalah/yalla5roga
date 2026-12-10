import type { MulticastMessage } from "firebase-admin/messaging";
import { createHash } from "node:crypto";

/** Keep resource/channel/category names aligned with PushNotificationPayload in Flutter. */
export function nativeNotificationKind(type: string, mention = false) {
  if (type.startsWith("chat") || type === "conversation_read")
    return { icon: "ic_notification_message", channel: mention ? "mentions" : "chat", category: "outing_chat" };
  if (["group_invite", "outing_invite"].includes(type))
    return { icon: "ic_notification_invitation", channel: "invitations", category: "invitations" };
  if (["group_invite_cancelled", "group_invite_expired"].includes(type))
    return { icon: "ic_notification_invitation", channel: "invitations", category: "activity" };
  if (type.includes("reminder") || type.includes("approaching"))
    return { icon: "ic_notification_reminder", channel: "reminders", category: "reminders" };
  if (type.startsWith("voting") || ["place_vote", "winner_selected", "tie_break_selected"].includes(type))
    return { icon: "ic_notification_voting", channel: "voting", category: "voting" };
  if (type === "meetup_location_requested")
    return { icon: "ic_notification_alert", channel: "groups", category: "smart_meetup" };
  if (type === "smart_meetup_cancelled")
    return { icon: "ic_notification_alert", channel: "groups", category: "smart_meetup" };
  if (type.startsWith("smart_meetup"))
    return { icon: "ic_notification_outing", channel: "groups", category: "smart_meetup" };
  if (type.endsWith("declined"))
    return { icon: "ic_notification_error", channel: type.startsWith("group") ? "groups" : "outings", category: "activity" };
  if (["membership_activated", "member_joined", "outing_invite_accepted"].includes(type))
    return { icon: "ic_notification_completed", channel: type.startsWith("outing") ? "outings" : "groups", category: "activity" };
  if (type.startsWith("group") || type.startsWith("member"))
    return { icon: "ic_notification", channel: "groups", category: "activity" };
  if (type === "outing_cancelled")
    return { icon: "ic_notification_alert", channel: "outings", category: "outings" };
  if (type.startsWith("outing") || type.startsWith("arrival") || type.startsWith("attendance") || type === "rsvp_opened")
    return { icon: "ic_notification_outing", channel: "outings", category: "outings" };
  return { icon: "ic_notification", channel: "outings", category: "activity" };
}

/** Recipient-language copy; names and messages remain in their original language. */
export function localizePush(data: Record<string, unknown>, language: string): Record<string, unknown> {
  const ar = language.toLowerCase().startsWith("ar");
  const type = String(data.type);
  const outing = String(data.outingTitle ?? "");
  const group = String(data.groupName ?? "");
  const person = String(data.memberName ?? "");
  const copy: Record<string, [string, string, string, string]> = {
    password_changed: ["Password changed", "تم تغيير كلمة المرور", "Your Yalla 5roga password was changed. If this was not you, secure your account.", "تم تغيير كلمة مرور يلا خروجة. لو مش إنت اللي غيّرتها، أمّن حسابك."],
    smart_meetup_cancelled: ["Smart Meetup cancelled", "تم إلغاء سمارت ميت أب", "Your Smart Meetup session was cancelled.", "تم إلغاء جلسة سمارت ميت أب."],
    group_invite_cancelled: ["Invitation cancelled", "تم إلغاء الدعوة", "A group invitation was cancelled.", "تم إلغاء دعوة للانضمام إلى جروب."],
    group_invite_expired: ["Invitation expired", "انتهت صلاحية الدعوة", "A group invitation expired.", "انتهت صلاحية دعوة للانضمام إلى جروب."],
    group_invite: ["New group invitation", "دعوة جديدة للانضمام إلى جروب",
      data.inviterName && group ? `${data.inviterName} invited you to join ${group}.` : "You have a new group invitation.",
      data.inviterName && group ? `${data.inviterName} دعاك للانضمام إلى ${group}.` : "عندك دعوة جديدة للانضمام إلى جروب."],
    outing_invite: ["New outing invitation", "دعوة جديدة لخروجة", `You are invited to ${outing || "an outing"}.`, outing ? `عندك دعوة لخروجة ${outing}.` : "عندك دعوة جديدة لخروجة."],
    membership_activated: ["You joined the group", "انضممت إلى الجروب", group ? `You joined ${group}.` : "Your membership is active.", group ? `انضممت إلى ${group}.` : "تم تفعيل عضويتك."],
    member_joined: ["New member joined", "عضو جديد انضم للجروب", person && group ? `${person} joined ${group}.` : "A new member joined your group.", person && group ? `${person} انضم إلى ${group}.` : "عضو جديد انضم للجروب."],
    member_left: ["Group membership updated", "تحديث أعضاء الجروب", person && group ? `${person} left ${group}.` : "A member left your group.", person && group ? `${person} غادر ${group}.` : "عضو غادر الجروب."],
    member_removed: ["Group membership updated", "تحديث أعضاء الجروب", person && group ? `${person} was removed from ${group}.` : "A member was removed from your group.", person && group ? `تمت إزالة ${person} من ${group}.` : "تمت إزالة عضو من الجروب."],
    group_updated: ["Group updated", "تم تحديث الجروب", group ? `${group} has been updated.` : "Your group has been updated.", group ? `تم تحديث ${group}.` : "تم تحديث بيانات الجروب."],
    group_invite_declined: ["Invitation declined", "تم رفض الدعوة", group ? `An invitation to ${group} was declined.` : "Your group invitation was declined.", group ? `تم رفض دعوة الانضمام إلى ${group}.` : "تم رفض دعوة الجروب."],
    outing_invite_accepted: ["Invitation accepted", "تم قبول الدعوة", `An invitation to ${outing || "your outing"} was accepted.`, outing ? `تم قبول دعوة ${outing}.` : "تم قبول دعوة الخروجة."],
    outing_invite_declined: ["Invitation declined", "تم رفض الدعوة", `An invitation to ${outing || "your outing"} was declined.`, outing ? `تم رفض دعوة ${outing}.` : "تم رفض دعوة الخروجة."],
    outing_created: [group ? `New outing in ${group}` : "New outing", group ? `خروجة جديدة في جروب ${group}` : "خروجة جديدة", outing, outing],
    outing_updated: ["Your outing has been updated", "تم تحديث الخروجة", `${outing || "Your outing"} has new details.`, outing ? `تم تحديث تفاصيل ${outing}.` : "تم تحديث تفاصيل الخروجة."],
    outing_confirmed: ["Outing confirmed", "تم تأكيد الخروجة", `${outing || "Your outing"} is confirmed.`, outing ? `تم تأكيد ${outing}.` : "تم تأكيد الخروجة."],
    outing_cancelled: ["Outing cancelled", "تم إلغاء الخروجة", `${outing || "Your outing"} has been cancelled.`, outing ? `تم إلغاء ${outing}.` : "تم إلغاء الخروجة."],
    voting_started: ["It's time to vote!", "حان وقت التصويت!", `Choose your favorite place for ${outing || "your outing"}.`, outing ? `اختار المكان المناسب لخروجة ${outing}.` : "اختار المكان المناسب للخروجة."],
    voting_deadline_approaching: ["Don't forget to vote", "ما تنساش التصويت", `Voting for ${outing || "your outing"} ends within 1 hour.`, outing ? `التصويت لخروجة ${outing} بينتهي خلال ساعة.` : "التصويت بينتهي خلال ساعة."],
    voting_deadline_updated: ["Voting deadline updated", "تم تحديث موعد انتهاء التصويت", `Check the new voting deadline for ${outing || "your outing"}.`, outing ? `شوف موعد انتهاء التصويت الجديد لخروجة ${outing}.` : "شوف موعد انتهاء التصويت الجديد."],
    voting_closed: [data.votingState === "tie_pending" ? "Voting needs your attention" : "The votes are in!", data.votingState === "tie_pending" ? "التصويت محتاج قرارك" : "نتيجة التصويت جاهزة!", `View the voting results for ${outing || "your outing"}.`, outing ? `شوف نتيجة التصويت لخروجة ${outing}.` : "شوف نتيجة التصويت للخروجة."],
    winner_selected: ["The votes are in!", "نتيجة التصويت جاهزة!", data.venueName ? `${data.venueName} has been selected for ${outing || "your outing"}.` : "Your outing destination has been selected.", data.venueName ? `تم اختيار ${data.venueName} للخروجة.` : "تم اختيار مكان الخروجة."],
    tie_break_selected: ["Tie resolved", "تم حسم التعادل", data.venueName ? `${data.venueName} has been selected.` : "View the selected outing destination.", data.venueName ? `تم اختيار ${data.venueName}.` : "شوف المكان المختار للخروجة."],
    rsvp_opened: ["Confirm your attendance", "أكّد حضورك", `Let everyone know if you are going to ${outing || "your outing"}.`, outing ? `أكّد حضورك لخروجة ${outing}.` : "أكّد حضورك للخروجة."],
    attendance_changed: ["Attendance updated", "تم تحديث الحضور", `A participant updated their RSVP for ${outing || "your outing"}.`, outing ? `أحد المشاركين حدّث حضوره لخروجة ${outing}.` : "أحد المشاركين حدّث حضوره."],
    arrival_changed: ["A participant arrived", "أحد المشاركين وصل", `A participant checked in for ${outing || "your outing"}.`, outing ? `أحد المشاركين سجّل وصوله لخروجة ${outing}.` : "أحد المشاركين سجّل وصوله."],
    arrival_reminder: ["Your outing is starting", "الخروجة بتبدأ", `Open ${outing || "your outing"} to check in when you arrive.`, outing ? `افتح ${outing} وسجّل وصولك لما توصل.` : "افتح الخروجة وسجّل وصولك لما توصل."],
    outing_reminder: ["Your outing starts soon", "الخروجة قربت تبدأ", `${outing || "Your outing"} starts within 1 hour.`, outing ? `${outing} بتبدأ خلال ساعة.` : "الخروجة بتبدأ خلال ساعة."],
    venue_reminder: ["Your meeting place", "مكان اللقاء", data.venueName ? `Meet at ${data.venueName} for ${outing || "your outing"}.` : "Open your outing to view the meeting place.", data.venueName ? `اللقاء في ${data.venueName}.` : "افتح الخروجة لمعرفة مكان اللقاء."],
    departure_reminder: ["It's time to leave!", "حان وقت التحرك!", "Check your outing for your estimated departure time.", "افتح الخروجة لمعرفة وقت التحرك المقدّر."],
    smart_meetup_results: ["Your meetup recommendations are ready!", "اقتراحات أماكن الخروجة جاهزة!", "Open Smart Meetup to view the suitable places.", "افتح سمارت ميت أب وشوف الأماكن المناسبة."],
    meetup_location_requested: ["Your location is needed", "محتاجين نقطة بدايتك", "Provide your starting location to help find meetup places.", "شارك نقطة بدايتك للمساعدة في اختيار مكان اللقاء."],
  };
  const selected = copy[type];
  const result = { ...data, language: ar ? "ar" : "en", localized: "true" };
  if (selected) Object.assign(result, { title: selected[ar ? 1 : 0], body: selected[ar ? 3 : 2] });
  const scheduled = Date.parse(String(data.scheduledAt ?? ""));
  if (["outing_created", "outing_updated"].includes(type) && Number.isFinite(scheduled)) {
    // The current app's calendar contract uses Cairo; no per-account time-zone field exists.
    const when = new Intl.DateTimeFormat(ar ? "ar-EG" : "en-GB", {
      timeZone: "Africa/Cairo", dateStyle: "medium", timeStyle: "short",
    }).format(new Date(scheduled));
    Object.assign(result, { body: `${outing} · ${when}` });
  }
  return result;
}

const dataKeys = [
  "notificationId", "eventId", "pushId", "recipientUserId", "type", "notificationType", "actionType", "createdAt",
  "updatedAt", "inboxType", "isRead", "actionRequired", "revision", "createdCursor", "readThroughCursor",
  "groupId", "outingId", "invitationId", "sessionId", "messageId", "inputVersion", "calculationAttempt", "requesterId",
  "expiresAt", "deadline", "schedule", "roundNumber", "votingState", "senderId", "senderName", "conversationTitle",
  "messageSentAt", "mention", "directMention", "chatOpen", "lockScreenPreview", "unreadCount", "title", "body",
  "language", "localized", "readAt", "readAll", "groupName", "inviterName", "venueName",
] as const;

/** System-displayable alerts; silent controls never generate another visible card. */
export function buildNativePush(payload: Record<string, unknown>, control: boolean, expiresAt?: Date): Omit<MulticastMessage, "tokens"> {
  const data: Record<string, string> = { schemaVersion: "1" };
  for (const key of dataKeys) if (typeof payload[key] === "string") data[key] = payload[key];
  const type = data.type ?? "system";
  const kind = nativeNotificationKind(type, data.mention === "true");
  data.eventType = type;
  data.destination = kind.category;
  const entity = data.messageId ? ["message", data.messageId] : data.invitationId ? ["invitation", data.invitationId]
    : data.sessionId ? ["smart_meetup", data.sessionId] : data.outingId ? ["outing", data.outingId] : data.groupId ? ["group", data.groupId] : null;
  if (entity) { data.entityType = entity[0]!; data.entityId = entity[1]!; }
  const expires = Math.min(expiresAt?.getTime() ?? Infinity, Date.parse(data.expiresAt ?? "") || Infinity,
    Date.now() + (control ? 3_600_000 : 86_400_000));
  const ar = data.language === "ar";
  const preview = data.lockScreenPreview === "true";
  const alert = preview
    ? { title: data.title ?? "Yalla 5roga", body: data.body ?? (ar ? "عندك إشعار جديد" : "You have a new notification") }
    : { title: "Yalla 5roga", body: ar ? "عندك إشعار جديد" : "You have a new notification" };
  if (!preview) {
    for (const key of ["senderName", "conversationTitle", "groupName", "inviterName", "venueName"]) delete data[key];
    Object.assign(data, alert, { redacted: "true" });
  }
  const resource = data.invitationId ?? data.sessionId ?? data.outingId ?? data.groupId ?? data.notificationId ?? data.eventId;
  const thread = `${kind.channel === "chat" || kind.channel === "mentions" ? "chat" : kind.channel}.${data.recipientUserId}.${resource}`;
  const badge = Number(data.unreadCount);
  const high = ["mentions", "invitations", "reminders"].includes(kind.channel);
  const message: Omit<MulticastMessage, "tokens"> = {
    data,
    ...(!control && { notification: alert }),
    android: {
      priority: control ? "normal" : "high", ttl: Math.max(0, expires - Date.now()),
      ...(!control && {
        notification: {
          ...alert, icon: kind.icon, channelId: `yalla_${kind.channel}_v1`,
          tag: `push.${createHash("sha256").update(data.recipientUserId ?? "").digest("hex").slice(0, 16)}.${data.notificationId ?? data.eventId}`,
          color: "#7C3AED", sound: "default",
          priority: high ? "high" : "default", visibility: preview ? "public" : "secret",
          ...(Number.isSafeInteger(badge) && badge >= 0 && { notificationCount: badge }),
        }
      }),
    },
    apns: {
      headers: {
        "apns-push-type": control ? "background" : "alert", "apns-priority": control ? "5" : "10",
        "apns-expiration": String(Math.floor(expires / 1000)),
        ...(!control && data.notificationId && { "apns-collapse-id": data.notificationId }),
      },
      payload: {
        aps: control ? { contentAvailable: true } : {
          alert: { ...alert, ...(preview && data.conversationTitle && { subtitle: data.conversationTitle }) },
          contentAvailable: true,
          sound: "default", category: kind.category, threadId: thread,
          ...(Number.isSafeInteger(badge) && badge >= 0 && { badge }),
        }
      },
    },
  };
  // Prefer a small generic alert over permanently rejecting an oversized private preview.
  if (!control && Buffer.byteLength(JSON.stringify(message), "utf8") > 3_800) {
    const safe = { title: "Yalla 5roga", body: ar ? "عندك إشعار جديد" : "You have a new notification" };
    Object.assign(data, safe, { redacted: "true", lockScreenPreview: "false" });
    for (const key of ["senderName", "conversationTitle", "groupName", "inviterName", "venueName"]) delete data[key];
    message.notification = safe;
    if (message.android?.notification) Object.assign(message.android.notification, safe, { visibility: "secret" });
    if (message.apns?.payload?.aps) {
      message.apns.payload.aps.alert = safe;
    }
  }
  return message;
}
