import { Prisma, type user_location_privacy } from "@prisma/client";
import { prisma } from "../../config/database.js";
import { entityImageSelect, entityImageUrl } from "../../services/media/entity-image.js";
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
  return { ...rest, location_visibility: visibilityFromStorage(default_visibility),
    automatic_meetup_location_usage_enabled: automatic_routing_usage, location_usage_consent_at: consent_at };
}

export function visibilityFromStorage(visibility: user_location_privacy["default_visibility"]): LocationVisibility {
  switch (visibility) {
    case "exact": return "EXACT";
    case "hidden": return "HIDDEN";
    case "approximate": return "APPROXIMATE";
  }
}

type PreferenceOwner = {
  id: string;
  created_at: Date;
  updated_at: Date;
  location_onboarding_completed: boolean;
};

const visibilityToStorage = {
  EXACT: "exact", HIDDEN: "hidden", APPROXIMATE: "approximate",
} as const satisfies Record<LocationVisibility, user_location_privacy["default_visibility"]>;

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
    return tx.$queryRaw<PreferenceOwner[]>`
      SELECT id, created_at, updated_at, location_onboarding_completed
      FROM users WHERE status='active' AND id IN (${Prisma.join(ids)})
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
      default_visibility: patch.location_visibility && visibilityToStorage[patch.location_visibility],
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

  async listGroupOverrides(tx: Prisma.TransactionClient, userId: string) {
    const rows = await tx.group_members.findMany({
      where: { user_id: userId },
      orderBy: [{ joined_at: "asc" }, { group_id: "asc" }],
      select: {
        group_id: true,
        groups_ref: { select: { name: true, media_assets_ref: { select: entityImageSelect } } },
        group_location_privacy_overrides_via_group_id_user_id: { select: { visibility_override: true } },
      },
    });
    return rows.map(row => ({
      groupId: row.group_id,
      groupName: row.groups_ref.name,
      groupImageUrl: entityImageUrl(row.groups_ref.media_assets_ref),
      visibility: row.group_location_privacy_overrides_via_group_id_user_id[0]?.visibility_override ?? null,
    }));
  }

  async setGroupVisibility(
    tx: Prisma.TransactionClient, userId: string, groupId: string, visibility: LocationVisibility | null,
  ) {
    const where = { user_id_group_id: { user_id: userId, group_id: groupId } };
    if (visibility === null) {
      await tx.group_location_privacy_overrides.deleteMany({
        where: { user_id: userId, group_id: groupId, routing_usage_override: null },
      });
      await tx.group_location_privacy_overrides.updateMany({
        where: { user_id: userId, group_id: groupId, routing_usage_override: { not: null } },
        data: { visibility_override: null },
      });
      return;
    }
    const visibility_override = visibilityToStorage[visibility];
    await tx.group_location_privacy_overrides.upsert({
      where, create: { user_id: userId, group_id: groupId, visibility_override },
      update: { visibility_override },
    });
  }

  async changeExclusion(tx: Prisma.TransactionClient, userId: string, groupId: string, excluded: boolean) {
    if (excluded) {
      await tx.group_location_privacy_overrides.upsert({
        where: { user_id_group_id: { user_id: userId, group_id: groupId } },
        create: { user_id: userId, group_id: groupId, routing_usage_override: false },
        update: { routing_usage_override: false, consent_at: null, policy_version: null },
      });
      await tx.starting_location_overrides.deleteMany({
        where: { user_id: userId, OR: [{ meetup_sessions_ref: { group_id: groupId } }, { outings_ref: { group_id: groupId } }] },
      });
    } else {
      await tx.group_location_privacy_overrides.deleteMany({
        where: { user_id: userId, group_id: groupId, routing_usage_override: false, visibility_override: null },
      });
      await tx.group_location_privacy_overrides.updateMany({
        where: { user_id: userId, group_id: groupId, routing_usage_override: false, visibility_override: { not: null } },
        data: { routing_usage_override: null, consent_at: null, policy_version: null },
      });
    }
  }

  async getStartingPoint(tx: Prisma.TransactionClient, userId: string, groupId?: string) {
    const row = await tx.default_starting_locations.findUnique({
      where: { user_id: userId },
      select: {
        saved_location_id: true,
        saved_locations_ref: { select: { id: true, ...coordinates, privacy_mode: true } },
        saved_places_ref: { select: { places_ref: { select: { id: true, ...coordinates } } } },
      },
    });
    const isPrivateForGroup = async (locationId: string, baseMode: string) => {
      if (baseMode === "private") return true;
      if (!groupId) return false;
      const perm = await tx.saved_location_group_permissions.findUnique({
        where: { saved_location_id_group_id: { saved_location_id: locationId, group_id: groupId } },
        select: { user_id: true, privacy_mode: true },
      });
      return perm?.user_id === userId && perm.privacy_mode === "private";
    };
    const explicit = row?.saved_locations_ref;
    if (explicit && typeof explicit.latitude === "number" && typeof explicit.longitude === "number" &&
        Number.isFinite(explicit.latitude) && Math.abs(explicit.latitude) <= 90 &&
        Number.isFinite(explicit.longitude) && Math.abs(explicit.longitude) <= 180) {
      if (await isPrivateForGroup(explicit.id, explicit.privacy_mode)) return null;
      return { saved_location: { latitude: explicit.latitude, longitude: explicit.longitude }, saved_place: null };
    }
    const candidates = await tx.saved_locations.findMany({
      where: { user_id: userId },
      orderBy: [{ created_at: "asc" }, { id: "asc" }],
      select: { id: true, latitude: true, longitude: true, privacy_mode: true },
    });
    const valid = candidates.filter(cand =>
      typeof cand.latitude === "number" && typeof cand.longitude === "number" &&
      Number.isFinite(cand.latitude) && Math.abs(cand.latitude) <= 90 &&
      Number.isFinite(cand.longitude) && Math.abs(cand.longitude) <= 180);
    const recovered = valid.find(cand => cand.privacy_mode !== "private");
    if (recovered) {
      if (await isPrivateForGroup(recovered.id, recovered.privacy_mode)) return null;
      return { saved_location: { latitude: recovered.latitude, longitude: recovered.longitude }, saved_place: null };
    }
    const place = row?.saved_places_ref?.places_ref;
    return place && (await discoverableCatalogIds(tx, [place.id])).has(place.id)
      ? { saved_location: null, saved_place: { places: place } }
      : null;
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
