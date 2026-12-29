import { Prisma } from "@prisma/client";
import { prisma } from "../../config/database.js";
import {
  overrideSource, privateRoutingConsentVersion, startingLocationContextConsentVersion,
  type StartingLocationContext, type StartingLocationOverride, type StartingLocationOverrideInput,
} from "../../types/users/starting-location-override.js";
import { discoverableCatalogIds } from "./location-privacy.repository.js";

const point = { latitude: true, longitude: true } as const;
const catalog = { ...point, id: true, name: true, name_ar: true, areas_ref: { select: { name_en: true } }, updated_at: true } as const;
const personal = { ...point, id: true, name: true, approximate_area: true, updated_at: true,
  privacy_mode: true, places_ref: { select: catalog } } as const;
const bookmark = { places_ref: { select: catalog } } as const;

type Personal = Prisma.saved_locationsGetPayload<{ select: typeof personal }>;
type Bookmark = Prisma.saved_placesGetPayload<{ select: typeof bookmark }>;

function catalogPoint(row: Bookmark["places_ref"], publicIds: ReadonlySet<string>) {
  const { areas_ref, ...place } = row;
  return { ...place, district: publicIds.has(place.id) ? areas_ref.name_en : null, discoverable: publicIds.has(place.id) };
}

function personalPoint(row: Personal | null, ids: ReadonlySet<string>) {
  if (!row) return null;
  const { places_ref, ...point } = row;
  return {
    ...point,
    place: places_ref && catalogPoint(places_ref, ids),
  };
}

function bookmarkPoint(row: Bookmark | null, ids: ReadonlySet<string>) {
  return row && { places: catalogPoint(row.places_ref, ids) };
}

async function publicCatalog(tx: Prisma.TransactionClient, rows: ReadonlyArray<{ saved_locations_ref: Personal | null; saved_places_ref: Bookmark | null }>) {
  return discoverableCatalogIds(tx, rows.flatMap(row => {
    const id = row.saved_locations_ref?.places_ref?.id ?? row.saved_places_ref?.places_ref.id;
    return id ? [id] : [];
  }));
}

function hasValidCoords(row: { latitude: number | null; longitude: number | null } | null | undefined) {
  return Boolean(
    row &&
    typeof row.latitude === "number" &&
    typeof row.longitude === "number" &&
    Number.isFinite(row.latitude) &&
    Math.abs(row.latitude) <= 90 &&
    Number.isFinite(row.longitude) &&
    Math.abs(row.longitude) <= 180,
  );
}

const wireSource = {
  default_location: "DEFAULT", personal_location: "PERSONAL_LOCATION",
  saved_place: "SAVED_PLACE", manual_point: "MANUAL_POINT",
} as const satisfies Record<(typeof overrideSource)[keyof typeof overrideSource], StartingLocationOverride["location_source"]>;

const contextFields = (context: StartingLocationContext) => context.kind === "meetup"
  ? { meetup_session_id: context.id } : { outing_id: context.id };

export class StartingLocationOverrideRepository {
  async transaction<T>(
    run: (tx: Prisma.TransactionClient) => Promise<T>,
    isolationLevel: Prisma.TransactionIsolationLevel = "RepeatableRead",
  ) {
    for (let attempt = 0; ; attempt++) {
      try {
        return await prisma.$transaction(run, { isolationLevel });
      } catch (error) {
        if (attempt >= 3 || !(error instanceof Prisma.PrismaClientKnownRequestError) ||
            !(["P2034", "P2002"].includes(error.code) || error.code === "P2010" &&
              ["40001", "40P01"].includes(String(error.meta?.code)))) throw error;
      }
    }
  }

  async list(tx: Prisma.TransactionClient, context: StartingLocationContext, userIds: string[], now: Date) {
    if (!userIds.length) return [];
    const rows = await tx.starting_location_overrides.findMany({
      where: {
        ...contextFields(context), user_id: { in: userIds }, expires_at: { gt: now },
        OR: [
          { source_type: "default_location", consent_policy_version: null },
          { consent_policy_version: { in: [startingLocationContextConsentVersion, privateRoutingConsentVersion] } },
        ],
      },
      include: { saved_locations_ref: { select: personal }, saved_places_ref: { select: bookmark } },
    });
    const ids = await publicCatalog(tx, rows);
    return rows.map(({ source_type, saved_location_id, saved_locations_ref, saved_places_ref, ...row }) => ({
      ...row, location_source: wireSource[source_type], personal_location_id: saved_location_id,
      personal_location: personalPoint(saved_locations_ref, ids), saved_place: bookmarkPoint(saved_places_ref, ids),
    }));
  }

