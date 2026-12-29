import { emptyGroupActivity, readGroupActivity } from "./group-activity.datasource.js";
import { Prisma, type group_members, type PrismaClient } from "@prisma/client";
import { prisma } from "../../config/database.js";
import { persistNotifications } from "../../services/notifications/persist-notification.js";
import { entityImageSelect, entityImageUrl, resolveEntityImageId } from "../../services/media/entity-image.js";
import { enrollGroupMemberInOutings } from "../../services/outings/outing-participants.js";
import { MeetupEventPublisher } from "../../services/meetups/meetup-event-publisher.js";
import { addInvitedGroupMember } from "./group-membership.js";
import { ConflictError, ForbiddenError, NotFoundError,
} from "../../utils/errors.js";
import { getAppDownloadUrl } from "../../config/notifications.js";
import { invitationExpiresAt } from "../../services/groups/invitation-policy.js";
import { persistGroupInvitation } from "../../services/notifications/group-notifier.js";
import { primaryInviteDeepLink } from "../../services/notifications/deep-link.js";
import { tryNormalizePhoneNumber } from "../../services/phone/normalize-phone.js";
import {
  buildLocalizedGroupInvitationMessage,
  buildWhatsAppClickToChatUrl,
} from "../../services/whatsapp/invitation-message.js";
import type {
  AddGroupMemberInput,
  CreateGroupInput,
  CreateGroupWithInvitationsResult,
  CreatedGroupInvitationItem,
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

const groupListInclude = {
  ...groupWithCount,
  group_members_via_group_id: {
    where: {
      users_ref: {
        status: "active",
        media_assets_ref: { is: { status: "ready" } },
      },
    },
    orderBy: [{ joined_at: "asc" }, { user_id: "asc" }],
    take: 2,
    select: {
      users_ref: { select: { media_assets_ref: { select: entityImageSelect } } },
    },
  },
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

function maskPhoneNumber(phone: string | null): string | null {
  if (!phone) return null;
  const tail = phone.slice(-2);
  const prefix = phone.startsWith("+20") ? "+20" : phone.slice(0, 3);
  return `${prefix} •••• ••${tail}`;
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
      include: groupListInclude,
    });
    const activity = await readGroupActivity(this.db, userId, rows.map((row) => row.id));
    return rows.map(({ group_members_via_group_id: members, ...row }) => ({
      ...mapGroup(row, userId),
      avatars: members
        .map(({ users_ref }) => entityImageUrl(users_ref.media_assets_ref))
        .filter((url): url is string => url !== null),
      ...(activity.get(row.id) ?? emptyGroupActivity),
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

  /**
   * Transactional, idempotent group creation with optional phone-based invitations.
   * - Never auto-adds invitees to `group_members`.
   * - Registered active users get `invitee_user_id`, inbox notification, and push outbox row.
   * - Unregistered phones stay `pending` with `invitee_user_id = null` and return official `wa.me` links.
   * - Duplicate phone numbers and creator's own phone are deduplicated/excluded.
   */
  async createWithInvitations(
    data: CreateGroupInput,
    now = new Date(),
  ): Promise<CreateGroupWithInvitationsResult> {
    const { created_by, image_url, name, bio, create_request_key, invitee_phones = [] } = data;
    const downloadUrl = getAppDownloadUrl();

    const buildSummary = async (
      tx: Prisma.TransactionClient,
      groupRow: { id: string; name: string },
      inviterName: string,
      items: CreatedGroupInvitationItem[],
    ) => {
      const registered_count = items.filter((i) => i.registered && i.status === "pending").length;
      const unregistered_count = items.filter((i) => !i.registered && i.status === "pending").length;
      return {
        total: registered_count + unregistered_count,
        registered_count,
        unregistered_count,
        app_download_url: downloadUrl,
        items: items.map((item) =>
          item.registered || item.status !== "pending"
            ? item
            : {
                ...item,
                whatsapp_url: buildWhatsAppClickToChatUrl(
                  item.phone,
                  buildLocalizedGroupInvitationMessage({
                    groupName: groupRow.name,
                    inviterName,
                    downloadUrl,
                    locale: "en",
                  }),
                ),
              },
        ),
      };
    };

    const run = async (tx: Prisma.TransactionClient): Promise<CreateGroupWithInvitationsResult> => {
      const creator = await tx.users.findUniqueOrThrow({
        where: { id: created_by },
        select: { id: true, name: true, phone: true },
      });
      const creatorPhone = creator.phone ? tryNormalizePhoneNumber(creator.phone) : null;

      if (create_request_key) {
        const existing = await tx.groups.findFirst({
          where: { owner_id: created_by, create_request_key },
          include: groupWithCount,
        });
        if (existing) {
          const existingInvites = await tx.group_invitations.findMany({
            where: { group_id: existing.id },
            orderBy: [{ created_at: "asc" }, { id: "asc" }],
          });
          const items: CreatedGroupInvitationItem[] = existingInvites.map((inv) => ({
            invitation_id: inv.id,
            phone: inv.invited_phone,
            registered: inv.invitee_user_id !== null,
            status: "pending",
            deep_link: primaryInviteDeepLink({ invitationId: inv.id, groupId: existing.id }),
            whatsapp_url: null,
          }));
          return {
            group: mapGroup(existing, created_by),
            replayed: true,
            invitations: await buildSummary(tx, existing, creator.name, items),
            registeredInviteeIds: [],
          };
        }
      }

      const profile_media_id = await resolveEntityImageId(tx, {
        uid: created_by,
        purpose: "group",
        image: image_url ?? null,
        currentAssetId: null,
      });
      const created = await tx.groups.create({
        data: {
          name,
          bio,
          owner_id: created_by,
          profile_media_id,
          create_request_key: create_request_key ?? null,
        },
      });
      await tx.group_members.create({ data: { group_id: created.id, user_id: created_by } });
      await persistNotifications(tx, {
        recipients: [created_by],
        eventKey: `group_created:${created.id}`,
        eventType: "group_created",
        type: "group",
        title: created.name,
        body: `You joined ${created.name}.`,
        groupId: created.id,
        push: false,
      });

      const seen = new Set<string>();
      const targetPhones: string[] = [];
      for (const raw of invitee_phones) {
        const normalized = tryNormalizePhoneNumber(raw);
        if (!normalized || normalized === creatorPhone || seen.has(normalized)) continue;
        seen.add(normalized);
        targetPhones.push(normalized);
      }

      const items: CreatedGroupInvitationItem[] = [];
      const registeredInviteeIds: string[] = [];
      const expiresAt = invitationExpiresAt(now);

      for (const phone of targetPhones) {
        const [recipient] = await tx.$queryRaw<Array<{ id: string; status: string }>>`
          SELECT id, status FROM users WHERE phone = ${phone} FOR SHARE
        `;
        if (recipient?.status === "deletion_pending") {
          items.push({
            invitation_id: null,
            phone,
            registered: false,
            status: "unavailable",
            deep_link: null,
            whatsapp_url: null,
          });
          continue;
        }
        const activeUserId = recipient?.status === "active" ? recipient.id : null;
        const saved = await tx.group_invitations.create({
          data: {
            group_id: created.id,
            invited_by_user_id: created_by,
            invited_phone: phone,
            invitee_user_id: activeUserId,
            status: "pending",
            expires_at: expiresAt,
          },
        });
        if (activeUserId) {
          await persistGroupInvitation(tx, saved);
          registeredInviteeIds.push(activeUserId);
        }
        items.push({
          invitation_id: saved.id,
          phone,
          registered: activeUserId !== null,
          status: "pending",
          deep_link: primaryInviteDeepLink({ invitationId: saved.id, groupId: created.id }),
          whatsapp_url: null,
        });
      }

      const hydrated = await tx.groups.findUniqueOrThrow({
        where: { id: created.id },
        include: groupWithCount,
      });
      return {
        group: mapGroup(hydrated, created_by),
        replayed: false,
        invitations: await buildSummary(tx, hydrated, creator.name, items),
        registeredInviteeIds,
      };
    };

    try {
      return await ("$transaction" in this.db ? this.db.$transaction(run) : run(this.db));
    } catch (error) {
      if (
        create_request_key &&
        "$transaction" in this.db &&
        error instanceof Prisma.PrismaClientKnownRequestError &&
        error.code === "P2002"
      ) {
        return this.db.$transaction(run);
      }
      throw error;
    }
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

  listRoster(groupId: string, callerUid?: string): Promise<GroupRoster> {
    const read = async (tx: Prisma.TransactionClient): Promise<GroupRoster> => {
      const group = await tx.groups.findUnique({ where: { id: groupId }, select: { owner_id: true } });
      const isOwner = Boolean(callerUid && group?.owner_id === callerUid);
      const members = await new GroupDatasource(tx).listMembers(groupId);
      const activePhones = new Set(members.map((member) => member.phone));
      const invitations = await tx.group_invitations.findMany({
        where: { group_id: groupId },
        select: {
          id: true,
          invited_phone: true,
          invitee_user_id: true,
          invited_by_user_id: true,
          status: true,
          created_at: true,
          expires_at: true,
          accepted_at: true,
          declined_at: true,
          revoked_at: true,
          users_via_invited_by_user_id: { select: { name: true } },
          users_via_invitee_user_id: { select: { name: true } },
        },
        orderBy: [{ created_at: "desc" }, { id: "asc" }],
      });
      const now = new Date();
      const canSeePhone = (invitedByUserId: string) =>
        !callerUid || isOwner || invitedByUserId === callerUid;
      return {
        members,
        app_download_url: getAppDownloadUrl(),
        pendingMembers: invitations
          .filter(
            (row) => row.status === "pending" && row.expires_at > now && !activePhones.has(row.invited_phone),
          )
          .map((row) => ({
            invitation_id: row.id,
            phone: canSeePhone(row.invited_by_user_id) ? row.invited_phone : null,
            phone_masked: maskPhoneNumber(row.invited_phone),
            is_registered: row.invitee_user_id !== null,
            invitee_name: row.users_via_invitee_user_id?.name ?? null,
            invited_by_user_id: row.invited_by_user_id,
            expires_at: row.expires_at,
            created_at: row.created_at,
            status: "pending",
          })),
        invitationHistory: invitations.map((row) => ({
          invitation_id: row.id,
          invited_phone: canSeePhone(row.invited_by_user_id) ? row.invited_phone : null,
          phone_masked: maskPhoneNumber(row.invited_phone),
          invitee_name: row.users_via_invitee_user_id?.name ?? null,
          inviter_name: row.users_via_invited_by_user_id.name,
          status: row.status,
          created_at: row.created_at,
          expires_at: row.expires_at,
          accepted_at: row.accepted_at,
          declined_at: row.declined_at,
          revoked_at: row.revoked_at,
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
