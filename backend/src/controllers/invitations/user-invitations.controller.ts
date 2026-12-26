import { prisma } from "../../config/database.js";
import type { NextFunction, Request, Response } from "express";
import { AcceptGroupInvitationUseCase } from "../../usecases/groups/accept-group-invitation.usecase.js";
import { DeclineGroupInvitationUseCase } from "../../usecases/groups/decline-group-invitation.usecase.js";
import { reconcilePendingGroupInvitationsForUser } from "../../services/groups/reconcile-group-invitations.js";
import { tryNormalizePhoneNumber } from "../../services/phone/normalize-phone.js";
import { FirebasePhoneIdentity } from "../../services/phone/phone-identity.js";
import { UnauthorizedError } from "../../utils/errors.js";
import { emitDataChange } from "../../realtime/data-changes.js";
import type { Prisma } from "@prisma/client";
import { entityImageSelect, entityImageUrl } from "../../services/media/entity-image.js";

const invitationSummary = {
  id: true,
  group_id: true,
  invited_phone: true,
  status: true,
  created_at: true,
  groups_ref: { select: { name: true, media_assets_ref: { select: entityImageSelect } } },
  users_via_invited_by_user_id: { select: { name: true } },
} satisfies Prisma.group_invitationsSelect;

function toUserInvitation(raw: Prisma.group_invitationsGetPayload<{ select: typeof invitationSummary }>) {
  return {
    invitation_id: raw.id,
    group_id: raw.group_id,
    group_name: raw.groups_ref.name,
    group_image: entityImageUrl(raw.groups_ref.media_assets_ref) ?? "",
    invited_phone: raw.invited_phone,
    status: raw.status,
    created_at: raw.created_at.toISOString(),
    inviter_name: raw.users_via_invited_by_user_id.name,
  };
}

export class UserInvitationsController {
  constructor(
    private readonly acceptInvitation = new AcceptGroupInvitationUseCase(),
    private readonly declineInvitation = new DeclineGroupInvitationUseCase(),
  ) {}

  list = async (req: Request, res: Response, next: NextFunction) => {
    try {
      const userId = req.user?.uid;
      if (!userId) throw new UnauthorizedError();

      const verifiedPhone = await new FirebasePhoneIdentity().verifiedPhone(userId);
      const phone = verifiedPhone ? tryNormalizePhoneNumber(verifiedPhone) : null;
      if (phone) {
        await prisma.$transaction((tx) =>
          reconcilePendingGroupInvitationsForUser(tx, {
            userId,
            phone,
            recoverPush: false,
            trigger: "list",
          }),
        );
      }

      const rows = await prisma.group_invitations.findMany({
        where: {
          OR: [
            { invitee_user_id: userId },
            ...(phone
              ? [{ invitee_user_id: null, status: "pending" as const, invited_phone: phone, expires_at: { gt: new Date() } }]
              : []),
          ],
        },
        orderBy: [{ created_at: "desc" }, { id: "desc" }],
        select: invitationSummary,
      });

      res.json({
        success: true,
        data: rows.map(toUserInvitation),
      });
    } catch (error) {
      next(error);
    }
  };

  accept = async (req: Request, res: Response, next: NextFunction) => {
    try {
      const userId = req.user?.uid;
      if (!userId) throw new UnauthorizedError();

      const invitationId = req.params.invitationId as string;

      // Get the user's phone for phone-match authorization
      const phone = await new FirebasePhoneIdentity().verifiedPhone(userId);

      const result = await this.acceptInvitation.execute({
        invitationId,
        userId,
        userPhone: phone,
      });

      // Emit inbox invalidation so the notification disappears
      emitDataChange({ kind: "inbox" }, [userId]);

      res.json({
        success: true,
        data: {
          invitation_id: result.invitationId,
          group_id: result.groupId,
          status: result.status,
        },
      });
    } catch (error) {
      next(error);
    }
  };

  decline = async (req: Request, res: Response, next: NextFunction) => {
    try {
      const userId = req.user?.uid;
      if (!userId) throw new UnauthorizedError();

      const invitationId = req.params.invitationId as string;

      // Get the user's phone for phone-match authorization
      const phone = await new FirebasePhoneIdentity().verifiedPhone(userId);

      const result = await this.declineInvitation.execute({
        invitationId,
        userId,
        userPhone: phone,
      });

      // Emit inbox invalidation
      emitDataChange({ kind: "inbox" }, [userId]);

      res.json({
        success: true,
        data: {
          invitation_id: result.invitationId,
          group_id: result.groupId,
          status: result.status,
        },
      });
    } catch (error) {
      next(error);
    }
  };
}
