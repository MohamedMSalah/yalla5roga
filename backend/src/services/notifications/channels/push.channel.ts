import { getMessaging } from "firebase-admin/messaging";
import { prisma } from "../../../config/database.js";
import { initFirebase } from "../../../config/firebase.js";
import { notificationData } from "../../../types/notifications/notification.types.js";
import { controlTypes, resolvePush } from "../resolve-push.js";
import { buildNativePush } from "../native-push-payload.js";
import type { ChannelSendInput, ChannelSendResult, NotificationChannelSender } from "./notification-channel.js";

const invalidTokenCodes = new Set(["messaging/registration-token-not-registered", "messaging/invalid-registration-token"]);
const permanentCodes = new Set(["messaging/invalid-argument", "messaging/invalid-payload", "messaging/payload-size-limit-exceeded",
  "messaging/invalid-data-payload-key", "messaging/mismatched-credential", "messaging/third-party-auth-error", "messaging/authentication-error"]);
function errorCode(error: unknown): string {
  return typeof error === "object" && error !== null && "code" in error && typeof error.code === "string" ? error.code : "messaging/unknown-error";
}

export function partitionTokensByChannelVersion<T extends { renderer_version: number }>(
  tokens: T[],
  isControl: boolean,
): Array<{ channelVersion: 1 | 2; tokens: T[] }> {
  if (isControl) return tokens.length ? [{ channelVersion: 1, tokens }] : [];
  const v2 = tokens.filter(token => token.renderer_version >= 3);
  const v1 = tokens.filter(token => token.renderer_version < 3);
  const groups: Array<{ channelVersion: 1 | 2; tokens: T[] }> = [];
  if (v2.length) groups.push({ channelVersion: 2, tokens: v2 });
  if (v1.length) groups.push({ channelVersion: 1, tokens: v1 });
  return groups;
}

export class PushChannel implements NotificationChannelSender {
  readonly channel = "push";
  constructor(private readonly messaging = () => { initFirebase(); return getMessaging(); }) {}

  async send(input: ChannelSendInput): Promise<ChannelSendResult> {
    const uid = input.recipientUserId;
    if (!uid) return { provider: "fcm", status: "failed", retryable: false, error: "Missing push recipient" };
    const skip = (reason: string): ChannelSendResult => ({ provider: "fcm", status: "sent", response: { skipped: true, reason } });
    if (input.expiresAt && input.expiresAt <= new Date()) return skip("notification_expired");
    const registered = await prisma.user_fcm_tokens.findMany({ where: { user_id: uid, invalidated_at: null } });
    if (!registered.length) return skip("no_device_tokens");
    const resolved = await resolvePush(uid, input.payload, input.inboxEventKey);
    if (!resolved) return skip("no_longer_relevant_or_disabled");
    const type = String(resolved.type ?? "system");
    const expiry = Date.parse(String(resolved.expiresAt ?? ""));
    if (Number.isFinite(expiry) && expiry <= Date.now()) return skip("notification_expired");
    const isControl = controlTypes.has(type);
    const baseData = {
      ...resolved, eventId: input.eventId, pushId: input.eventId, recipientUserId: uid,
      notificationType: type, actionType: isControl ? "update" : "open",
      createdAt: resolved.createdAt ?? new Date().toISOString(),
    };

    const logs = await prisma.notification_delivery_logs.findMany({
      where: { event_id: input.eventId, provider: "fcm" }, select: { response: true },
    });
    const finished = new Set(logs.flatMap(log => {
      const response = notificationData(log.response);
      return [response.acceptedTokenIds, response.deliveredTokenIds, response.terminalTokenIds].flatMap(value =>
        Array.isArray(value) ? value.filter((id): id is string => typeof id === "string") : []);
    }));
    const tokens = registered.filter(token => !finished.has(token.id));
    if (!tokens.length) return skip("no_pending_device_tokens");
    let messaging;
    try { messaging = this.messaging(); }
    catch { return { provider: "fcm", status: "failed", retryable: false, error: "Firebase Admin configuration unavailable" }; }

    const acceptedTokenIds: string[] = [], invalidTokenIds: string[] = [], terminalTokenIds: string[] = [];
    const errors = new Set<string>();
    let retryCount = 0;
    // Sequential bounded batches bound provider load; other devices retain their registrations.
    for (const group of partitionTokensByChannelVersion(tokens, isControl)) {
      const payload = buildNativePush(baseData, isControl, input.expiresAt, group.channelVersion);
      for (let start = 0; start < group.tokens.length; start += 500) {
        const chunk = group.tokens.slice(start, start + 500);
        try {
          const result = await messaging.sendEachForMulticast({ ...payload, tokens: chunk.map(token => token.token) });
          for (const [index, token] of chunk.entries()) {
            const response = result.responses[index];
            if (response?.success) { acceptedTokenIds.push(token.id); continue; }
            const code = errorCode(response?.error);
            errors.add(code);
            if (invalidTokenCodes.has(code)) {
              invalidTokenIds.push(token.id);
              await prisma.user_fcm_tokens.updateMany({
                where: { id: token.id, user_id: uid, token: token.token, last_seen_at: token.last_seen_at },
                data: { invalidated_at: new Date() },
              });
            } else if (permanentCodes.has(code)) terminalTokenIds.push(token.id);
            else retryCount++;
          }
        } catch (error) {
          const code = errorCode(error);
          errors.add(code);
          if (permanentCodes.has(code)) terminalTokenIds.push(...chunk.map(token => token.id));
          else retryCount += chunk.length;
        }
      }
    }
    const failed = retryCount > 0 || terminalTokenIds.length > 0;
    return {
      provider: "fcm", status: failed ? "failed" : "sent", retryable: retryCount > 0,
      error: failed ? `FCM submission failed: ${[...errors].join(", ")}` : undefined,
      // Provider acceptance is not device delivery, interaction or read acknowledgement.
      response: { acceptedTokenIds, invalidTokenIds, terminalTokenIds, retryCount, errorCodes: [...errors] },
    };
  }
}
