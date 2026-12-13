import { emptyGroupActivity, readGroupActivity } from "./group-activity.datasource.js";
import type { group_members, Prisma, PrismaClient } from "@prisma/client";
import { prisma } from "../../config/database.js";
import { persistNotifications } from "../../services/notifications/persist-notification.js";
import { entityImageSelect, entityImageUrl, resolveEntityImageId } from "../../services/media/entity-image.js";
import { enrollGroupMemberInOutings } from "../../services/outings/outing-participants.js";
import { MeetupEventPublisher } from "../../services/meetups/meetup-event-publisher.js";
import { addInvitedGroupMember } from "./group-membership.js";
import { ConflictError, ForbiddenError, NotFoundError,
} from "../../utils/errors.js";
import type {
  AddGroupMemberInput,
  CreateGroupInput,
  Group,
  GroupMember,
  GroupMemberView,
  GroupRoster,
  UpdateGroupInput,
} from "../../types/groups/group.types.js";

const activeMember = { users_ref: { status: "active" } } satisfies Prisma.group_membersWhereInput;
const groupWithCount = {
  media_assets_ref: { select: entityImageSelect },
  _count: { select: { group_members_via_group_id: { where: activeMember } } },
} satisfies Prisma.groupsInclude;

function mapGroup(
  row: Prisma.groupsGetPayload<{ include: typeof groupWithCount }>,
  callerId?: string,
): Group {
  const { _count, media_assets_ref, profile_media_id, owner_id, bio, ...group } = row;
  return {
    ...group,
    bio: bio ?? "",
    image_url: entityImageUrl(media_assets_ref) ?? "",
    created_by: owner_id,
    member_count: _count.group_members_via_group_id,
    ...(callerId && { my_role: callerId === owner_id ? "owner" : "member" }),
  };
}

function mapMember(member: group_members, ownerId: string): GroupMember {
  return { ...member, role: member.user_id === ownerId ? "owner" : "member" };
}

async function lockGroup(tx: Prisma.TransactionClient, id: string) {
  const [group] = await tx.$queryRaw<Array<{ owner_id: string; profile_media_id: string | null }>>`
    SELECT owner_id, profile_media_id FROM groups WHERE id = ${id}::uuid FOR UPDATE
  `;
  if (!group) throw new NotFoundError("Group");
  return group;
}

export class GroupDatasource {
  constructor(private readonly db: PrismaClient | Prisma.TransactionClient = prisma,
  ) {}
  findById(id: string): Promise<Group | null> {
    return this.db.groups
      .findUnique({
        where: { id },
        include: groupWithCount,
      })
      .then((row) => (row ? mapGroup(row) : null));
  }

  findMany(): Promise<Group[]> {
    return this.db.groups
      .findMany({
        orderBy: { created_at: "desc" },
        include: groupWithCount,
      })
      .then((rows) => rows.map((row) => mapGroup(row)));
  }

  async findByUserId(userId: string, ids?: string[]): Promise<Group[]> {
    const rows = await this.db.groups.findMany({
      where: {
        ...(ids && { id: { in: ids } }),
        group_members_via_group_id: { some: { user_id: userId, ...activeMember } },
      },
      orderBy: { updated_at: "desc" },
      include: groupWithCount,
    });
    const activity = await readGroupActivity(this.db, userId, rows.map((row) => row.id));
    return rows.map((row) => ({
      ...mapGroup(row, userId), ...(activity.get(row.id) ?? emptyGroupActivity),
    }));
  }

  create(data: CreateGroupInput): Promise<Group> {
    const { created_by, image_url, name, bio } = data;
    const create = async (tx: Prisma.TransactionClient) => {
      const profile_media_id = await resolveEntityImageId(tx, {
        uid: created_by, purpose: "group", image: image_url ?? null, currentAssetId: null,
      });
      const row = await tx.groups.create({
        data: { name, bio, owner_id: created_by, profile_media_id },
      });
      // The V2 owner-membership foreign key is deferred until commit.
      await tx.group_members.create({ data: { group_id: row.id, user_id: created_by } });
      await persistNotifications(tx, {
        recipients: [created_by],
        eventKey: `group_created:${row.id}`,
        eventType: "group_created",
        type: "group",
        title: row.name,
        body: `You joined ${row.name}.`,
        groupId: row.id,
        push: false,
      });
      return mapGroup(await tx.groups.findUniqueOrThrow({ where: { id: row.id }, include: groupWithCount }));
    };
    return "$transaction" in this.db
      ? this.db.$transaction(create)
      : create(this.db);
  }

