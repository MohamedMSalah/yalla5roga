import { Prisma } from "@prisma/client";
import { prisma } from "../../config/database.js";
import type { SavedLocationInput } from "../../types/users/saved-location.types.js";
import { discoverableCatalogIds } from "../../repositories/users/location-privacy.repository.js";
import { ConflictError } from "../../utils/errors.js";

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
  created_at: true,
  updated_at: true,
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
} as const;

const bookmarkPointFields = {
  place_id: true,
  preferred_transport_mode: true,
  places_ref: {
    select: { ...pointFields, areas_ref: { select: { name_en: true, name_ar: true } } },
  },
} as const;

export class SavedLocationDataSource {
  constructor(private readonly db = prisma) {}

  catalogPlaceExists(id: string) {
    return this.db.places.findUnique({ where: { id }, select: { id: true } });
  }

  async create(
    userId: string,
    { preferred_transportation_mode, ...input }: SavedLocationInput,
    clientId?: string,
    setAsDefault = false,
  ) {
    const data = { ...input, preferred_transport_mode: preferred_transportation_mode, user_id: userId };
    if (!clientId && !setAsDefault) {
      return this.db.saved_locations.create({ data, select: locationFields });
    }
    return this.transaction(async (tx) => {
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
      if (inserted && setAsDefault) {
        await this.upsertDefault(tx, userId, { saved_location_id: id, saved_place_id: null });
      }
      return tx.saved_locations.findUniqueOrThrow({
        where: { user_id_id: { user_id: userId, id } },
        select: locationFields,
      });
    });
  }

  list(userId: string) {
    return this.db.saved_locations.findMany({
      where: { user_id: userId },
      orderBy: [{ created_at: "desc" }, { id: "asc" }],
      select: locationFields,
    });
  }

  get(userId: string, id: string) {
    return this.db.saved_locations.findUnique({
      where: { user_id_id: { user_id: userId, id } },
      select: locationFields,
    });
  }

  update(
    userId: string,
    id: string,
    { preferred_transportation_mode, ...input }: Partial<SavedLocationInput>,
    setAsDefault = false,
    edit?: { id: string; base: Date },
  ) {
    const where = { user_id_id: { user_id: userId, id } };
    const data = {
      ...input,
      preferred_transport_mode: preferred_transportation_mode,
      last_client_edit_id: edit?.id ?? null,
    };
    if (!setAsDefault && !edit) return this.db.saved_locations.update({ where, data, select: locationFields });
    return this.transaction(async (tx) => {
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
      if (setAsDefault) {
        await this.upsertDefault(tx, userId, { saved_location_id: id, saved_place_id: null });
      }
      return tx.saved_locations.findUniqueOrThrow({ where, select: locationFields });
    });
  }

  delete(userId: string, id: string) {
    return this.db.saved_locations.deleteMany({ where: { id, user_id: userId } });
  }

  async getDefault(userId: string) {
    const row = await this.db.default_starting_locations.findUnique({
      where: { user_id: userId },
      select: {
        saved_locations_ref: { select: personalPointFields },
        saved_places_ref: { select: bookmarkPointFields },
      },
    });
    return row && { saved_location: row.saved_locations_ref, saved_place: row.saved_places_ref };
  }

  transaction<T>(execute: (tx: Prisma.TransactionClient) => Promise<T>) {
    return this.db.$transaction(execute);
  }

  getPersonalPoint(tx: Prisma.TransactionClient, userId: string, id: string) {
    return tx.saved_locations.findUnique({
      where: { user_id_id: { user_id: userId, id } },
      select: personalPointFields,
    });
  }

  async getBookmarkPoint(tx: Prisma.TransactionClient, userId: string, placeId: string) {
    const saved = await tx.saved_places.findUnique({
      where: { user_id_place_id: { user_id: userId, place_id: placeId } },
      select: bookmarkPointFields,
    });
    if (!saved) return null;
    return { ...saved, discoverable: (await discoverableCatalogIds(tx, [placeId])).has(placeId) };
  }

  async upsertDefault(
    tx: Prisma.TransactionClient,
    userId: string,
    sources: Pick<Prisma.default_starting_locationsUncheckedCreateInput, "saved_location_id" | "saved_place_id">,
  ) {
    await tx.default_starting_locations.upsert({
      where: { user_id: userId },
      create: { user_id: userId, ...sources },
      update: sources,
      select: { user_id: true },
    });
  }

  clearDefault(userId: string) {
    return this.db.default_starting_locations.deleteMany({ where: { user_id: userId } });
  }
}
