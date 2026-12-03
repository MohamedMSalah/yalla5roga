import type { group_invitations } from "@prisma/client";

export type GroupInvitation = Omit<group_invitations, "invitee_user_id" | "resolved_at"> & { user_id: string | null };

export function toGroupInvitation({ invitee_user_id, resolved_at: _resolved, ...invitation }: group_invitations): GroupInvitation {
  return { ...invitation, user_id: invitee_user_id };
}

export type CreatePendingInvitationInput = {
  group_id: string;
  invited_by_user_id: string;
  invited_phone: string;
  expires_at: Date;
};
