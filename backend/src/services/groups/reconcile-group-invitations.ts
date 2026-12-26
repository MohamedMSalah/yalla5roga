import type { Prisma, group_invitations } from "@prisma/client";
import {
  persistGroupInvitation,
  persistInvitationDecision,
} from "../notifications/group-notifier.js";
import { notificationData } from "../../types/notifications/notification.types.js";

const NEW_DEVICE_PUSH_COOLDOWN_MS = 5 * 60_000;

export type ReconciliationTrigger =
  | "signup"
  | "login"
  | "sync"
  | "list"
  | "new_device_token"
  | "token_refresh"
  | "reactivation";

export type ReconciliationResult = {
  newlyLinked: group_invitations[];
  activePending: group_invitations[];
  requeuedPushEventIds: string[];
};

function readTokenIds(response: Prisma.JsonValue | null, key: string): string[] {
  const obj = notificationData(response);
  const val = obj[key];
  return Array.isArray(val)
    ? val.filter((item): item is string => typeof item === "string")
    : [];
}

/**
 * Authoritative, idempotent pending group invitation reconciliation.
 * - Verifies caller is active with matching canonical phone (never trusts client input).
 * - Expires stale pending invitations belonging to this phone/user.
 * - Links unlinked valid pending invitations (invitee_user_id IS NULL) to this userId.
 *   Never reassigns an invitation already owned by another userId (recycled-phone safety).
 * - Ensures persistent inbox/outbox notification rows exist for ALL active pending invites.
 * - When `recoverPush` is true, requeues push outbox delivery only when justified:
 *   prior skip for `no_device_tokens` (signup-before-FCM race), failed/dead event, or
 *   new/reactivated device token with cooldown respected and at least one undelivered token.
 */
export async function reconcilePendingGroupInvitationsForUser(
  tx: Prisma.TransactionClient,
  input: {
    userId: string;
    phone: string;
    now?: Date;
    recoverPush?: boolean;
    trigger?: ReconciliationTrigger;
  },
): Promise<ReconciliationResult> {
  const now = input.now ?? new Date();
  const trigger = input.trigger ?? "sync";

  // 1. Lock the active user row so concurrent signup/login/token calls serialize safely.
  const locked = await tx.$queryRaw<Array<{ id: string }>>`
    SELECT id FROM users
    WHERE id = ${input.userId} AND phone = ${input.phone} AND status = 'active'
    FOR UPDATE
  `;
  if (locked.length === 0) {
    return { newlyLinked: [], activePending: [], requeuedPushEventIds: [] };
  }

  // 2. Expire stale pending invitations for this phone or user.
  const expired = await tx.group_invitations.updateManyAndReturn({
    where: {
      status: "pending",
      expires_at: { lte: now },
      OR: [
        { invitee_user_id: input.userId, invited_phone: input.phone },
        { invitee_user_id: null, invited_phone: input.phone },
      ],
    },
    data: { status: "expired", resolved_at: now },
  });
  for (const row of expired) {
    await persistInvitationDecision(tx, row);
  }

  // 3. Link unlinked live pending invitations for this verified phone (FOR UPDATE).
  const unlinked = await tx.$queryRaw<Array<{ id: string }>>`
    SELECT id FROM group_invitations
    WHERE invited_phone = ${input.phone}
      AND status = 'pending'
      AND invitee_user_id IS NULL
      AND expires_at > ${now}
    ORDER BY created_at, id
    FOR UPDATE
  `;

  const newlyLinked = unlinked.length
    ? await tx.group_invitations.updateManyAndReturn({
        where: {
          id: { in: unlinked.map((row) => row.id) },
          status: "pending",
          invitee_user_id: null,
          expires_at: { gt: now },
        },
        data: { invitee_user_id: input.userId },
      })
    : [];

  // 4. Load ALL live pending invitations owned by this user + phone (newly + previously linked).
  const activePending = await tx.group_invitations.findMany({
    where: {
      invitee_user_id: input.userId,
      invited_phone: input.phone,
      status: "pending",
      expires_at: { gt: now },
    },
    orderBy: [{ created_at: "asc" }, { id: "asc" }],
  });

  // 5. Ensure persistent in-app notification & push outbox rows exist (idempotent).
  for (const invitation of activePending) {
    await persistGroupInvitation(tx, invitation);
  }

  // 6. Optional push recovery for signup-before-FCM race, failed delivery, or new device.
  const requeuedPushEventIds: string[] = [];
  if (input.recoverPush && activePending.length > 0) {
    const activeTokens = await tx.user_fcm_tokens.findMany({
      where: { user_id: input.userId, invalidated_at: null },
      select: { id: true },
    });
    if (activeTokens.length > 0) {
      const activeTokenIds = activeTokens.map((t) => t.id);
      for (const invitation of activePending) {
        const inboxKey = `group_invite:${invitation.id}:${input.userId}`;
        const outboxKey = `outbox:${inboxKey}`;
        const inbox = await tx.notifications.findUnique({
          where: { event_key: inboxKey },
          select: { read_at: true, action_required: true },
        });
        if (!inbox || inbox.read_at !== null || !inbox.action_required) continue;

        const event = await tx.notification_events.findUnique({
          where: { event_key: outboxKey },
          select: {
            id: true,
            status: true,
            sent_at: true,
            updated_at: true,
            attempts: true,
          },
        });
        if (!event || event.status === "pending" || event.status === "processing") {
          continue;
        }

        const logs = await tx.notification_delivery_logs.findMany({
          where: { event_id: event.id, provider: "fcm" },
          orderBy: { created_at: "desc" },
          take: 20,
          select: { response: true },
        });
        const handledTokenIds = new Set(
          logs.flatMap((log) => [
            ...readTokenIds(log.response, "acceptedTokenIds"),
            ...readTokenIds(log.response, "deliveredTokenIds"),
            ...readTokenIds(log.response, "terminalTokenIds"),
          ]),
        );
        const hasUndeliveredToken = activeTokenIds.some(
          (id) => !handledTokenIds.has(id),
        );
        if (!hasUndeliveredToken) continue;

        const skippedForNoTokens = logs.some((log) => {
          const resp = notificationData(log.response);
          return resp.skipped === true && resp.reason === "no_device_tokens";
        });
        const lastAttemptMs = (event.sent_at ?? event.updated_at).getTime();
        const cooldownElapsed =
          now.getTime() - lastAttemptMs >= NEW_DEVICE_PUSH_COOLDOWN_MS;

        const shouldRequeue =
          skippedForNoTokens ||
          event.status === "failed" ||
          event.status === "dead" ||
          ((trigger === "new_device_token" || trigger === "reactivation") &&
            cooldownElapsed);

        if (!shouldRequeue) continue;

        const updated = await tx.notification_events.updateMany({
          where: {
            id: event.id,
            status: { in: ["sent", "failed", "dead"] },
          },
          data: {
            status: "pending",
            attempts: 0,
            next_attempt_at: now,
            lease_token: null,
            lease_expires_at: null,
            last_error: null,
          },
        });
        if (updated.count > 0) {
          requeuedPushEventIds.push(event.id);
        }
      }
    }
  }

  return { newlyLinked, activePending, requeuedPushEventIds };
}
