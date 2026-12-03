import type { Prisma, PrismaClient } from "@prisma/client";
import type { GroupMember } from "../../types/groups/group.types.js";
import { ForbiddenError, NotFoundError } from "../../utils/errors.js";
import { enrollGroupMemberInOutings } from "../../services/outings/outing-participants.js";
import { MeetupEventPublisher } from "../../services/meetups/meetup-event-publisher.js";

type MembershipDb = PrismaClient | Prisma.TransactionClient;

/**
 * Adds a verified invitee as a member. The group owner is created separately
 * and is never assigned through an invitation.
 */
export async function addInvitedGroupMember(
  db: MembershipDb,
  groupId: string,
  userId: string,
  callerId?: string,
): Promise<{ member: GroupMember; created: boolean }> {
  const add = async (tx: Prisma.TransactionClient): Promise<{ member: GroupMember; created: boolean }> => {
    const [group] = await tx.$queryRaw<Array<{ owner_id: string }>>`
      SELECT owner_id FROM groups WHERE id = ${groupId}::uuid FOR UPDATE
    `;
    if (!group) throw new NotFoundError("Group");
    if (callerId && !await tx.group_members.findUnique({
      where: { group_id_user_id: { group_id: groupId, user_id: callerId }, users_ref: { status: "active" } },
    })) throw new ForbiddenError("Only group members can invite");
    const where = { group_id_user_id: { group_id: groupId, user_id: userId } };
    const { count } = await tx.group_members.createMany({
      data: { group_id: groupId, user_id: userId }, skipDuplicates: true,
    });
    const member = await tx.group_members.findUniqueOrThrow({ where });
    if (count) {
      await enrollGroupMemberInOutings(tx, groupId, userId);
      await new MeetupEventPublisher().enqueueGroupReadiness(tx, groupId, userId);
    }
    return { member: { ...member, role: group.owner_id === userId ? "owner" : "member" }, created: count === 1 };
  };
  return "$transaction" in db ? db.$transaction(add) : add(db);
}
