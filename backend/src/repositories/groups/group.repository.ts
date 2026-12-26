import { GroupDatasource } from "../../datasources/groups/group.datasource.js";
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
import type { IGroupRepository } from "./i-group.repository.js";

export class GroupRepository implements IGroupRepository {
  constructor(private readonly datasource = new GroupDatasource()) {}

  findById(id: string): Promise<Group | null> {
    return this.datasource.findById(id);
  }

  findMany(): Promise<Group[]> {
    return this.datasource.findMany();
  }

  findByUserId(userId: string, ids?: string[]): Promise<Group[]> {
    return this.datasource.findByUserId(userId, ids);
  }

  create(data: CreateGroupInput): Promise<Group> {
    return this.datasource.create(data);
  }

  createWithInvitations(data: CreateGroupInput): Promise<CreateGroupWithInvitationsResult> {
    return this.datasource.createWithInvitations(data);
  }

  update(id: string, data: UpdateGroupInput, callerUid: string): Promise<Group> {
    return this.datasource.update(id, data, callerUid);
  }

  delete(id: string, callerUid: string): Promise<Group> {
    return this.datasource.delete(id, callerUid);
  }

  addMember(data: AddGroupMemberInput, callerUid: string): Promise<GroupMember> {
    return this.datasource.addMember(data, callerUid);
  }

  addInvitedMember(
    groupId: string,
    userId: string,
    callerId?: string,
  ): Promise<{ member: GroupMember; created: boolean }> {
    return this.datasource.addInvitedMember(groupId, userId, callerId);
  }

  findMember(groupId: string, userId: string): Promise<GroupMember | null> {
    return this.datasource.findMember(groupId, userId);
  }

  removeMember(groupId: string, userId: string, callerId: string): Promise<GroupMember> {
    return this.datasource.removeMember(groupId, userId, callerId);
  }

  listRoster(groupId: string, callerUid?: string): Promise<GroupRoster> {
    return this.datasource.listRoster(groupId, callerUid);
  }

  listMembers(groupId: string): Promise<GroupMemberView[]> {
    return this.datasource.listMembers(groupId);
  }
}
