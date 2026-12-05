import { Prisma, type place_budgets_budget_level } from "@prisma/client";
import { valhallaMaxRoundPositions } from "../../config/valhalla.js";
import type { MeetupPreferences } from "../../types/meetups/meetup-preferences.js";
import { AppError } from "../../utils/errors.js";

type Position = [longitude: number, latitude: number];
export type ReachableGeometry =
  | { type: "Polygon"; coordinates: Position[][] }
  | { type: "MultiPolygon"; coordinates: Position[][][] };

const catalogPrices: Record<MeetupPreferences["budgetLevels"][number], place_budgets_budget_level[]> = {
  AFFORDABLE: ["free", "budget"],
  MODERATE: ["moderate"],
  EXPENSIVE: ["expensive", "luxury"],
};

function invalidGeometry() {
  return new AppError(502, "Routing returned an invalid reachable region", "MEETUP_INVALID_REACHABLE_GEOMETRY");
}

function validateRegions(regions: readonly (readonly unknown[])[]) {
  let positions = 0;
  const checkRing = (ring: unknown) => {
    if (!Array.isArray(ring) || ring.length < 4) throw invalidGeometry();
    positions += ring.length;
    if (positions > valhallaMaxRoundPositions) {
      throw new AppError(503, "The reachable regions exceeded the processing limit", "MEETUP_GEOMETRY_LIMIT");
    }
    for (const point of ring) {
      if (!Array.isArray(point) || point.length !== 2 || !Number.isFinite(point[0]) || !Number.isFinite(point[1]) ||
          Math.abs(point[0]) > 180 || Math.abs(point[1]) > 90) throw invalidGeometry();
    }
    const first = ring[0], last = ring[ring.length - 1];
    if (first[0] !== last[0] || first[1] !== last[1]) throw invalidGeometry();
  };
  for (const features of regions) {
    if (!features.length) throw invalidGeometry();
    for (const feature of features) {
      if (typeof feature !== "object" || feature === null || !("type" in feature) || !("coordinates" in feature)) {
        throw invalidGeometry();
      }
      const polygons = feature.type === "Polygon" ? [feature.coordinates] :
        feature.type === "MultiPolygon" ? feature.coordinates : null;
      if (!Array.isArray(polygons) || !polygons.length) throw invalidGeometry();
      for (const polygon of polygons) {
        if (!Array.isArray(polygon) || !polygon.length) throw invalidGeometry();
        for (const ring of polygon) checkRing(ring);
      }
    }
  }
}

function meetupCatalogFilters(preferences: MeetupPreferences) {
  const country = preferences.countryId ? Prisma.sql`AND g.country_id = ${preferences.countryId}::uuid` : Prisma.empty;
  const governorates = preferences.governorateIds?.length
    ? Prisma.sql`AND g.id = ANY(${preferences.governorateIds}::uuid[])` : Prisma.empty;
  const legacyGovernorates = preferences.cityIds.length && !preferences.governorateIds?.length
    ? Prisma.sql`AND g.administrative_code = ANY(${preferences.cityIds}::text[])` : Prisma.empty;
  const areas = preferences.areaIds?.length ? Prisma.sql`AND a.id = ANY(${preferences.areaIds}::uuid[])` : Prisma.empty;
  const categories = preferences.categoryIds.length
    ? Prisma.sql`AND p.category_id = ANY(${preferences.categoryIds}::text[])` : Prisma.empty;
  const budgetLevels = preferences.budgetLevels.flatMap(level => catalogPrices[level]);
  const budgets = budgetLevels.length ? Prisma.sql`
    AND EXISTS (SELECT 1 FROM place_budgets b WHERE b.place_id=p.id AND b.currency='EGP'
      AND b.budget_level=ANY(${budgetLevels}::place_budgets_budget_level[]))` : Prisma.empty;
  const rating = preferences.minimumRating === null ? Prisma.empty : Prisma.sql`
    AND EXISTS (SELECT 1 FROM place_rating_statistics r WHERE r.place_id=p.id AND r.rating_count>0
      AND r.rating_sum::numeric / NULLIF(r.rating_count,0) >= ${preferences.minimumRating}::numeric)`;
  return Prisma.sql`
    p.operational_status IN ('open','unknown')
    AND EXISTS (SELECT 1 FROM place_eligibility_policies e WHERE e.country_id=g.country_id AND e.is_active
      AND jsonb_typeof(e.rules -> 'allowed_categories') = 'array'
      AND (e.rules -> 'allowed_categories') ? p.category_id)
    ${country} ${governorates} ${legacyGovernorates} ${areas} ${categories} ${budgets} ${rating}
  `;
}

