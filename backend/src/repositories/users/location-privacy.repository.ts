import { Prisma, type user_location_privacy } from "@prisma/client";
import { prisma } from "../../config/database.js";
import type { LocationVisibility } from "../../types/users/location-privacy.types.js";

const coordinates = { latitude: true, longitude: true } as const;
const catalogPoint = { id: true, ...coordinates, areas_ref: { select: { name_en: true } } } as const;

export type LocationPrivacy = Omit<user_location_privacy, "default_visibility" | "automatic_routing_usage" | "consent_at"> & {
  location_visibility: LocationVisibility;
  automatic_meetup_location_usage_enabled: boolean;
  location_usage_consent_at: Date | null;
};

export function projectPrivacy(row: user_location_privacy | null): LocationPrivacy | null {
  if (!row) return null;
  const { default_visibility, automatic_routing_usage, consent_at, ...rest } = row;
  return { ...rest, location_visibility: default_visibility === "hidden" ? "HIDDEN" : "APPROXIMATE",
    automatic_meetup_location_usage_enabled: automatic_routing_usage, location_usage_consent_at: consent_at };
}

export async function discoverableCatalogIds(tx: Prisma.TransactionClient, ids: readonly string[]) {
  if (!ids.length) return new Set<string>();
  const rows = await tx.$queryRaw<Array<{ id: string }>>`
    SELECT id FROM discoverable_places WHERE id=ANY(${[...new Set(ids)]}::uuid[])
      AND operational_status IN ('open', 'unknown')
  `;
  return new Set(rows.map(row => row.id));
}

export class LocationPrivacyRepository {
  constructor(private readonly db = prisma) {}

  transaction<T>(run: (tx: Prisma.TransactionClient) => Promise<T>) {
    return this.db.$transaction(run);
  }

  lockUsers(tx: Prisma.TransactionClient, ids: string[], edit = false) {
    return tx.$queryRaw<Array<{ id: string; created_at: Date }>>`
      SELECT id, created_at FROM users WHERE status='active' AND id IN (${Prisma.join(ids)})
      ORDER BY id ${edit ? Prisma.sql`FOR NO KEY UPDATE` : Prisma.sql`FOR SHARE`}
    `;
  }

  lockGroup(tx: Prisma.TransactionClient, groupId: string) {
    return tx.$queryRaw`SELECT id FROM groups WHERE id = ${groupId}::uuid FOR KEY SHARE`;
  }

  lockMemberships(tx: Prisma.TransactionClient, groupId: string, ids: string[]) {
    return tx.$queryRaw<Array<{ user_id: string; joined: string }>>`
      SELECT m.user_id, EXTRACT(EPOCH FROM m.joined_at)::text AS joined FROM group_members m
      JOIN users u ON u.id=m.user_id
      WHERE m.group_id = ${groupId}::uuid AND u.status='active' AND m.user_id IN (${Prisma.join(ids)})
      ORDER BY m.user_id FOR SHARE OF m
    `;
  }

  async get(tx: Prisma.TransactionClient, userId: string) {
    return projectPrivacy(await tx.user_location_privacy.findUnique({ where: { user_id: userId } }));
  }

  set(
    tx: Prisma.TransactionClient,
    userId: string,
    patch: Partial<Pick<LocationPrivacy, "location_visibility" | "automatic_meetup_location_usage_enabled" |
      "location_usage_consent_at" | "consent_policy_version" | "authorization_revision">>,
  ) {
    const data = {
      default_visibility: patch.location_visibility === undefined ? undefined
        : patch.location_visibility === "HIDDEN" ? "hidden" : "approximate",
      automatic_routing_usage: patch.automatic_meetup_location_usage_enabled,
      consent_at: patch.location_usage_consent_at,
      consent_policy_version: patch.consent_policy_version,
      authorization_revision: patch.authorization_revision,
    } satisfies Omit<Prisma.user_location_privacyUncheckedCreateInput, "user_id">;
    return tx.user_location_privacy.upsert({
      where: { user_id: userId }, create: { user_id: userId, ...data }, update: data,
    });
  }

  async listExclusions(userId: string) {
    const rows = await this.db.group_location_privacy_overrides.findMany({
      where: { user_id: userId, routing_usage_override: false },
      select: { group_id: true, updated_at: true },
      orderBy: [{ updated_at: "asc" }, { group_id: "asc" }],
    });
    return rows.map(({ group_id, updated_at }) => ({ group_id, created_at: updated_at }));
  }

  getExclusion(tx: Prisma.TransactionClient, userId: string, groupId: string) {
    return tx.group_location_privacy_overrides.findUnique({
      where: { user_id_group_id: { user_id: userId, group_id: groupId }, routing_usage_override: false },
      select: { group_id: true },
    });
  }

  getGroupOverride(tx: Prisma.TransactionClient, userId: string, groupId: string) {
    return tx.group_location_privacy_overrides.findUnique({
      where: { user_id_group_id: { user_id: userId, group_id: groupId } },
    });
  }

  async changeExclusion(tx: Prisma.TransactionClient, userId: string, groupId: string, excluded: boolean) {
    if (excluded) {
      const row = await tx.user_location_privacy.findUnique({ where: { user_id: userId }, select: { default_visibility: true } });
      await tx.group_location_privacy_overrides.upsert({
        where: { user_id_group_id: { user_id: userId, group_id: groupId } },
        create: { user_id: userId, group_id: groupId, visibility_override: row?.default_visibility ?? "approximate", routing_usage_override: false },
        update: { routing_usage_override: false, consent_at: null, policy_version: null },
      });
      await tx.starting_location_overrides.deleteMany({
        where: { user_id: userId, OR: [{ meetup_sessions_ref: { group_id: groupId } }, { outings_ref: { group_id: groupId } }] },
      });
    } else {
      await tx.group_location_privacy_overrides.deleteMany({ where: { user_id: userId, group_id: groupId, routing_usage_override: false } });
    }
  }

  async getStartingPoint(tx: Prisma.TransactionClient, userId: string) {
    const row = await tx.default_starting_locations.findUnique({
      where: { user_id: userId },
      select: {
        saved_locations_ref: { select: coordinates },
        saved_places_ref: { select: { places_ref: { select: { id: true, ...coordinates } } } },
      },
    });
    if (!row) return null;
    const place = row.saved_places_ref?.places_ref;
    return { saved_location: row.saved_locations_ref,
      saved_place: place && (await discoverableCatalogIds(tx, [place.id])).has(place.id) ? { places: place } : null };
  }

  // Select only the public catalog district. Personal labels and addresses are never read here.
  async getDistrict(tx: Prisma.TransactionClient, userId: string) {
    const selection = await tx.default_starting_locations.findUnique({
      where: { user_id: userId },
      select: {
        saved_locations_ref: { select: { ...coordinates, places_ref: { select: catalogPoint } } },
        saved_places_ref: { select: { places_ref: { select: catalogPoint } } },
      },
    });
    const personal = selection?.saved_locations_ref;
    const place = personal ? personal.places_ref : selection?.saved_places_ref?.places_ref;
    if (!place || !(await discoverableCatalogIds(tx, [place.id])).has(place.id)) {
      return null;
    }
    // A client-supplied catalog link alone does not establish a private point's district.
    if (personal && (personal.latitude !== place.latitude || personal.longitude !== place.longitude)) {
      return null;
    }
    return place.areas_ref.name_en;
  }
}