  async defaults(tx: Prisma.TransactionClient, userIds: string[]) {
    if (!userIds.length) return [];
    const rows = await tx.default_starting_locations.findMany({
      where: { user_id: { in: userIds }, saved_location_id: { not: null } },
      include: { saved_locations_ref: { select: personal }, saved_places_ref: { select: bookmark } },
    });
    const validDefaults = rows.filter(row => hasValidCoords(row.saved_locations_ref));
    const resolvedIds = new Set(validDefaults.map(row => row.user_id));
    const missingUserIds = userIds.filter(id => !resolvedIds.has(id));
    const recovered: Array<{
      user_id: string;
      saved_location_id: string | null;
      saved_place_id: string | null;
      saved_locations_ref: Personal | null;
      saved_places_ref: Bookmark | null;
    }> = [];
    if (missingUserIds.length) {
      const candidates = await tx.saved_locations.findMany({
        where: { user_id: { in: missingUserIds } },
        orderBy: [{ created_at: "asc" }, { id: "asc" }],
        select: { ...personal, user_id: true },
      });
      const byUser = new Map<string, Array<Personal & { user_id: string }>>();
      for (const candidate of candidates) {
        if (!hasValidCoords(candidate)) continue;
        const list = byUser.get(candidate.user_id) ?? [];
        list.push(candidate);
        byUser.set(candidate.user_id, list);
      }
      for (const [userId, list] of byUser.entries()) {
        // Match SQL v2_routing_allowed recovery order: prefer non-private valid saved locations.
        const picked = list.find(item => item.privacy_mode !== "private") ?? list[0]!;
        const { user_id: _owner, ...savedLocationRef } = picked;
        recovered.push({
          user_id: userId,
          saved_location_id: picked.id,
          saved_place_id: null,
          saved_locations_ref: savedLocationRef,
          saved_places_ref: null,
        });
      }
    }
    const combined = [...validDefaults, ...recovered];
    const ids = await publicCatalog(tx, combined);
    return combined.map(({ saved_locations_ref, saved_places_ref, ...row }) => ({
      ...row, saved_location: personalPoint(saved_locations_ref, ids), saved_place: bookmarkPoint(saved_places_ref, ids),
    }));
  }

  async groupPermissions(
    tx: Prisma.TransactionClient,
    userIds: string[],
    groupId: string,
    savedLocationIds: string[] = [],
  ) {
    if (!userIds.length) return [];
    return tx.saved_location_group_permissions.findMany({
      where: {
        user_id: { in: userIds },
        group_id: groupId,
        ...(savedLocationIds.length && { saved_location_id: { in: savedLocationIds } }),
      },
      select: { user_id: true, saved_location_id: true, privacy_mode: true },
    });
  }

  async personal(tx: Prisma.TransactionClient, userId: string, id: string) {
    const row = await tx.saved_locations.findUnique({ where: { user_id_id: { user_id: userId, id } }, select: personal });
    return personalPoint(row, await discoverableCatalogIds(tx, row?.places_ref ? [row.places_ref.id] : []));
  }

  async bookmark(tx: Prisma.TransactionClient, userId: string, id: string) {
    const row = await tx.saved_places.findUnique({ where: { user_id_place_id: { user_id: userId, place_id: id } }, select: bookmark });
    return bookmarkPoint(row, await discoverableCatalogIds(tx, row ? [row.places_ref.id] : []));
  }

  async set(tx: Prisma.TransactionClient, userId: string, context: StartingLocationContext,
    input: StartingLocationOverrideInput, expiresAt: Date, now: Date) {
    const where = { user_id: userId, ...contextFields(context) };
    const previous = await tx.starting_location_overrides.findFirst({ where });
    const values = {
      source_type: overrideSource[input.location_source],
      saved_location_id: input.location_source === "PERSONAL_LOCATION" ? input.personal_location_id : null,
      saved_place_id: input.location_source === "SAVED_PLACE" ? input.saved_place_id : null,
      latitude: input.location_source === "MANUAL_POINT" ? input.latitude : null,
      longitude: input.location_source === "MANUAL_POINT" ? input.longitude : null,
      consent_policy_version: input.routing_consent_policy_version ?? input.consent_policy_version ?? null,
    };
    if (previous && previous.expires_at > now && previous.expires_at.getTime() === expiresAt.getTime() &&
        previous.source_type === values.source_type &&
        previous.saved_location_id === values.saved_location_id && previous.saved_place_id === values.saved_place_id &&
        previous.latitude === values.latitude && previous.longitude === values.longitude &&
        previous.consent_policy_version === values.consent_policy_version) return false;
    if (previous) {
      await tx.starting_location_overrides.update({ where: { id: previous.id },
        data: { ...values, expires_at: expiresAt, ...(previous.expires_at <= now && { created_at: now }) } });
    } else {
      await tx.starting_location_overrides.create({ data: { ...values, ...where, created_at: now, expires_at: expiresAt } });
    }
    return true;
  }

  clear(tx: Prisma.TransactionClient, userId: string, context: StartingLocationContext) {
    return tx.starting_location_overrides.deleteMany({ where: { user_id: userId, ...contextFields(context) } });
  }
}
