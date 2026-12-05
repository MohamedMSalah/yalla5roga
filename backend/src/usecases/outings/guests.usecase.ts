import { prisma } from "../../config/database.js";
import type { IOutingRepository } from "../../repositories/outings/i-outing.repository.js";
import { OutingRepository } from "../../repositories/outings/outing.repository.js";
import { persistNotificationControl } from "../../services/notifications/persist-notification.js";
import { notifyOutingParticipants } from "../../services/notifications/outing-notifier.js";
import { assertIsOutingCreator } from "../../services/outings/outing-access.js";
import { guestView, lockOuting, outingRelations, outingView } from "../../services/outings/outing-v2.js";
import { persistOutingTransition } from "../../services/notifications/outing-events.js";
import type { OutingGuest } from "../../types/outings/outing.types.js";
import {
  ConflictError,
  ForbiddenError,
  NotFoundError,
  ValidationError,
} from "../../utils/errors.js";

export class ListGuestsUseCase {
  constructor(
    private readonly outings: IOutingRepository = new OutingRepository(),
  ) {}

  async execute(outingId: string): Promise<OutingGuest[]> {
    const outing = await this.outings.findById(outingId);
    if (!outing) throw new NotFoundError("Outing");
    return this.outings.listGuests(outingId);
  }
}

/** Owner invites a registered user — creates pending invitation (not yet a Member). */
export class AddGuestUseCase {
  constructor(
    private readonly outings: IOutingRepository = new OutingRepository(),
  ) {}

  async execute(
    outingId: string,
    callerUid: string,
    userId: string,
  ): Promise<OutingGuest> {
    if (!userId) throw new ValidationError("user_id is required");
    const outing = await this.outings.findById(outingId);
    if (!outing) throw new NotFoundError("Outing");
    assertIsOutingCreator(outing, callerUid);

    if (userId === outing.created_by) {
      throw new ValidationError("Owner is already a member of this outing");
    }

    const guest = await this.outings.addGuest({
      outing_id: outingId,
      user_id: userId,
      status: "pending",
    });

    return guest;
  }
}

export class AcceptOutingInvitationUseCase {
  constructor(
    private readonly outings: IOutingRepository = new OutingRepository(),
  ) {}

  async execute(outingId: string, userId: string): Promise<OutingGuest> {
    const outing = await this.outings.findById(outingId);
    if (!outing) throw new NotFoundError("Outing");

    const accepted = await resolveOutingInvitation(outingId, userId, "accepted",
    );

    return accepted;
  }
}

export class DeclineOutingInvitationUseCase {
  constructor(
    private readonly outings: IOutingRepository = new OutingRepository(),
  ) {}

  async execute(outingId: string, userId: string): Promise<OutingGuest> {
    const outing = await this.outings.findById(outingId);
    if (!outing) throw new NotFoundError("Outing");

    return resolveOutingInvitation(outingId, userId, "declined");
  }
}

async function resolveOutingInvitation(
  outingId: string,
  userId: string,
  status: "accepted" | "declined",
): Promise<OutingGuest> {
  const key = { outing_id: outingId, user_id: userId };
  return prisma.$transaction(async (tx) => {
    const outing = await lockOuting(tx, outingId);
    if (!outing) throw new NotFoundError("Outing");
    const where = { outing_id_user_id: key, participation_source: "explicit_invitation" as const };
    const existing = await tx.outing_participants.findUnique({ where });
    if (!existing) throw new NotFoundError("Invitation");
    if (existing.status === status) return guestView(existing);
    const now = new Date();
    if (outing.status === "past" || outing.status === "cancelled") {
      throw new ConflictError("Invitation is no longer available");
    }
    const [updated] = await tx.outing_participants.updateManyAndReturn({
    where: { ...key, participation_source: "explicit_invitation", status: "pending", expires_at: { gt: now } },
    data: { status, accepted_at: status === "accepted" ? now : null },
  });
  if (updated) {
      if (status === "declined" && outing.type === "special_event" && !outing.group_id &&
          (outing.status === "voting" || outing.status === "confirmed") &&
          await tx.outing_participants.count({ where: { outing_id: outingId, participation_source: "explicit_invitation",
            status: { in: ["pending","accepted"] },
          } }) === 0) {
        await tx.outing_voting_rounds.updateMany({
          where: { outing_id: outingId, status: "active" }, data: { status: "cancelled", closed_at: now, close_reason: "cancelled" },
        });
        const cancelled = outingView(await tx.outings.update({
          where: { id: outingId }, data: { status: "cancelled", cancelled_at: now }, include: outingRelations,
        }));
        await persistOutingTransition(tx, outing, cancelled);
      }
      const displayType = status === "accepted" ? "outing_invite_accepted" : "outing_invite_declined";
      await notifyOutingParticipants({
        outing,
        type: "invitation",
        eventType: "outing_invite",
        displayType,
        body: `A member ${status} the invitation to "${outing.title}".`,
        eventKey: `${displayType}:${outingId}:${userId}`,
        userIds: [outing.created_by],
      }, tx);
      await tx.notifications.updateMany({
        where: {
          user_id: userId,
          outing_id: outingId,
          type: "invitation",
          action_required: true,
        },
        data: { read_at: now, action_required: false },
      });
      await persistNotificationControl(tx, {
        recipients: [userId],
        outingId,
        type: "invitation_resolved",
        eventKey: `outing_invitation_resolved:${outingId}:${userId}:${guestView(updated).invited_at.toISOString()}`,
      });
      return guestView(updated);
    }
  throw new ConflictError("Invitation is no longer available");
  });
}

export class RemoveGuestUseCase {
  constructor(
    private readonly outings: IOutingRepository = new OutingRepository(),
  ) {}

  async execute(
    outingId: string,
    callerUid: string,
    userId: string,
  ): Promise<OutingGuest> {
    const outing = await this.outings.findById(outingId);
    if (!outing) throw new NotFoundError("Outing");

    if (callerUid === userId && outing.created_by !== callerUid) {
      throw new ForbiddenError("Members cannot leave an outing");
    }

    assertIsOutingCreator(outing, callerUid);
    return this.outings.removeGuest(outingId, userId);
  }
}
