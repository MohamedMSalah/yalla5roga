import type {
  AddGroupMemberInput,
  CreateGroupInput,
  CreateGroupWithInvitationsResult,
  Group,
  GroupMember,
  GroupMemberView,
  GroupRoster,
  UpdateGroupInput,
} from "../../types/groups/group.types.js";

export interface IGroupRepository {
  findById(id: string): Promise<Group | null>;
  findMany(): Promise<Group[]>;
  findByUserId(userId: string, ids?: string[]): Promise<Group[]>;
  create(data: CreateGroupInput): Promise<Group>;
  createWithInvitations?(data: CreateGroupInput): Promise<CreateGroupWithInvitationsResult>;
  update(id: string, data: UpdateGroupInput, callerUid: string): Promise<Group>;
  delete(id: string, callerUid: string): Promise<Group>;
  addMember(data: AddGroupMemberInput, callerUid: string): Promise<GroupMember>;
  addInvitedMember(
    groupId: string,
    userId: string,
    callerId?: string,
  ): Promise<{ member: GroupMember; created: boolean }>;
  findMember(groupId: string, userId: string): Promise<GroupMember | null>;
  removeMember(groupId: string, userId: string, callerId: string): Promise<GroupMember>;
  listRoster(groupId: string, callerUid?: string): Promise<GroupRoster>;
  listMembers(groupId: string): Promise<GroupMemberView[]>;
}