  update(id: string, { image_url, ...data }: UpdateGroupInput, callerUid: string): Promise<Group> {
    const update = async (tx: Prisma.TransactionClient) => {
      const group = await lockGroup(tx, id);
      if (group.owner_id !== callerUid) throw new ForbiddenError("Only the group owner can update the group");
      const profile_media_id = image_url === undefined ? undefined : await resolveEntityImageId(tx, {
        uid: callerUid, purpose: "group", image: image_url, currentAssetId: group.profile_media_id, groupId: id,
      });
      const before = await tx.groups.findUniqueOrThrow({ where: { id } });
      const updated = await tx.groups.update({ where: { id }, data: { ...data, profile_media_id }, include: groupWithCount });
      if (before.name !== updated.name || before.bio !== updated.bio) {
        const members = await tx.group_members.findMany({ where: { group_id: id, ...activeMember }, select: { user_id: true } });
        await persistNotifications(tx, {
          recipients: members.map(m => m.user_id).filter(uid => uid !== callerUid),
          eventKey: `group_updated:${id}:${updated.updated_at.toISOString()}`, eventType: "group_updated", type: "group",
          title: updated.name, body: `${updated.name} has been updated.`, groupId: id, data: { groupName: updated.name },
        });
      }
      return mapGroup(updated);
    };
    return "$transaction" in this.db ? this.db.$transaction(update) : update(this.db);
  }

  delete(id: string, callerUid: string): Promise<Group> {
    const remove = async (tx: Prisma.TransactionClient) => {
      const group = await lockGroup(tx, id);
      if (group.owner_id !== callerUid) {
        throw new ForbiddenError("Only the group owner can delete the group");
      }
      if (await tx.group_members.count({ where: { group_id: id, ...activeMember } }) !== 1) {
        throw new ConflictError("Only a group with its owner as the sole member can be deleted");
      }
      if (await tx.outings.findFirst({ where: { group_id: id }, select: { id: true },
        })) {
        throw new ConflictError("A group with outings cannot be deleted");
      }
      const deleted = await tx.groups.delete({ where: { id }, include: groupWithCount });
      return { ...mapGroup(deleted), member_count: 0 };
    };
    return "$transaction" in this.db ? this.db.$transaction(remove) : remove(this.db);
  }

  addMember({ group_id, user_id }: AddGroupMemberInput, callerUid: string): Promise<GroupMember> {
    const add = async (tx: Prisma.TransactionClient) => {
      const group = await lockGroup(tx, group_id);
      if (group.owner_id !== callerUid) throw new ForbiddenError("Only the group owner can add a member");
      const user = await tx.users.findUnique({ where: { id: user_id, status: "active" }, select: { id: true } });
      if (!user) throw new NotFoundError("User");
      const member = await tx.group_members.create({ data: { group_id, user_id } });
      await enrollGroupMemberInOutings(tx, group_id, user_id);
      await new MeetupEventPublisher().enqueueGroupReadiness(tx, group_id, user_id);
      const details = await tx.groups.findUniqueOrThrow({ where: { id: group_id }, select: { name: true } });
      const person = await tx.users.findUniqueOrThrow({ where: { id: user_id }, select: { name: true } });
      const members = await tx.group_members.findMany({ where: { group_id, ...activeMember }, select: { user_id: true } });
      await persistNotifications(tx, {
        recipients: [user_id], eventKey: `membership_activated:${group_id}:${user_id}:${member.joined_at.toISOString()}`, eventType: "membership_activated", type: "group",
        title: details.name, body: `You joined ${details.name}.`, groupId: group_id, data: { groupName: details.name },
      });
      await persistNotifications(tx, {
        recipients: members.map(m => m.user_id).filter(uid => uid !== user_id && uid !== callerUid),
        eventKey: `member_joined:${group_id}:${user_id}:${member.joined_at.toISOString()}`, eventType: "member_joined", type: "group", title: details.name,
        body: `${person.name} joined ${details.name}.`, groupId: group_id, data: { groupName: details.name, memberName: person.name },
      });
      return mapMember(member, group.owner_id);
    };
    return "$transaction" in this.db ? this.db.$transaction(add) : add(this.db);
  }

  addInvitedMember(
    groupId: string,
    userId: string,
    callerId?: string,
  ): Promise<{ member: GroupMember; created: boolean }> {
    return addInvitedGroupMember(this.db, groupId, userId, callerId);
  }

  async findMember(groupId: string, userId: string): Promise<GroupMember | null> {
    const row = await this.db.group_members.findUnique({
      where: { group_id_user_id: { group_id: groupId, user_id: userId }, ...activeMember },
      include: { groups_ref: { select: { owner_id: true } } },
    });
    if (!row) return null;
    const { groups_ref, ...member } = row;
    return mapMember(member, groups_ref.owner_id);
  }

