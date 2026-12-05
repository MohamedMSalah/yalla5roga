import { getNotificationConfig } from "../../config/notifications.js";
import { NotificationEventRepository } from "../../repositories/notifications/notification-event.repository.js";
import type { INotificationEventRepository } from "../../repositories/notifications/i-notification-event.repository.js";
import type { NotificationEvent } from "../../types/notifications/notification-event.types.js";
import type { NotificationChannelSender } from "./channels/notification-channel.js";
import { PushChannel } from "./channels/push.channel.js";
import { WhatsAppChannel } from "./channels/whatsapp.channel.js";
import { notificationTarget, pushNotificationType } from "./notification-target.js";
import { isDeletedAccount } from "../users/account-deletion-access.js";
import { MeetupEventPublisher } from "../meetups/meetup-event-publisher.js";
import { notificationData } from "../../types/notifications/notification.types.js";

function backoffMs(attempt: number): number {
  // 10s, 30s, 90s, 270s, ... capped at 15 minutes
  const base = 10_000 * Math.pow(3, Math.max(0, attempt - 1));
  return Math.min(base, 15 * 60 * 1000);
}

export class NotificationDispatcher {
  constructor(
    private readonly events: INotificationEventRepository = new NotificationEventRepository(),
    private readonly channels: NotificationChannelSender[] = [
      new WhatsAppChannel(),
      new PushChannel(),
      new MeetupEventPublisher(),
    ],
    private readonly config = getNotificationConfig(),
  ) {}

  async processBatch(now = new Date()): Promise<number> {
    const claimed = await this.events.claimDue(
      this.config.worker.batchSize,
      now,
    );

    for (const event of claimed) {
      await this.processOne(event, now);
    }

    return claimed.length;
  }

  private async processOne(
    event: NotificationEvent,
    now: Date): Promise<void> {
    if (!event.lease_token) return;
    if (!event.recipient_user_id || isDeletedAccount(event.recipient_user_id)) {
      await this.fail(event, event.lease_token, "Recipient unavailable", now, true);
      return;
    }
    const channel = this.channels.find((item) => item.channel === event.channel,
    );
    if (!channel) {
      await this.fail(
        event,
        event.lease_token,
        `No sender registered for channel ${event.channel}`,
        now,
        true,
      );
      return;
    }

    const payload = notificationData(event.payload);
    const inboxEventKey = event.event_key?.startsWith("outbox:")
      ? event.event_key.slice("outbox:".length)
      : null;
    const target = notificationTarget(inboxEventKey, event.event_type);
    const type = pushNotificationType(event.event_type, target.type);
    let result;
    try {
      result = await channel.send({
      eventId: event.id,
      channel: event.channel,
      recipientPhone: event.recipient_phone,
      recipientUserId: event.recipient_user_id,
      payload: event.channel === "push" ? {
        ...target,
                ...payload,
        groupId: event.group_id ?? payload.groupId,
        outingId: event.outing_id ?? payload.outingId,
                invitationId:
                  event.group_invitation_id ?? payload.invitationId,
                eventId: event.id,
                notificationType: type,
                type,
                createdAt: event.created_at.toISOString(),
                actionType: "open",
              } : payload,
      inboxEventKey,
      expiresAt: event.expires_at ?? undefined,
    });
    } catch (error) {
      result = {
        provider: event.channel === "realtime" ? "socket.io" : event.channel === "push" ? "fcm" : "whatsapp",
        status: "failed" as const,
        error: event.channel === "whatsapp" && error instanceof Error ? error.message : "Notification dispatch failed",
      };
    }

    if (event.channel !== "realtime") {
      await this.events.addDeliveryLog({
        eventId: event.id,
        provider: result.provider,
        providerMessageId: result.providerMessageId,
        status: result.status,
        response: result.response ?? (result.error ? { error: result.error } : undefined),
      });
    }

    if (result.status === "sent") {
      await this.events.markSent(event.id, now, event.lease_token);
      return;
    }

    await this.fail(
      event,
      event.lease_token,
      result.error ?? "Channel send failed",
      now,
      result.retryable === false,
    );
  }

  private async fail(
    event: NotificationEvent,
    leaseToken: string,
    error: string,
    now: Date,
    forceDead: boolean,
  ): Promise<void> {
    const nextAttempts = event.attempts;
    const dead =
      forceDead || nextAttempts >= event.max_attempts;
    const nextAttemptAt = new Date(
      Math.max(now.getTime(), Date.now()) + backoffMs(nextAttempts),
    );

    await this.events.markAttemptFailed(
      event.id,
      error,
      nextAttemptAt,
      dead, leaseToken);
  }
}