function openingHoursSql(preferences: MeetupPreferences, evaluatedAt: Date) {
  if (!preferences.requireOpenAtMeetupTime) {
    return { clock: null, join: Prisma.empty, predicate: Prisma.empty };
  }
  const instant = preferences.plannedMeetupAt ?? evaluatedAt;
  return {
    // The fallback is evaluated only for venues outside the default Egypt time zone.
    clock: Prisma.sql`meetup_clocks AS MATERIALIZED (
      SELECT lower(name) AS zone, date_trunc('second',timezone(name,${instant}::timestamptz)) AS local_at
      FROM pg_timezone_names
    )`,
    join: Prisma.sql`CROSS JOIN LATERAL (
      SELECT CASE WHEN p.timezone IS NULL OR lower(p.timezone)='africa/cairo'
        THEN date_trunc('second',timezone('Africa/Cairo',${instant}::timestamptz))
        ELSE (SELECT local_at FROM meetup_clocks WHERE zone=lower(p.timezone) LIMIT 1)
      END AS local_at
    ) clock`,
    // Strict searches can discard venues with no open-day evidence before resolving local times.
    predicate: Prisma.sql`
      AND CASE WHEN
        EXISTS (SELECT 1 FROM place_opening_days d WHERE d.place_id=p.id AND d.day_status='open')
        OR EXISTS (SELECT 1 FROM place_opening_exceptions e WHERE e.place_id=p.id AND e.day_status='open')
      THEN clock.local_at IS NOT NULL AND EXISTS (
        SELECT 1 FROM (VALUES (0),(1)) shift(days_ago)
        LEFT JOIN place_opening_exceptions e ON e.place_id=p.id AND e.local_date=clock.local_at::date-shift.days_ago
        WHERE (shift.days_ago=0 OR NOT EXISTS (
          SELECT 1 FROM place_opening_exceptions today
          WHERE today.place_id=p.id AND today.local_date=clock.local_at::date
        )) AND EXISTS (
          SELECT 1 FROM (
            SELECT i.opens_at,i.closes_at,i.closes_next_day FROM place_exception_intervals i
            WHERE i.exception_id=e.id AND e.day_status='open'
            UNION ALL
            SELECT i.opens_at,i.closes_at,i.closes_next_day FROM place_opening_days d
            JOIN place_opening_intervals i ON i.place_id=d.place_id AND i.weekday=d.weekday
            WHERE e.id IS NULL AND d.place_id=p.id AND d.day_status='open'
              AND d.weekday=(ARRAY['monday','tuesday','wednesday','thursday','friday','saturday','sunday']::weekday[])
                [extract(isodow FROM clock.local_at::date-shift.days_ago)::integer]
          ) periods
          WHERE (shift.days_ago=0 AND clock.local_at::time>=periods.opens_at
              AND (periods.closes_next_day OR clock.local_at::time<periods.closes_at))
             OR (shift.days_ago=1 AND periods.closes_next_day AND clock.local_at::time<periods.closes_at)
        )
      ) ELSE false END`,
  };
}

export class MeetupSpatialRepository {
  async intersect(tx: Prisma.TransactionClient, participantRegions: readonly (readonly unknown[])[]): Promise<ReachableGeometry | null> {
    return (await this.resolve(tx, participantRegions, false)).shared;
  }

