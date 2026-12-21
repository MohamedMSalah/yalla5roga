import { Prisma } from "@prisma/client";
import { resolveBrand } from "./brand-resolution.js";
import { duplicateMatch, normalizedName } from "./import-normalization.js";
import { ConflictError, ValidationError } from "../../utils/errors.js";
import type { CreatePlaceInput } from "../../types/places/place.types.js";

export async function locatePlaceArea(tx: Prisma.TransactionClient, input: {
  latitude: number; longitude: number; areaId?: string; areaName?: string; governorateId?: string;
  requireBoundary?: boolean; lock?: boolean;
}) {
  const { latitude, longitude, areaId, areaName, governorateId } = input;
  const lock = input.lock === false ? Prisma.empty : Prisma.sql`FOR SHARE OF a,g,c`;
  if (input.requireBoundary) {
    const [verified] = await tx.$queryRaw<Array<{ id: string; country_id: string; timezone: string | null }>>`
      WITH p AS (SELECT ST_SetSRID(ST_MakePoint(${longitude}::float8,${latitude}::float8),4326) AS point)
      SELECT a.id,c.id AS country_id,coalesce(g.timezone,c.default_timezone) AS timezone
      FROM areas a JOIN governorates g ON g.id=a.governorate_id JOIN countries c ON c.id=g.country_id CROSS JOIN p
      WHERE c.is_active AND g.status='verified' AND a.status='verified'
        AND g.id=${governorateId ?? null}::uuid
        AND a.boundary && p.point AND ST_Covers(a.boundary,p.point)
        AND g.boundary && p.point AND ST_Covers(g.boundary,p.point)
        AND (c.boundary IS NULL OR ST_Covers(c.boundary,p.point))
        AND NOT EXISTS (
          SELECT 1 FROM governorates peer WHERE peer.country_id=g.country_id AND peer.id<>g.id
            AND peer.status='verified' AND peer.boundary && p.point AND ST_Covers(peer.boundary,p.point)
        )
        AND NOT EXISTS (
          SELECT 1 FROM areas peer WHERE peer.governorate_id=g.id AND peer.id<>a.id
            AND peer.status='verified' AND peer.boundary && p.point AND ST_Covers(peer.boundary,p.point)
            AND NOT (ST_Covers(peer.boundary,a.boundary) AND NOT ST_Equals(peer.boundary,a.boundary))
        )
      ${lock}`;
    return verified ?? null;
  }
  const name = areaName ? normalizedName(areaName) : null;
  const [area] = await tx.$queryRaw<Array<{ id: string; country_id: string; timezone: string | null }>>`
    WITH p AS (SELECT ST_SetSRID(ST_MakePoint(${longitude}::float8,${latitude}::float8),4326) AS point)
    SELECT a.id,c.id AS country_id,coalesce(g.timezone,c.default_timezone) AS timezone
    FROM areas a JOIN governorates g ON g.id=a.governorate_id JOIN countries c ON c.id=g.country_id CROSS JOIN p
    WHERE c.is_active AND g.status='verified' AND a.status='verified'
      AND (${areaId ?? null}::uuid IS NULL OR a.id=${areaId ?? null}::uuid)
      AND (${governorateId ?? null}::uuid IS NULL OR g.id=${governorateId ?? null}::uuid)
      AND (a.boundary IS NULL OR ST_Covers(a.boundary,p.point))
      AND (g.boundary IS NULL OR ST_Covers(g.boundary,p.point))
      AND (c.boundary IS NULL OR ST_Covers(c.boundary,p.point))
      AND (a.boundary IS NOT NULL OR ${areaId ?? null}::uuid IS NOT NULL OR a.normalized_name=${name} OR
        EXISTS (SELECT FROM area_aliases x WHERE x.area_id=a.id AND x.normalized_name=${name}))
    ORDER BY coalesce(a.normalized_name=${name},false) DESC,ST_Area(a.boundary) ASC NULLS LAST,a.id
    LIMIT 1 ${lock}`;
  return area ?? null;
}

export async function assertActiveCategory(tx: Prisma.TransactionClient, id?: string) {
  const category = id ? await tx.place_categories.findUnique({
    where: { id, is_active: true, category_groups_ref: { is_active: true } }, select: { id: true },
  }) : null;
  if (!category) throw new ValidationError("An active category_id is required");
  return category.id;
}

export async function assertBrandMarket(tx: Prisma.TransactionClient, brandId: string, countryId: string) {
  const market = await tx.brand_markets.findUnique({ where: {
    brand_id_country_id: { brand_id: brandId, country_id: countryId }, is_active: true, brands_ref: { is_active: true },
  }, select: { brand_id: true } });
  if (!market) throw new ValidationError("The brand is unavailable in this country");
}

export async function setPlaceBranch(tx: Prisma.TransactionClient, placeId: string, brandId: string | null) {
  await tx.$executeRaw`SELECT public.v2_set_place_branch(${placeId}::uuid, ${brandId}::uuid)`;
}

export async function prepareBranch(tx: Prisma.TransactionClient, input: CreatePlaceInput) {
  const { latitude, longitude, source_id } = input;
  if (latitude == null || longitude == null || !Number.isFinite(latitude) || !Number.isFinite(longitude))
    throw new ValidationError("A physical branch requires latitude and longitude");

  await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtext('places-branch-create'))`;
  const area = await locatePlaceArea(tx, { latitude, longitude, areaId: input.area_id, areaName: input.area ?? input.district });
  if (!area) throw new ValidationError("Select a verified area that covers the branch coordinates");

  if (source_id) {
    const identity = await tx.place_sources.findUnique({
      where: { source_id_object_type_external_id: { source_id: "manual", object_type: "place", external_id: source_id } },
      select: { place_id: true, places_ref: { select: { areas_ref: { select: { governorates_ref: { select: { country_id: true } } } } } } },
    });
    if (identity) {
      if (identity.places_ref.areas_ref.governorates_ref.country_id !== area.country_id)
        throw new ConflictError("The source identity belongs to another country");
      return { existingId: identity.place_id, area };
    }
  }

  const categoryId = await assertActiveCategory(tx, input.category_id);
  const threshold = Math.min(500, Math.max(1, Number(process.env.PLACES_DUPLICATE_DISTANCE_METERS) || 60));
  const bounds = threshold / 90000;
  const nearby = await tx.places.findMany({ where: {
    area_id: area.id,
    latitude: { gte: latitude - bounds, lte: latitude + bounds },
    longitude: { gte: longitude - bounds * 2, lte: longitude + bounds * 2 },
  }, take: 501 });
  const matches = nearby.filter(p => duplicateMatch({ ...input, latitude, longitude, category_id: categoryId }, p, threshold));
  if (matches.length > 1 || nearby.length > 500) throw new ConflictError("Branch identity is ambiguous and needs review");
  if (matches[0]) return { existingId: matches[0].id, area };

  let brandId = input.brand_id;
  if (brandId) await assertBrandMarket(tx, brandId, area.country_id);
  if (brandId === undefined && input.brand) {
    brandId = await resolveBrand(tx, area.country_id, input.brand, async () => {
      throw new ConflictError("Select a verified brand identity or provide an existing brand_id");
    });
  }
  return { area, brandId, fields: { area_id: area.id, category_id: categoryId,
    latitude, longitude, timezone: area.timezone } satisfies
      Pick<Prisma.placesUncheckedCreateInput, "area_id" | "category_id" | "latitude" | "longitude" | "timezone"> };
}
