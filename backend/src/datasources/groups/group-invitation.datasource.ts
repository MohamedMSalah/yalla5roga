import {enqueueInvitation,claimOutings} from "../../services/whatsapp/invitations.js";
import { Prisma, type PrismaClient } from "@prisma/client";
import { prisma } from "../../config/database.js";
import { toGroupInvitation } from "../../types/groups/group-invitation.types.js";
import {
  persistGroupInvitation,
  persistInvitationDecision,
} from "../../services/notifications/group-notifier.js";
import { ConflictError, ForbiddenError, NotFoundError } from "../../utils/errors.js";
import { enrollGroupMemberInOutings } from "../../services/outings/outing-participants.js";
import { MeetupEventPublisher } from "../../services/meetups/meetup-event-publisher.js";
import { reconcilePendingGroupInvitationsForUser } from "../../services/groups/reconcile-group-invitations.js";
import {
  type InvitationClaimStore,
  type InvitationRecord,
} from "../../services/groups/claim-pending-invitations.js";
import type {
  CreatePendingInvitationInput,
  GroupInvitation,
} from "../../types/groups/group-invitation.types.js";

function isUniqueViolation(error: unknown): boolean {
  return (
    error instanceof Prisma.PrismaClientKnownRequestError &&
    error.code === "P2002"
  );
}

export class PrismaInvitationClaimStore implements InvitationClaimStore {
  constructor(private readonly db: Prisma.TransactionClient) {}

  listPendingByPhone(phone: string): Promise<InvitationRecord[]> {
    return this.db.$queryRaw<InvitationRecord[]>`
      SELECT id, group_id, invited_by_user_id, invited_phone, invitee_user_id AS user_id,
             status, expires_at, created_at, updated_at FROM group_invitations
      WHERE invited_phone = ${phone} AND status = 'pending' AND invitee_user_id IS NULL
      ORDER BY created_at, id
      FOR UPDATE
    `;
  }

  async activate(
    pending: InvitationRecord[],
    userId: string,
    now: Date,
  ): Promise<InvitationRecord[]> {
    // Verified identity links the inbox only. Membership needs explicit acceptance.
    const linked = await this.db.group_invitations.updateManyAndReturn({
      where: { id: { in: pending.map((row) => row.id) }, status: "pending", invitee_user_id: null, expires_at: { gt: now } },
      data: { invitee_user_id: userId },
    });
    for (const invitation of linked)
      await persistGroupInvitation(this.db, invitation);
    return linked.map(toGroupInvitation);
  }
}

export class GroupInvitationDatasource {
  constructor(private readonly db: PrismaClient | Prisma.TransactionClient = prisma) {}

  private transaction<T>(work: (tx: Prisma.TransactionClient) => Promise<T>): Promise<T> {
    return "$transaction" in this.db ? this.db.$transaction(work) : work(this.db);
  }

  async findById(id: string): Promise<GroupInvitation | null> {
    const row = await this.db.group_invitations.findUnique({ where: { id } });
    return row && toGroupInvitation(row);
  }

  async findPending(
    groupId: string,
    phone: string,
    now = new Date(),
  ): Promise<GroupInvitation | null> {
    const row = await this.db.group_invitations.findFirst({
      where: {
        group_id: groupId,
        invited_phone: phone,
        status: "pending",
        expires_at: { gt: now },
      },
    });
    return row && toGroupInvitation(row);
  }

  async createPending(
    input: CreatePendingInvitationInput,
    now = new Date(),
  ): Promise<{ invitation: GroupInvitation; created: boolean }> {
    try {
      const invitation = await this.transaction(async (tx) => {
        const rows = await tx.$queryRaw<Array<{ id: string }>>`
          SELECT id FROM groups WHERE id = ${input.group_id}::uuid FOR UPDATE
        `;
        if (!rows.length) throw new NotFoundError("Group");
        const inviter = await tx.group_members.findUnique({
          where: {
            group_id_user_id: { group_id: input.group_id, user_id: input.invited_by_user_id },
            users_ref: { status: "active" },
          },
        });
        if (!inviter) throw new ForbiddenError("Only group members can invite");
        const [recipient] = await tx.$queryRaw<Array<{ status: string }>>`
          SELECT status FROM users WHERE phone=${input.invited_phone} FOR SHARE
        `;
        if (recipient?.status === "deletion_pending") {
          throw new ConflictError("This phone is temporarily unavailable for invites", "INVITATION_RECIPIENT_UNAVAILABLE");
        }
        const expired = await tx.group_invitations.updateManyAndReturn({
          where: { group_id: input.group_id, invited_phone: input.invited_phone, status: "pending", expires_at: { lte: now } },
          data: { status: "expired", resolved_at: now },
        });
        for (const row of expired) await persistInvitationDecision(tx, row);
        const saved = await tx.group_invitations.create({ data: { ...input, status: "pending" } });
        await persistGroupInvitation(tx, saved);
        if(!recipient)await enqueueInvitation(tx,saved.id,"group",saved.invited_phone);
        return toGroupInvitation(saved);
      });
      return { invitation, created: true };
    } catch (error) {
      if (!("$transaction" in this.db) || !isUniqueViolation(error)) throw error;

      const invitation = await this.findPending(
        input.group_id,
        input.invited_phone, now,
      );
      if (!invitation) throw error;
      return { invitation, created: false };
    }
  }

