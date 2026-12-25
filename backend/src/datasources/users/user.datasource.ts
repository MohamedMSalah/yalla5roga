import { prisma } from "../../config/database.js";
import type { Prisma } from "@prisma/client";
import { accountDeletionKey, deletedAccountPlaceholder, isDeletedAccount, requireSessionAccount } from "../../services/users/account-deletion-access.js";
import { entityImageSelect, entityImageUrl, resolveEntityImageId } from "../../services/media/entity-image.js";
import type {
  CreateUserInput,
  UpdateUserInput,
  User,
} from "../../types/users/user.types.js";

const profile = {
  id: true, name: true, phone: true, password_hash: true, created_at: true, updated_at: true,
  location_onboarding_completed: true,
  _count: { select: { saved_locations_via_user_id: true } },
  media_assets_ref: { select: entityImageSelect },
} satisfies Prisma.usersSelect;

function projectUser({
  media_assets_ref: asset,
  phone,
  _count,
  location_onboarding_completed: _storedOnboardingCompleted,
  ...user
}: Prisma.usersGetPayload<{ select: typeof profile }>): User {
  if (phone === null) throw new Error("Active profile has no phone reservation");
  return {
    ...user,
    phone,
    location_onboarding_completed: _count.saved_locations_via_user_id > 0,
    image_url: entityImageUrl(asset),
  };
}

async function attachProfileImage(
  tx: Prisma.TransactionClient,
  current: Prisma.usersGetPayload<{ select: typeof profile }>,
  image: string | null,
) {
  const uid = current.id;
  const currentAssetId = current.media_assets_ref?.id ?? null;
  const assetId = await resolveEntityImageId(tx, { uid, image, purpose: "profile", currentAssetId });
  if (assetId === currentAssetId) return projectUser(current);
  return projectUser(await tx.users.update({
    where: { id: uid, status: "active" }, data: { profile_media_id: assetId }, select: profile,
  }));
}

export class UserDatasource {
  async findById(id: string): Promise<User | null> {
    if (id === deletedAccountPlaceholder) return null;
    const user = await prisma.users.findUnique({ where: { id, status: "active" }, select: profile });
    return user && projectUser(user);
  }

  async findByPhone(phone: string): Promise<User | null> {
    const user = await prisma.users.findUnique({ where: { phone, status: "active" }, select: profile });
    return user && projectUser(user);
  }

  findPhoneOwner(phone: string) {
    return prisma.users.findUnique({ where: { phone }, select: { id: true, status: true } });
  }

  async hasRegisteredIdentity(id: string): Promise<boolean> {
    if (isDeletedAccount(id)) return true;
    const [row] = await prisma.$queryRaw<Array<{ registered: boolean }>>`
      SELECT EXISTS (SELECT FROM users WHERE id=${id}) OR
             EXISTS (SELECT FROM account_deletions WHERE account_key=${accountDeletionKey(id)}) AS registered
    `;
    return row!.registered;
  }

  /**
   * Registration-safe phone lookup: only matches a profile that shares an
   * active group with the caller. Callers without a group, and phones that do
   * not belong to a co-member, return null — so the endpoint cannot be used to
   * test whether an arbitrary number is registered.
   */
  async findByPhoneInSharedGroup(
    phone: string,
    callerUid: string,
  ): Promise<User | null> {
    const user = await prisma.users.findFirst({
      where: {
        phone, status: "active",
        group_members_via_user_id: {
          some: { groups_ref: { group_members_via_group_id: { some: { user_id: callerUid } } } },
        },
      },
      select: profile,
    });
    return user && projectUser(user);
  }

  async findMany(): Promise<User[]> {
    return (await prisma.users.findMany({
      where: { status: "active", id: { not: deletedAccountPlaceholder } },
      orderBy: { created_at: "desc" }, select: profile,
    })).map(projectUser);
  }

  async findManyByIds(ids: string[]): Promise<User[]> {
    if (ids.length === 0) return [];
    return (await prisma.users.findMany({
      where: { status: "active", id: { in: ids, not: deletedAccountPlaceholder } },
      orderBy: { created_at: "desc" }, select: profile,
    })).map(projectUser);
  }

  async create({ image_url, ...data }: CreateUserInput): Promise<User> {
    await requireSessionAccount(data.id, true);
    return prisma.$transaction(async tx => {
      const row = await tx.users.create({ data, select: profile });
      return image_url ? attachProfileImage(tx, row, image_url) : projectUser(row);
    });
  }

  update(id: string, { image_url, ...data }: UpdateUserInput): Promise<User> {
    return prisma.$transaction(async tx => {
      const user = await tx.users.update({ where: { id, status: "active" }, data: { ...data, updated_at: new Date() }, select: profile });
      return image_url === undefined ? projectUser(user) : attachProfileImage(tx, user, image_url);
    });
  }

  async enrollPassword(id: string, phone: string, passwordHash: string): Promise<User | null> {
    await prisma.users.updateMany({
      where: { id, phone, status: "active", password_hash: null },
      data: { password_hash: passwordHash },
    });
    return this.findById(id);
  }

  /**
   * Legacy helper. Prefer create + selective update from SyncUserUseCase so
   * existing profile fields are not overwritten by identity sync.
   */
  async upsert(data: CreateUserInput): Promise<User> {
    const existing = await this.findById(data.id);
    if (existing) return existing;
    try {
      return await this.create(data);
    } catch (error) {
      if ((error as { code?: string }).code === "P2002") {
        const concurrent = await this.findById(data.id);
        if (concurrent) return concurrent;
      }
      throw error;
    }
  }

}
