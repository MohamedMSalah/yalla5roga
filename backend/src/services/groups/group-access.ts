import { measure } from "../../monitoring/context.js";
import type { IGroupRepository } from "../../repositories/groups/i-group.repository.js";
import { ForbiddenError, NotFoundError } from "../../utils/errors.js";

export async function assertGroupMember(
  groups: IGroupRepository,
  groupId: string,
  callerUid: string,
) {
  return measure("authorizationMs", async () => {
    const membership = await groups.findMember(groupId, callerUid);
    if (!membership) {
      if (!(await groups.findById(groupId))) throw new NotFoundError("Group");
      throw new ForbiddenError("Only group members can access this group");
    }
    return membership;
  });
}

/**
 * Requires the caller to match the V2 group owner and have active membership.
 * Used for group update/delete and direct add/remove member.
 */
export async function assertGroupOwner(
  groups: IGroupRepository,
  groupId: string,
  callerUid: string,
): Promise<void> {
  const group = await groups.findById(groupId);
  if (!group) throw new NotFoundError("Group");

  const membership = await groups.findMember(groupId, callerUid);
  if (!membership || membership.role !== "owner") {
    throw new ForbiddenError("Only the group owner can perform this action");
  }
}
