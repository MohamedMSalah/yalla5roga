import type { group_members, groups, group_invitations_status } from "@prisma/client";

export type GroupActivityItem = {
  outing_id: string;
  outing_title: string;
  unread_messages_count: number;
  latest_unread_message_id: string | null;
  unseen_outing: boolean;
  outing_expires_at: string | null;
  unseen_voting_round: number | null;
  voting_expires_at: string | null;
};

export type GroupActivity = {
  unread_messages_count: number;
  unseen_outings_count: number;
  unseen_voting_sessions_count: number;
  activity_items: GroupActivityItem[];
};

/** Persisted group row plus list/detail stats for API responses. */
export type Group = Pick<groups, "id" | "name" | "created_at" | "updated_at"> & {
  /** Compatibility name for the current V2 owner. */
  created_by: string;
  bio: string;
  image_url: string;
  /** Accepted members in `group_members` (creator included from create). */
  member_count?: number;
  /** Caller's role when listed via `/cuser` or similar scoped queries. */
  my_role?: GroupRole;
} & Partial<GroupActivity>;

export type GroupMember = group_members & { role: GroupRole };
export type GroupRole = "owner" | "member";

/** Membership row enriched with profile fields for list/UI cards. */
export type GroupMemberView = GroupMember & {
  name: string;
  phone: string | null;
  image_url: string | null;
};

export type PendingGroupMemberView = {
  invitation_id: string;
  phone: string;
  status: "pending";
};

export type GroupRoster = {
  members: GroupMemberView[];
  pendingMembers: PendingGroupMemberView[];
  invitationHistory?: Array<{
    invitation_id: string;
    invited_phone: string;
    invitee_name: string | null;
    inviter_name: string;
    status: group_invitations_status;
    created_at: Date;
  }>;
};

export type CreateGroupInput = {
  name: string;
  bio?: string;
  /** Omit or pass an empty value to use the default cover. */
  image_url?: string;
  created_by: string;
};

export type UpdateGroupInput = {
  name?: string;
  bio?: string;
  image_url?: string;
};

export type AddGroupMemberInput = {
  group_id: string;
  user_id: string;
  role?: GroupRole;
};

export type AddGroupMemberByPhoneInput = {
  group_id: string;
  phoneNumber: string;
  role?: GroupRole;
};