  async revokePending(groupId: string, id: string,
  ): Promise<GroupInvitation | null> {
    return this.transaction(async tx => {
      const [row] = await tx.$queryRaw<Array<{ id: string; created_at: Date }>>`
        SELECT id, created_at FROM group_invitations
        WHERE id = ${id}::uuid AND group_id = ${groupId}::uuid AND status = 'pending'
        FOR UPDATE
      `;
      if (!row) return null;
      const now = new Date();
      const decidedAt = new Date(Math.max(now.getTime(), row.created_at.getTime()));
      const [revoked] = await tx.group_invitations.updateManyAndReturn({
        where: { id, group_id: groupId, status: "pending" },
        data: { status: "revoked", resolved_at: decidedAt, revoked_at: decidedAt },
      });
      if (revoked) await persistInvitationDecision(tx, revoked);
      return revoked ? toGroupInvitation(revoked) : null;
    });
  }

  async accept(
    invitationId: string,
    userId: string,
    now = new Date(),
  ): Promise<GroupInvitation | null> {
    return this.transaction(async (tx) => {
      // Membership writers acquire the group lock before the invitation lock.
      await tx.$queryRaw`SELECT g.id FROM groups g JOIN group_invitations i ON i.group_id=g.id
        WHERE i.id=${invitationId}::uuid FOR UPDATE OF g`;
      // Serialize conflicting decisions before reading status or writing membership.
      await tx.$queryRaw`SELECT id FROM group_invitations WHERE id = ${invitationId}::uuid FOR UPDATE`;
      const invitation = await tx.group_invitations.findUnique({ where: { id: invitationId },
      });
      if (!invitation) return null;
      if (invitation.invitee_user_id !== null && invitation.invitee_user_id !== userId) return null;
      if (invitation.status !== "pending") return toGroupInvitation(invitation);
      const account = await tx.users.findUnique({
        where: { id: userId, status: "active", phone: invitation.invited_phone }, select: { id: true },
      });
      if (!account) throw new ForbiddenError("This invitation's phone does not match an active account");

      if (invitation.expires_at <= now) {
        const expired = await tx.group_invitations.update({
          where: { id: invitationId },
          data: { status: "expired", invitee_user_id: userId, resolved_at: now },
        });
        await persistInvitationDecision(tx, expired);
        return toGroupInvitation(expired);
      }

      // The V2 acceptance trigger verifies the active phone and inserts membership atomically.
      const [updated] = await tx.group_invitations.updateManyAndReturn({
        where: { id: invitationId },
        data: { status: "accepted", invitee_user_id: userId },
      });
      if (updated) {
        await enrollGroupMemberInOutings(tx, updated.group_id, userId);
        await new MeetupEventPublisher().enqueueGroupReadiness(tx, updated.group_id, userId);
        await persistInvitationDecision(tx, updated);
      }
      return updated ? toGroupInvitation(updated) : null;
    });
  }

  async decline(
    invitationId: string,
    userId: string,
    now = new Date(),
  ): Promise<GroupInvitation | null> {
    return this.transaction(async (tx) => {
      // Serialize conflicting decisions before reading status or writing membership.
      await tx.$queryRaw`SELECT id FROM group_invitations WHERE id = ${invitationId}::uuid FOR UPDATE`;
      const invitation = await tx.group_invitations.findUnique({ where: { id: invitationId },
      });
      if (!invitation) return null;
      if (invitation.invitee_user_id !== null && invitation.invitee_user_id !== userId) return null;
      if (invitation.status !== "pending") return toGroupInvitation(invitation);

      const decidedAt = new Date(Math.max(now.getTime(), invitation.created_at.getTime()));
      const [updated] = await tx.group_invitations.updateManyAndReturn({
        where: { id: invitationId, status: "pending" },
        // Link a phone-only invitation to the caller for history; the status
        // stays `declined`, so this never creates or implies membership.
        data: { status: "declined", invitee_user_id: userId, resolved_at: decidedAt, declined_at: decidedAt,
        },
      });
      if (updated) await persistInvitationDecision(tx, updated);
      return updated ? toGroupInvitation(updated) : null;
    });
  }

  async listPendingForUser(userId: string): Promise<GroupInvitation[]> {
    const rows = await this.db.group_invitations.findMany({
      where: {
        invitee_user_id: userId,
        status: "pending",
        expires_at: { gt: new Date() },
      },
      orderBy: { created_at: "desc" },
    });
    return rows.map(toGroupInvitation);
  }

  async claimForVerifiedPhone(
    userId: string,
    phone: string,
    now = new Date(),
  ): Promise<GroupInvitation[]> {
    const claim = () => this.transaction(async (tx) => {
      const users = await tx.$queryRaw<Array<{ id: string }>>`
        SELECT id FROM users WHERE id = ${userId} AND phone = ${phone} AND status = 'active' FOR UPDATE
      `;
      if (users.length === 0) return [];
      await claimOutings(tx, phone, userId, now);
      const { newlyLinked } = await reconcilePendingGroupInvitationsForUser(tx, {
        userId,
        phone,
        now,
        recoverPush: false,
        trigger: "sync",
      });
      return newlyLinked.map(toGroupInvitation);
    });
    try {
      return await claim();
    } catch (error) {
      // A concurrent group deletion can lock the parent before its cascade.
      if (!("$transaction" in this.db) || !(error instanceof Prisma.PrismaClientKnownRequestError) ||
          !(error.code === "P2034" ||
            (error.code === "P2010" && error.meta?.code === "40P01"))) throw error;
      return claim();
    }
  }
}
