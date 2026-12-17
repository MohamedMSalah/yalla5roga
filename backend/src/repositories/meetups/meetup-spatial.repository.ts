import { Prisma, type place_budgets_budget_level } from "@prisma/client";
import type { MeetupLocationPoint } from "../../types/meetups/meetup-session.js";
import type { MeetupPreferences } from "../../types/meetups/meetup-preferences.js";
import { meetupOptimizationPolicyVersion } from "../../types/meetups/meetup-result.js";

type Position = [longitude: number, latitude: number];
export type SharedAreaGeometry =
  | { type: "Polygon"; coordinates: Position[][] }
  | { type: "MultiPolygon"; coordinates: Position[][][] };

export type GeographicArea = {
  origins: readonly MeetupLocationPoint[];
  radiusMeters: number;
};

type GeographicCandidateRow = { id: string; meters: number[] };

function originsSql(origins: GeographicArea["origins"]) {
  return Prisma.sql`SELECT ordinality, ST_SetSRID(ST_MakePoint(longitude,latitude),4326) AS point
    FROM unnest(${origins.map(point => point.longitude)}::float8[], ${origins.map(point => point.latitude)}::float8[])
    WITH ORDINALITY AS input(longitude,latitude,ordinality)`;
}

const catalogPrices: Record<MeetupPreferences["budgetLevels"][number], place_budgets_budget_level[]> = {
  AFFORDABLE: ["free", "budget"],
  MODERATE: ["moderate"],
  EXPENSIVE: ["expensive", "luxury"],
};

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
  async coveringRadius(tx: Prisma.TransactionClient, points: GeographicArea["origins"]) {
    const [row] = await tx.$queryRaw<Array<{ radius: number }>>`
      WITH origins AS (${originsSql(points)}),
      center AS (SELECT ST_Centroid(ST_Collect(point)::geography) AS point FROM origins)
      SELECT coalesce(max(ST_Distance(origins.point::geography, center.point)),0) AS radius
      FROM origins CROSS JOIN center
    `;
    return row.radius;
  }

  async geographicCandidates(tx: Prisma.TransactionClient, preferences: MeetupPreferences, area: GeographicArea,
    evaluatedAt: Date, excludedIds: readonly string[], take: number) {
    const { radiusMeters, origins } = area;
    const hours = openingHoursSql(preferences, evaluatedAt);
    const [result] = await tx.$queryRaw<Array<{ geometry: SharedAreaGeometry | null; rows: GeographicCandidateRow[] }>>`
      WITH origins AS MATERIALIZED (${originsSql(origins)}),
      -- The conservative bounds preserve the geometry index. Geography distances
      -- below enforce the exact equal-radius constraint for every origin.
      extents AS (
        SELECT ST_X(point) AS x, ST_Y(point) AS y, ${radiusMeters}::float8 / 110000 AS dy,
          ${radiusMeters}::float8 / (110000 * cos(radians(least(89.99,
            abs(ST_Y(point)) + ${radiusMeters}::float8 / 110000)))) AS dx
        FROM origins
      ), bounds AS (
        SELECT max(CASE WHEN abs(y)+dy>=90 OR abs(x)+dx>=180 THEN -180 ELSE x-dx END) AS xmin,
          min(CASE WHEN abs(y)+dy>=90 OR abs(x)+dx>=180 THEN 180 ELSE x+dx END) AS xmax,
          greatest(-90,max(y-dy)) AS ymin, least(90,min(y+dy)) AS ymax
        FROM extents
      ), shared AS (
        SELECT ST_MakeEnvelope(xmin,ymin,xmax,ymax,4326) AS box FROM bounds WHERE xmin<xmax AND ymin<ymax
      )${hours.clock ? Prisma.sql`, ${hours.clock}` : Prisma.empty},
      -- discoverable_places already projects the indexed places.location.
      -- Bound and authorize each candidate once, before distance aggregation.
      spatial_candidates AS MATERIALIZED (
        SELECT p.id, p.location
        FROM discoverable_places p
        JOIN areas a ON a.id=p.area_id JOIN governorates g ON g.id=a.governorate_id
        CROSS JOIN shared
        ${hours.join}
        WHERE p.location && shared.box AND ${meetupCatalogFilters(preferences)} ${hours.predicate}
          AND p.id <> ALL(${[...excludedIds]}::uuid[])
      ),
      measured AS (
        SELECT spatial.id, distances.meters, distances.farthest, distances.average
        FROM spatial_candidates spatial
        CROSS JOIN LATERAL (
          SELECT array_agg(meters ORDER BY ordinality) AS meters, max(meters) AS farthest, avg(meters) AS average
          -- Keep one spheroidal measurement per pair for all three aggregates.
          FROM (SELECT ordinality, ST_Distance(spatial.location::geography, point::geography) AS meters
                FROM origins OFFSET 0) d
        ) distances
        WHERE distances.farthest <= ${radiusMeters}
      ), ranked AS (
        SELECT id, meters, farthest, average FROM measured ORDER BY farthest, average, id LIMIT ${take}
      )
      SELECT
        (SELECT ST_AsGeoJSON(ST_ForcePolygonCCW(
          CASE WHEN ${origins.length}::int=1 THEN (SELECT ST_Buffer(point::geography,${radiusMeters}::float8,24)::geometry FROM origins)
          ELSE box END),17,0)::jsonb FROM shared) AS geometry,
        coalesce((SELECT jsonb_agg(jsonb_build_object('id',id,'meters',meters) ORDER BY farthest,average,id) FROM ranked),'[]'::jsonb) AS rows
    `;
    return result;
  }

  async candidateIds(tx: Prisma.TransactionClient, preferences: MeetupPreferences, geometry: SharedAreaGeometry | undefined,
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
          (c.status IN ('ready','partial') AND (
            c.optimization_policy_version=${meetupOptimizationPolicyVersion}
            OR (c.shared_area IS NOT NULL AND p.location && c.shared_area AND ST_Covers(c.shared_area,p.location))
          ))
          OR (${includeExpiredPins} AND c.expires_at<=statement_timestamp() AND c.status IN ('ready','partial','stale'))
        )
        AND ${meetupCatalogFilters(preferences)} ${hours.predicate}
      ORDER BY p.id,r.calculation_id
    `;
  }
}
