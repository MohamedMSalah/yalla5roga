import type { Prisma } from "@prisma/client";
import { createHash } from "node:crypto";
import type { z } from "zod";
import { getChatIo } from "../../realtime/chat-emitter.js";
import type { NotificationChannelSender, ChannelSendInput, ChannelSendResult } from "../notifications/channels/notification-channel.js";
import { persistNotifications } from "../notifications/persist-notification.js";
import { meetupChange, SmartMeetupRealtimeService } from "./smart-meetup-realtime.service.js";

export class MeetupEventPublisher implements NotificationChannelSender {
  readonly channel = "realtime";
  constructor(private readonly realtime = new SmartMeetupRealtimeService()) {}

  async enqueuePreferencesChanged(tx: Prisma.TransactionClient, sessionId: string, inputVersion: number) {
    await this.enqueue(tx, { sessionId, inputVersion, changeType: "PREFERENCES_CHANGED" });
  }

  async enqueueGroupReadiness(tx: Prisma.TransactionClient, groupId: string, joinedUserId?: string) {
    const scope = { group_id: groupId, status: "active", expires_at: { gt: new Date() } } satisfies Prisma.meetup_sessionsWhereInput;
    if (joinedUserId) {
      // V2 already invalidates outing participation and returning registered participants.
      await tx.meetup_sessions.updateMany({ where: {
        ...scope, outing_id: null, input_fingerprint: { not: null },
        meetup_participants_via_meetup_session_id: { none: { user_id: joinedUserId } },
      }, data: { input_version: { increment: 1 }, input_fingerprint: null } });
    }
    const rows = await tx.meetup_sessions.findMany({ where: scope,
      select: { id: true, input_version: true } });
    for (const row of rows) await this.enqueue(tx, { sessionId: row.id, inputVersion: row.input_version, changeType: "READINESS_CHANGED" });
  }

  async enqueue(
    tx: Prisma.TransactionClient,
    event: z.infer<typeof meetupChange>,
    notifyResults?: { requester: string; expiresAt: Date },
  ) {
    const { sessionId, inputVersion, changeType } = event;
    const closed = changeType === "SESSION_EXPIRED" || changeType === "SESSION_UPDATED";
    const targets = await tx.$queryRaw<Array<{ id: string; expires_at: Date; group_id: string | null }>>`
      SELECT u.id,s.expires_at,s.group_id FROM meetup_sessions s
      JOIN users u ON u.id=s.created_by_user_id OR EXISTS (
        SELECT FROM group_members m WHERE m.group_id=s.group_id AND m.user_id=u.id)
      WHERE s.id=${sessionId}::uuid AND (${closed} OR (s.status='active' AND s.expires_at>statement_timestamp()))
        AND v2_session_access(s.id,u.id)
    `;
    const now = new Date();
    const attempt = "calculationAttempt" in event ? event.calculationAttempt : 0;
    if (targets.length) await tx.notification_events.createMany({
      data: targets.map(({ id, expires_at }) => ({
        event_key: `smart-meetup:${sessionId}:${inputVersion}:${changeType}:${attempt}:${createHash("sha256").update(id).digest("hex")}`,
        event_type: "smart_meetup_changed", channel: "realtime", recipient_user_id: id,
        status: "pending", next_attempt_at: now, expires_at: closed ? new Date(now.getTime() + 15 * 60_000) : expires_at,
        payload: event,
      })),
      skipDuplicates: true,
    });
    const groupId = targets[0]?.group_id;
    if (changeType === "SESSION_UPDATED") {
      const session = await tx.meetup_sessions.findUnique({ where: { id: sessionId }, select: { status: true, created_by_user_id: true } });
      if (session?.status === "cancelled") await persistNotifications(tx, {
        recipients: targets.map(target => target.id).filter(id => id !== session.created_by_user_id),
        eventKey: `smart_meetup_cancelled:${sessionId}:${inputVersion}`, eventType: "smart_meetup_changed",
        displayType: "smart_meetup_cancelled", type: "smart_meetup", groupId,
        title: "Smart Meetup cancelled", body: "Your Smart Meetup session was cancelled.",
        data: { sessionId, inputVersion: String(inputVersion) },
      });
    }
    if (notifyResults && changeType === "CALCULATION_COMPLETED") {
      await persistNotifications(tx, {
        recipients: targets.map(t => t.id),
        eventKey: `smart_meetup_results:${sessionId}:${inputVersion}:${attempt}`,
        eventType: "smart_meetup_changed",
        displayType: "smart_meetup_results",
        type: "smart_meetup",
        title: "Smart Meetup",
        body: "New meetup results are ready.",
        groupId,
        expiresAt: notifyResults.expiresAt,
        data: {
          sessionId, inputVersion: String(inputVersion), calculationAttempt: String(attempt),
          expiresAt: notifyResults.expiresAt.toISOString(),
        },
      });
    }
  }

  async send({ payload, recipientUserId }: ChannelSendInput): Promise<ChannelSendResult> {
    const provider = "socket.io";
    const parsed = meetupChange.safeParse(payload);
    if (!parsed.success) return { provider, status: "failed", error: "Invalid Meetup event metadata", retryable: false };
    const io = getChatIo();
    if (!io) return { provider, status: "failed", error: "Shared socket is unavailable" };
    await this.realtime.deliver(io, parsed.data, recipientUserId ?? undefined);
    return { provider, status: "sent" };
  }
}
