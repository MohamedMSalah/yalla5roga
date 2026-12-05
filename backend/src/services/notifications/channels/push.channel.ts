import { getMessaging } from "firebase-admin/messaging";
import { prisma } from "../../../config/database.js";
import { initFirebase } from "../../../config/firebase.js";
import { notificationData } from "../../../types/notifications/notification.types.js";
import { controlTypes, resolvePush } from "../resolve-push.js";
import type { ChannelSendInput, ChannelSendResult, NotificationChannelSender } from "./notification-channel.js";

export class PushChannel implements NotificationChannelSender {
  readonly channel = "push";

  constructor(private readonly messaging = () => {
    initFirebase();
    return getMessaging();
  }) {}

  async send(input: ChannelSendInput): Promise<ChannelSendResult> {
    const uid = input.recipientUserId;
    if (!uid) return { provider: "fcm", status: "failed", retryable: false, error: "Missing push recipient" };
    const skip = (reason: string): ChannelSendResult => ({ provider: "fcm", status: "sent", response: { skipped: true, reason } });
    const registered = await prisma.user_fcm_tokens.findMany({ where: { user_id: uid, invalidated_at: null } });
    if (!registered.length) return skip("no_device_tokens");
    const payload = await resolvePush(uid, input.payload, input.inboxEventKey);
    if (!payload) return skip("no_longer_relevant_or_disabled");
    const data: Record<string, string> = {};
    for (const [key, value] of Object.entries(payload)) {
      if (typeof value === "string") data[key] = value;
    }
    const type = data.type ?? "system";
    const control = controlTypes.has(type);
    const expiresAt = ["meetup_location_requested", "smart_meetup_results"].includes(type)
      ? Date.parse(data.expiresAt ?? "") : NaN;
    const expiry = Number.isFinite(expiresAt) ? expiresAt : null;
    if (expiry !== null && expiry <= Date.now()) return skip("notification_expired");
    Object.assign(data, {
      eventId: input.eventId, pushId: input.eventId, recipientUserId: uid,
      notificationType: type, actionType: control ? "update" : "open",
      createdAt: data.createdAt ?? new Date().toISOString(),
    });

    const logs = await prisma.notification_delivery_logs.findMany({
      where: { event_id: input.eventId, provider: "fcm" }, select: { response: true },
    });
    const delivered = new Set(logs.flatMap(log => {
      const { deliveredTokenIds } = notificationData(log.response);
      return Array.isArray(deliveredTokenIds) ? deliveredTokenIds.filter(value => typeof value === "string") : [];
    }));
    const tokens = registered.filter(token => !delivered.has(token.id));
    if (!tokens.length) return skip("no_pending_device_tokens");
    let messaging;
    try {
      messaging = this.messaging();
    } catch {
      return { provider: "fcm", status: "failed", error: "Firebase Admin unavailable" };
    }

    const isLegacyAndroid = (token: (typeof tokens)[number]) => token.platform === "android" && token.renderer_version === 1;
    const batches = [
      { tokens: tokens.filter(token => !isLegacyAndroid(token)), showLegacyNotification: false },
      { tokens: tokens.filter(isLegacyAndroid), showLegacyNotification: !control },
    ];
    const alert = {
      title: data.lockScreenPreview === "true" ? data.title ?? "Yalla 5roga" : "Yalla 5roga",
      body: data.lockScreenPreview === "true" ? data.body ?? "New notification" : "You have a new notification",
    };
    const deliveredTokenIds: string[] = [];
    const invalidTokenIds: string[] = [];
    let failures = 0;
    for (const batch of batches) {
      // FCM admits up to 500 tokens per multicast.
      for (let start = 0; start < batch.tokens.length; start += 500) {
        const chunk = batch.tokens.slice(start, start + 500);
        try {
          const result = await messaging.sendEachForMulticast({
            tokens: chunk.map(token => token.token), data,
            ...(batch.showLegacyNotification && { notification: alert }),
            android: {
              priority: "high",
              ttl: expiry !== null ? Math.max(0, expiry - Date.now()) : control ? 3_600_000 : 86_400_000,
              ...(batch.showLegacyNotification && {
                notification: { icon: "ic_notification", tag: data.notificationId ?? input.eventId },
              }),
            },
            apns: control ? {
              headers: { "apns-push-type": "background", "apns-priority": "5" },
              payload: { aps: { contentAvailable: true } },
            } : {
              ...(expiry !== null && { headers: { "apns-expiration": String(Math.floor(expiry / 1000)) } }),
              payload: { aps: { alert, sound: "default", ...(type === "chat_message" && { category: "outing_chat" }) } },
            },
          });
          for (const [index, token] of chunk.entries()) {
            const response = result.responses[index];
            if (response?.success) {
              deliveredTokenIds.push(token.id);
              continue;
            }
            const code = response?.error?.code;
            if (code === "messaging/registration-token-not-registered" || code === "messaging/invalid-registration-token") {
              invalidTokenIds.push(token.id);
              await prisma.user_fcm_tokens.updateMany({
                where: { id: token.id, user_id: uid, token: token.token, last_seen_at: token.last_seen_at },
                data: { invalidated_at: new Date() },
              });
            } else failures++;
          }
        } catch {
          failures += chunk.length;
        }
      }
    }
    return {
      provider: "fcm", providerMessageId: failures ? undefined : `fcm-${input.eventId}`,
      status: failures ? "failed" : "sent", error: failures ? "FCM transient or configuration failure" : undefined,
      response: { deliveredTokenIds, invalidTokenIds, retryCount: failures },
    };
  }
}
