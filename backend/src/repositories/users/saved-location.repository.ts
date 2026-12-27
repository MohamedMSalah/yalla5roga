import type { Prisma } from "@prisma/client";
import { SavedLocationDataSource } from "../../datasources/users/saved-location.datasource.js";
import type {
  EffectiveStartingLocation,
  SavedLocation,
  SavedLocationCreate,
  SavedLocationInput,
  SavedLocationUpdate,
  StartingLocationSelection,
} from "../../types/users/saved-location.types.js";
import type { TransportationMode } from "../../types/users/transportation.types.js";
import { ConflictError, NotFoundError, ValidationError } from "../../utils/errors.js";
import type { ISavedLocationRepository } from "./i-saved-location.repository.js";

type Point = { latitude: number | null; longitude: number | null; name: string };

type SavedLocationRow = Awaited<ReturnType<SavedLocationDataSource["create"]>>;

function withDefault({
  _count,
  preferred_transport_mode,
  saved_location_group_permissions_via_saved_location_id,
  ...location
}: SavedLocationRow): SavedLocation {
  return {
    ...location,
    preferred_transportation_mode: preferred_transport_mode,
    group_permissions: saved_location_group_permissions_via_saved_location_id.map((permission) => ({
      group_id: permission.group_id,
      privacy_mode: permission.privacy_mode,
    })),
    is_default: _count.default_starting_locations_via_user_id_saved_location_id > 0,
  };
}

function effectivePoint(
  reference_id: string,
  point: Point,
  approximate_area: string | null,
  location_type: SavedLocationInput["location_type"],
  place_id: string | null,
  preferred_transportation_mode: TransportationMode | null,
  privacy_mode: EffectiveStartingLocation["privacy_mode"],
): EffectiveStartingLocation | null {
  const { latitude, longitude, name } = point;
  if (
    latitude === null || longitude === null ||
    !Number.isFinite(latitude) || !Number.isFinite(longitude) ||
    Math.abs(latitude) > 90 || Math.abs(longitude) > 180
  ) {
    return null;
  }
  return {
    source: "saved_location",
    reference_id,
    name,
    latitude,
    longitude,
    approximate_area,
    location_type,
    place_id,
    preferred_transportation_mode,
    privacy_mode,
    is_default: true,
  };
}

type Sources = NonNullable<Awaited<ReturnType<SavedLocationDataSource["getDefault"]>>>;

function projectDefault(savedLocation: Sources["saved_locations_ref"]) {
  if (!savedLocation) return null;
  const { id, approximate_area, location_type, place_id, preferred_transport_mode, privacy_mode } = savedLocation;
  return effectivePoint(id, savedLocation, approximate_area, location_type, place_id, preferred_transport_mode, privacy_mode);
}

export class SavedLocationRepository implements ISavedLocationRepository {
  constructor(private readonly source = new SavedLocationDataSource()) {}

  private async validateCatalogLink(id?: string | null) {
    if (id && !await this.source.catalogPlaceExists(id)) throw new NotFoundError("Place");
  }

  async create(userId: string, { client_id, set_as_default, first_location_only, ...input }: SavedLocationCreate) {
    await this.validateCatalogLink(input.place_id);
    return withDefault(await this.source.create(userId, input, client_id, set_as_default, first_location_only));
  }

  async list(userId: string, tx?: Prisma.TransactionClient) {
    const saved = (await this.source.list(userId, tx)).map(withDefault);
    const index = saved.findIndex(location => location.is_default);
    if (index > 0) saved.unshift(...saved.splice(index, 1));
    return saved;
  }

  async listWithDefault(userId: string, tx: Prisma.TransactionClient) {
    const locations = await this.list(userId, tx);
    const selected = locations.find(location => location.is_default);
    const defaultLocation = selected
      ? effectivePoint(selected.id, selected, selected.approximate_area, selected.location_type,
        selected.place_id, selected.preferred_transportation_mode, selected.privacy_mode)
      : null;
    return { locations, defaultLocation };
  }

  async get(userId: string, id: string) {
    const location = await this.source.get(userId, id);
    return location ? withDefault(location) : null;
  }

  async update(userId: string, id: string, { set_as_default, client_edit_id, base_updated_at, ...input }: SavedLocationUpdate) {
    await this.validateCatalogLink(input.place_id);
    return withDefault(await this.source.update(userId, id, input, set_as_default,
      client_edit_id && base_updated_at ? { id: client_edit_id, base: new Date(base_updated_at) } : undefined,
    ));
  }

  async delete(userId: string, id: string) {
    return (await this.source.delete(userId, id)).count > 0;
  }

  async getDefault(userId: string, tx?: Prisma.TransactionClient) {
    const row = await this.source.getDefault(userId, tx);
    return projectDefault(row?.saved_locations_ref ?? null);
  }

  setDefault(userId: string, { source, referenceId }: StartingLocationSelection) {
    if (source !== "saved_location") {
      throw new ConflictError("Choose a personal saved location as the default");
    }
    return this.source.transaction(userId, async (tx) => {
      await this.source.lockOwner(tx, userId);
      const location = await this.source.getPersonalPoint(tx, userId, referenceId);
      if (!location) throw new NotFoundError("Saved location");
      const effective = projectDefault(location);
      if (!effective) throw new ValidationError("Saved location has no valid coordinates");
      await this.source.upsertDefault(tx, userId, referenceId);
      return effective;
    });
  }

  async clearDefault(userId: string) {
    await this.source.clearDefault(userId);
  }
}