  removeMember(groupId: string, userId: string, callerId: string,
  ): Promise<GroupMember> {
    const remove = async (tx: Prisma.TransactionClient) => {
      const { owner_id } = await lockGroup(tx, groupId);
      const caller = await tx.group_members.findUnique({
        where: { group_id_user_id: { group_id: groupId, user_id: callerId }, ...activeMember },
      });
      if (!caller || (callerId !== userId && callerId !== owner_id)) {
        throw new ForbiddenError("Only the group owner can remove another member");
      }
      const where = { group_id_user_id: { group_id: groupId, user_id: userId },
      };
      const target = await tx.group_members.findUnique({ where });
      if (!target) throw new NotFoundError("Group member");
      if (target.user_id === owner_id) {
        throw new ForbiddenError("Cannot remove the last owner from the group");
      }
      const user = await tx.users.findUniqueOrThrow({
        where: { id: userId, status: "active" },
        select: { phone: true },
      });
      if (!user.phone) throw new NotFoundError("Group member");
      await tx.group_invitations.updateMany({
        where: { group_id: groupId, invited_phone: user.phone, status: "pending",
        },
        data: { status: "revoked", resolved_at: new Date() },
      });
      const removed = await tx.group_members.delete({ where });
      await new MeetupEventPublisher().enqueueGroupReadiness(tx, groupId);
      const group = await tx.groups.findUniqueOrThrow({
        where: { id: groupId },
      });
      const person = await tx.users.findUniqueOrThrow({
        where: { id: userId },
      });
      const members = await tx.group_members.findMany({
        where: { group_id: groupId, ...activeMember },
      });
      await persistNotifications(tx, {
        recipients: members.map((m) => m.user_id).filter(uid => uid !== callerId),
        eventKey: `member_left:${groupId}:${userId}:${removed.joined_at.toISOString()}`,
        eventType: callerId === userId ? "member_left" : "member_removed",
        type: "group",
        title: group.name,
        body: `${person.name} ${callerId === userId ? "left" : "was removed from"} ${group.name}.`,
        groupId,
        data: { groupName: group.name, memberName: person.name },
      });
      return mapMember(removed, owner_id);
    };
    return "$transaction" in this.db ? this.db.$transaction(remove) : remove(this.db);
  }

  listRoster(groupId: string): Promise<GroupRoster> {
    const read = async (tx: Prisma.TransactionClient): Promise<GroupRoster> => {
      const members = await new GroupDatasource(tx).listMembers(groupId);
      const activePhones = new Set(members.map((member) => member.phone));
      const invitations = await tx.group_invitations.findMany({
        where: { group_id: groupId },
        select: {
          id: true, invited_phone: true, status: true, created_at: true, expires_at: true,
          users_via_invited_by_user_id: { select: { name: true } },
          users_via_invitee_user_id: { select: { name: true } },
        },
        orderBy: [{ created_at: "desc" }, { id: "asc" }],
      });
      const now = new Date();
      return {
        members,
        pendingMembers: invitations
          .filter(
            (row) => row.status === "pending" && row.expires_at > now && !activePhones.has(row.invited_phone),
          )
          .map((row) => ({ invitation_id: row.id, phone: row.invited_phone, status: "pending",
          })),
        invitationHistory: invitations.map((row) => ({
          invitation_id: row.id, invited_phone: row.invited_phone,
          invitee_name: row.users_via_invitee_user_id?.name ?? null, inviter_name: row.users_via_invited_by_user_id.name,
          status: row.status, created_at: row.created_at,
        })),
      };
    };
    // A claim updates both relations atomically. Read both from one snapshot.
    return "$transaction" in this.db
      ? this.db.$transaction(read, { isolationLevel: "RepeatableRead" })
      : read(this.db);
  }

  listMembers(groupId: string): Promise<GroupMemberView[]> {
    return this.db.group_members
      .findMany({
        where: { group_id: groupId, ...activeMember },
        include: {
          users_ref: { select: { name: true, phone: true, media_assets_ref: { select: entityImageSelect } } },
          groups_ref: { select: { owner_id: true } },
        },
        orderBy: [{ joined_at: "asc" }],
      })
      .then((rows) =>
        rows.map(({ users_ref, groups_ref, ...member }) => ({
          ...mapMember(member, groups_ref.owner_id),
          name: users_ref.name,
          phone: users_ref.phone,
          image_url: entityImageUrl(users_ref.media_assets_ref),
        })),
      );
  }
}
