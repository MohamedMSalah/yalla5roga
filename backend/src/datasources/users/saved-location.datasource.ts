import { Prisma } from "@prisma/client";
import { withUserTransaction } from "../../config/user-transaction.js";
import { prisma } from "../../config/database.js";
import type {
  SavedLocationGroupPermission,
  SavedLocationInput,
} from "../../types/users/saved-location.types.js";
import { ConflictError, NotFoundError, ValidationError } from "../../utils/errors.js";

const groupPermissionFields = {
  group_id: true,
  privacy_mode: true,
} as const;

const locationFields = {
  id: true,
  name: true,
  location_type: true,
  latitude: true,
  longitude: true,
  approximate_area: true,
  address: true,
  place_id: true,
  preferred_transport_mode: true,
  privacy_mode: true,
  created_at: true,
  updated_at: true,
  saved_location_group_permissions_via_saved_location_id: {
    select: groupPermissionFields,
    orderBy: { group_id: "asc" },
  },
  _count: { select: { default_starting_locations_via_user_id_saved_location_id: true } },
} satisfies Prisma.saved_locationsSelect;

const pointFields = {
  name: true,
  latitude: true,
  longitude: true,
} as const;

const personalPointFields = {
  id: true,
  ...pointFields,
  approximate_area: true,
  location_type: true,
  place_id: true,
  preferred_transport_mode: true,
  privacy_mode: true,
} as const;

export class SavedLocationDataSource {
  constructor(private readonly db = prisma) {}

  catalogPlaceExists(id: string) {
    return this.db.places.findUnique({ where: { id }, select: { id: true } });
  }

  async create(
    userId: string,
    { preferred_transportation_mode, privacy_mode, group_permissions, ...input }: SavedLocationInput,
    clientId?: string,
    setAsDefault = false,
    firstOnly = false,
  ) {
    const data = {
      ...input,
      privacy_mode,
      preferred_transport_mode: preferred_transportation_mode,
      user_id: userId,
    };
    return this.transaction(userId, async (tx) => {
      await this.lockOwner(tx, userId);
      // Serialize setup with ordinary adds, deletes and explicit default changes.
      if (firstOnly) {
        const current = await tx.default_starting_locations.findUnique({
          where: { user_id: userId }, select: { saved_location_id: true },
        });
        if (current && current.saved_location_id !== clientId) {
          throw new ConflictError("Account already has a default location");
        }
      }
      let id: string;
      let inserted = true;
      if (clientId) {
        id = clientId;
        const result = await tx.saved_locations.createMany({
          data: { ...data, id }, skipDuplicates: true,
        });
        inserted = result.count === 1;
      } else {
        ({ id } = await tx.saved_locations.create({ data, select: { id: true } }));
      }
      if (inserted && group_permissions !== undefined) {
        await this.replaceGroupPermissions(tx, userId, id, group_permissions);
      }
      if (inserted && setAsDefault && !firstOnly) {
        await this.upsertDefault(tx, userId, id);
      }
      const saved = await tx.saved_locations.findUniqueOrThrow({
        where: { user_id_id: { user_id: userId, id } },
        select: locationFields,
      });
      if (firstOnly && !saved._count.default_starting_locations_via_user_id_saved_location_id) {
        throw new ConflictError("Account default was not assigned");
      }
      return saved;
    });
  }

  list(userId: string, db?: Prisma.TransactionClient) {
    const read = (tx: Prisma.TransactionClient) => tx.saved_locations.findMany({
      where: { user_id: userId },
      orderBy: [{ created_at: "desc" }, { id: "asc" }],
      select: locationFields,
    });
    return db ? read(db) : this.transaction(userId, read);
  }

  get(userId: string, id: string) {
    return this.transaction(userId, tx => tx.saved_locations.findUnique({
      where: { user_id_id: { user_id: userId, id } },
      select: locationFields,
    }));
  }

  update(
    userId: string,
    id: string,
    { preferred_transportation_mode, privacy_mode, group_permissions, ...input }: Partial<SavedLocationInput>,
    setAsDefault = false,
    edit?: { id: string; base: Date },
  ) {
    const where = { user_id_id: { user_id: userId, id } };
    const data = {
      ...input,
      privacy_mode,
      preferred_transport_mode: preferred_transportation_mode,
      last_client_edit_id: edit?.id ?? null,
    };
    if (!setAsDefault && !edit && group_permissions === undefined) {
      return this.transaction(userId, tx => tx.saved_locations.update({ where, data, select: locationFields }));
    }
    return this.transaction(userId, async (tx) => {
      await this.lockOwner(tx, userId);
      if (edit) {
        const result = await tx.saved_locations.updateMany({
          where: {
            id, user_id: userId,
            // The REST timestamp represents the millisecond containing the DB timestamp.
            updated_at: { gte: edit.base, lt: new Date(edit.base.getTime() + 1) },
            OR: [{ last_client_edit_id: null }, { last_client_edit_id: { not: edit.id } }],
          },
          data,
        });
        if (result.count === 0) {
          const { last_client_edit_id, ...current } = await tx.saved_locations.findUniqueOrThrow({
            where, select: { ...locationFields, last_client_edit_id: true },
          });
          if (last_client_edit_id === edit.id) return current;
          throw new ConflictError("Saved location changed on another device");
        }
      } else {
        await tx.saved_locations.update({ where, data, select: { id: true } });
      }
      if (group_permissions !== undefined) {
        await this.replaceGroupPermissions(tx, userId, id, group_permissions);
      }
      if (setAsDefault) {
        await this.upsertDefault(tx, userId, id);
      }
      return tx.saved_locations.findUniqueOrThrow({ where, select: locationFields });
    });
  }