  async resolve(tx: Prisma.TransactionClient, participantRegions: readonly (readonly unknown[])[], includeRegions = true):
    Promise<{ shared: ReachableGeometry | null; regions: ReachableGeometry[] }> {
    if (!participantRegions.length) return { shared: null, regions: [] };
    validateRegions(participantRegions);
    const [row] = await tx.$queryRaw<Array<{
      geometry: ReachableGeometry | null; normalized: ReachableGeometry[] | null; invalid: boolean;
    }>>`
      WITH RECURSIVE parsed AS MATERIALIZED (
        SELECT region.ordinality AS participant, ST_SetSRID(ST_GeomFromGeoJSON((feature.value - 'crs')::text),4326) AS g
        FROM jsonb_array_elements(${JSON.stringify(participantRegions)}::jsonb) WITH ORDINALITY AS region(value,ordinality)
        CROSS JOIN LATERAL jsonb_array_elements(region.value) AS feature(value)
      ), polygons AS MATERIALIZED (
        SELECT participant, ST_CollectionExtract(CASE WHEN ST_IsValid(g,0) THEN g ELSE ST_MakeValid(g) END,3) AS g
        FROM parsed
      ), regions AS MATERIALIZED (
        SELECT participant, ST_UnaryUnion(ST_Collect(g)) AS g, bool_or(ST_IsEmpty(g)) AS invalid
        FROM polygons GROUP BY participant
      ), overlap AS (
        SELECT participant,g FROM regions WHERE participant=1
        UNION ALL
        SELECT regions.participant, ST_CollectionExtract(ST_Intersection(overlap.g,regions.g),3)
        FROM overlap JOIN regions ON regions.participant=overlap.participant+1
        WHERE NOT ST_IsEmpty(overlap.g)
      )
      SELECT (SELECT ST_AsGeoJSON(ST_ForcePolygonCCW(g),17,0)::jsonb FROM overlap
             WHERE participant=${participantRegions.length}::bigint AND NOT ST_IsEmpty(g) AND ST_IsValid(g,0)) AS geometry,
             CASE WHEN ${includeRegions} THEN (SELECT jsonb_agg(ST_AsGeoJSON(ST_ForcePolygonCCW(g),17,0)::jsonb
               ORDER BY participant) FROM regions WHERE NOT ST_IsEmpty(g)) END AS normalized,
             (SELECT bool_or(invalid OR NOT ST_IsValid(g,0)) FROM regions) OR
             EXISTS (SELECT 1 FROM overlap WHERE NOT ST_IsValid(g,0)) AS invalid
    `;
    if (!row || row.invalid) throw invalidGeometry();
    return { shared: row.geometry, regions: row.normalized ?? [] };
  }

  async candidateIds(tx: Prisma.TransactionClient, preferences: MeetupPreferences, geometry: ReachableGeometry | undefined,
    evaluatedAt: Date, options: { only?: readonly string[]; excluded?: readonly string[]; take: number }) {
    if (!geometry && !options.only?.length) return [];
    const hours = openingHoursSql(preferences, evaluatedAt);
    const region = geometry ? Prisma.sql`shared AS (SELECT ST_GeomFromGeoJSON(${JSON.stringify(geometry)}) AS geometry)` : null;
    const ctes = [region, hours.clock].filter(cte => cte !== null);
    const covers = geometry ? Prisma.sql`AND p.location && shared.geometry AND ST_Covers(shared.geometry,p.location)` : Prisma.empty;
    const only = options.only?.length ? Prisma.sql`AND p.id = ANY(${[...options.only]}::uuid[])` : Prisma.empty;
    const excluded = options.excluded?.length ? Prisma.sql`AND p.id <> ALL(${[...options.excluded]}::uuid[])` : Prisma.empty;
    return tx.$queryRaw<Array<{ id: string }>>`
      ${ctes.length ? Prisma.sql`WITH ${Prisma.join(ctes)}` : Prisma.empty}
      SELECT p.id FROM discoverable_places p
      JOIN areas a ON a.id=p.area_id JOIN governorates g ON g.id=a.governorate_id
      ${geometry ? Prisma.sql`CROSS JOIN shared` : Prisma.empty}
      ${hours.join}
      WHERE ${meetupCatalogFilters(preferences)} ${covers} ${only} ${excluded} ${hours.predicate}
      ORDER BY p.id LIMIT ${options.take}
    `;
  }

  async persistedCandidateIds(tx: Prisma.TransactionClient, preferences: MeetupPreferences,
    placeIds: readonly string[], calculationIds: readonly string[], evaluatedAt: Date, includeExpiredPins = false) {
    const hours = openingHoursSql(preferences, evaluatedAt);
    return tx.$queryRaw<Array<{ id: string; calculation_id: string }>>`
      ${hours.clock ? Prisma.sql`WITH ${hours.clock}` : Prisma.empty}
      SELECT p.id, r.calculation_id FROM meetup_recommendations r
      JOIN meetup_calculations c ON c.id=r.calculation_id
      JOIN discoverable_places p ON p.id=r.place_id
      JOIN areas a ON a.id=p.area_id JOIN governorates g ON g.id=a.governorate_id
      ${hours.join}
      WHERE r.calculation_id=ANY(${[...calculationIds]}::uuid[]) AND p.id=ANY(${[...placeIds]}::uuid[])
        AND r.ranking_details->'publishedPoint'=jsonb_build_object('latitude',p.latitude,'longitude',p.longitude)
        AND (
          (c.status IN ('ready','partial') AND c.shared_area IS NOT NULL AND p.location && c.shared_area AND ST_Covers(c.shared_area,p.location))
          OR (${includeExpiredPins} AND c.expires_at<=statement_timestamp() AND c.status IN ('ready','partial','stale'))
        )
        AND ${meetupCatalogFilters(preferences)} ${hours.predicate}
      ORDER BY p.id,r.calculation_id
    `;
  }
}