  delete(userId: string, id: string) {
    return this.transaction(userId, async (tx) => {
      await this.lockOwner(tx, userId);
      const selection = await tx.default_starting_locations.findUnique({
        where: { user_id: userId }, select: { saved_location_id: true },
      });
      if (selection?.saved_location_id === id) {
        const replacement = await tx.saved_locations.findFirst({
          where: { user_id: userId, id: { not: id } },
          orderBy: [{ created_at: "asc" }, { id: "asc" }],
          select: { id: true },
        });
        if (replacement) {
          await this.upsertDefault(tx, userId, replacement.id);
        }
      }
      const deleted = await tx.saved_locations.deleteMany({ where: { id, user_id: userId } });
      if (deleted.count > 0 && !(await this.hasPersonalLocation(tx, userId))) {
        await tx.users.updateMany({
          where: { id: userId, status: "active", location_onboarding_completed: true },
          data: { location_onboarding_completed: false, updated_at: new Date() },
        });
      }
      return deleted;
    });
  }

  getDefault(userId: string, db?: Prisma.TransactionClient) {
    const read = (tx: Prisma.TransactionClient) => tx.default_starting_locations.findUnique({
      where: { user_id: userId },
      select: { saved_locations_ref: { select: personalPointFields } },
    });
    return db ? read(db) : this.transaction(userId, read);
  }

  private async replaceGroupPermissions(
    tx: Prisma.TransactionClient,
    userId: string,
    savedLocationId: string,
    permissions: SavedLocationGroupPermission[],
  ) {
    const unique = new Map(permissions.map((permission) => [permission.group_id, permission]));
    const rows = [...unique.values()];
    if (rows.length) {
      const memberships = await tx.group_members.findMany({
        where: { user_id: userId, group_id: { in: rows.map((row) => row.group_id) } },
        select: { group_id: true },
      });
      if (memberships.length !== rows.length) {
        throw new ValidationError("Saved location group permission requires current group membership");
      }
    }
    await tx.saved_location_group_permissions.deleteMany({ where: { user_id: userId, saved_location_id: savedLocationId } });
    if (rows.length) {
      await tx.saved_location_group_permissions.createMany({
        data: rows.map((row) => ({
          user_id: userId,
          saved_location_id: savedLocationId,
          group_id: row.group_id,
          privacy_mode: row.privacy_mode,
        })),
      });
    }
  }

  transaction<T>(userId: string, execute: (tx: Prisma.TransactionClient) => Promise<T>) {
    return withUserTransaction(this.db, userId, execute);
  }

  async lockOwner(tx: Prisma.TransactionClient, userId: string) {
    const [owner] = await tx.$queryRaw<Array<{ id: string }>>`
      SELECT id FROM users WHERE id = ${userId} AND status = 'active' FOR NO KEY UPDATE
    `;
    if (!owner) throw new NotFoundError("User");
  }

  async hasPersonalLocation(tx: Prisma.TransactionClient, userId: string) {
    return (await tx.saved_locations.findFirst({ where: { user_id: userId }, select: { id: true } })) !== null;
  }

  getPersonalPoint(tx: Prisma.TransactionClient, userId: string, id: string) {
    return tx.saved_locations.findUnique({
      where: { user_id_id: { user_id: userId, id } },
      select: personalPointFields,
    });
  }

  async upsertDefault(tx: Prisma.TransactionClient, userId: string, locationId: string) {
    const sources = { saved_location_id: locationId, saved_place_id: null };
    await tx.default_starting_locations.upsert({
      where: { user_id: userId },
      create: { user_id: userId, ...sources },
      update: sources,
      select: { user_id: true },
    });
  }

  clearDefault(userId: string) {
    return this.transaction(userId, async tx => {
      await this.lockOwner(tx, userId);
      if (await this.hasPersonalLocation(tx, userId)) {
        throw new ConflictError("Choose another saved location as the default");
      }
      return tx.default_starting_locations.deleteMany({ where: { user_id: userId } });
    });
  }
}
