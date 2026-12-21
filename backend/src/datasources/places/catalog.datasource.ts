import { Prisma } from "@prisma/client";
import { prisma } from "../../config/database.js";
import { catalogQuerySchema, type CatalogQuery } from "../../validators/places/catalog.validator.js";
import { nearbySearchBounds } from "../../services/places/nearby-search-bounds.js";
import { decodeCatalogCursor, encodeCatalogCursor } from "../../services/places/catalog-cursor.js";
import { BayesianRatingService } from "../../services/places/bayesian-rating.service.js";
import { ConflictError } from "../../utils/errors.js";
import type { ratingStatistics } from "../../repositories/places/place-rating-statistics.repository.js";
import { catalogSyncRun } from "../../services/places/bulk-sync.js";

type CatalogPlaceRow = {
  id: string | null;
  name: string;
  name_ar: string | null;
  name_en: string | null;
  branch_id: string;
  branch_name: string | null;
  brand_id: string | null;
  brand_name: string | null;
  branch_count: number;
  area_id: string;
  governorate_id: string;
  country_id: string;
  category_id: string;
  category_icon: string;
  map_pin_asset_key: string;
  latitude: number;
  longitude: number;
  vibes: string[];
  distance_km: number | null;
  updated_at: Date;
  cursor_updated_at: string;
  cursor_rating_score?: string;
  ranking_count?: number;
  ranking_version?: string;
  rating_ranking_available?: boolean;
  rating_row?: Parameters<typeof ratingStatistics>[0];
} & Record<string, unknown>;

const activeVenue = Prisma.sql`p.operational_status IN ('open','unknown')`;
const classifyVibe = Prisma.sql`CASE
  WHEN k.category_group_id = 'food_drinks' THEN 'food'
  WHEN k.category_group_id = 'outdoor' THEN 'outdoor'
  WHEN k.id IN ('cinema','cinemas','movie_theater') THEN 'movie'
  ELSE 'activity' END`;
const publicImageFields = Prisma.sql`coalesce(m.external_url, 'media://' || m.id::text) AS image_url,
  coalesce(i.caption_en, i.caption_ar) AS caption, i.image_role, i.sort_order, i.id, i.media_asset_id`;
const publicImageStatus = Prisma.sql`i.publication_status='published' AND i.identity_status='verified'
  AND m.visibility='public' AND m.status='ready'`;
const availableRights = Prisma.sql`r.rights_status='approved' AND r.availability_status='available'`;
const creditDetails = Prisma.sql`jsonb_build_object('provider',r.provider,'source_url',r.source_url,'license',r.license,
  'license_url',r.license_url,'attribution',r.attribution)`;
const hourDetails = Prisma.sql`jsonb_build_object('day', h.weekday, 'opens_at', i.opens_at, 'closes_at', i.closes_at,
  'is_closed', h.day_status='closed', 'closes_next_day', i.closes_next_day)`;
const priceDetails = Prisma.sql`jsonb_build_object('label', pr.label, 'amount', pr.amount::text,
  'currency', pr.currency, 'pricing_unit', pr.pricing_unit)`;
const approvedImages = Prisma.sql`
  SELECT ${publicImageFields}
  FROM place_images i JOIN media_assets m ON m.id=i.media_asset_id
  WHERE i.place_id=p.id AND ${publicImageStatus} AND EXISTS (
      SELECT FROM media_provenance r WHERE r.media_asset_id=m.id AND ${availableRights}
    )`;
export const coverImage = Prisma.sql`LEFT JOIN LATERAL (
  ${approvedImages} ORDER BY image_role, sort_order, id LIMIT 1
) image ON true`;
export const publicBrandLogo = Prisma.sql`(SELECT coalesce(m.external_url, 'media://' || m.id::text)
  FROM brand_assets x JOIN media_assets m ON m.id=x.media_asset_id
  WHERE x.brand_id=b.id AND x.country_id IS NULL AND x.asset_type='logo'
    AND x.is_active AND x.identity_status='verified' AND m.status='ready' AND m.visibility='public'
    AND EXISTS (SELECT FROM media_provenance r WHERE r.media_asset_id=m.id AND ${availableRights})
  ORDER BY x.locale NULLS FIRST, x.id LIMIT 1)`;
const publicPlaceDetails = Prisma.sql`
  ,coalesce((SELECT jsonb_agg(jsonb_build_object('image_url', i.image_url, 'caption', i.caption, 'credit', (
    SELECT ${creditDetails} FROM media_provenance r WHERE r.media_asset_id=i.media_asset_id AND ${availableRights}
      ORDER BY r.checked_at DESC NULLS LAST,r.id LIMIT 1))
    ORDER BY i.image_role, i.sort_order, i.id) FROM (${approvedImages}) i),'[]'::jsonb) AS place_images
  ,coalesce((SELECT jsonb_agg(${hourDetails} ORDER BY h.weekday,i.opens_at,i.id)
    FROM place_opening_days h LEFT JOIN place_opening_intervals i USING(place_id,weekday)
    WHERE h.place_id=p.id AND (h.day_status='closed' OR i.id IS NOT NULL)),'[]'::jsonb) AS place_hours
  ,coalesce((SELECT jsonb_agg(${priceDetails} ORDER BY pr.label,pr.id)
    FROM place_prices pr WHERE pr.place_id=p.id),'[]'::jsonb) AS place_prices
`;

/** Resolve relations for a snapshot page in sets to avoid scanning media rights and prices per venue. */
export const publicCatalogDetailPage = Prisma.sql`, public_images AS MATERIALIZED (
  SELECT i.place_id, ${publicImageFields} FROM place_images i
  JOIN page p ON p.id=i.place_id JOIN media_assets m ON m.id=i.media_asset_id WHERE ${publicImageStatus}
), public_credits AS (
  SELECT DISTINCT ON (r.media_asset_id) r.media_asset_id, ${creditDetails} AS credit FROM media_provenance r
  WHERE ${availableRights} AND r.media_asset_id IN (SELECT media_asset_id FROM public_images)
  ORDER BY r.media_asset_id,r.checked_at DESC NULLS LAST,r.id
), catalog_galleries AS (
  SELECT i.place_id,jsonb_agg(jsonb_build_object('image_url',i.image_url,'caption',i.caption,'credit',r.credit)
    ORDER BY i.image_role,i.sort_order,i.id) AS photos FROM public_images i
  JOIN public_credits r USING (media_asset_id) GROUP BY i.place_id
), catalog_hours AS (
  SELECT h.place_id,jsonb_agg(${hourDetails} ORDER BY h.weekday,i.opens_at,i.id) AS hours
  FROM place_opening_days h JOIN page p ON p.id=h.place_id
  LEFT JOIN place_opening_intervals i ON i.place_id=h.place_id AND i.weekday=h.weekday
  WHERE h.day_status='closed' OR i.id IS NOT NULL GROUP BY h.place_id
), catalog_prices AS (
  SELECT pr.place_id,jsonb_agg(${priceDetails} ORDER BY pr.label,pr.id) AS prices
  FROM place_prices pr JOIN page p ON p.id=pr.place_id GROUP BY pr.place_id
)`;
const recommendationFields = Prisma.sql`p.id,p.name,p.name_ar,p.name_en,a.name_en AS area,
  ${classifyVibe} AS vibe,coalesce(image.image_url,'') AS cover_image_url`;
const recommendationJoins = Prisma.sql`
  JOIN areas a ON a.id=p.area_id JOIN place_categories k ON k.id=p.category_id ${coverImage}`;

/** All predicates run in PostgreSQL; JSON relations are aggregated only for the page. */
export class CatalogDatasource {
  constructor(private readonly db: Prisma.TransactionClient = prisma) {}

  recommendations(limit: number) {
    const pivot = crypto.randomUUID();
    return this.db.$queryRaw<Array<Record<string, unknown>>>`
      WITH head AS MATERIALIZED (
        SELECT id, name, name_ar, name_en, area_id, category_id
        FROM discoverable_places p WHERE ${activeVenue} AND id >= ${pivot}::uuid
        ORDER BY id LIMIT ${limit}
      ), sample AS (
        SELECT * FROM head
        UNION ALL
        (SELECT id, name, name_ar, name_en, area_id, category_id
         FROM discoverable_places p WHERE ${activeVenue} AND id < ${pivot}::uuid
         ORDER BY id LIMIT (${limit}::int - (SELECT count(*)::int FROM head)))
      )
      SELECT ${recommendationFields} FROM sample p ${recommendationJoins} ORDER BY (p.id < ${pivot}::uuid),p.id`;
  }

  nearbyRecommendations(limit: number, lat: number, lng: number) {
    const bounds = nearbySearchBounds(lat, lng, 5);
    const longitude = bounds.longitudes.length
      ? Prisma.sql`AND (${Prisma.join(bounds.longitudes.map(([west, east]) =>
          Prisma.sql`longitude BETWEEN ${west}::float8 AND ${east}::float8`), " OR ")})`
      : Prisma.empty;
    return this.db.$queryRaw<Array<Record<string, unknown>>>`
      WITH candidates AS MATERIALIZED (
        SELECT id,name,name_ar,name_en,area_id,category_id FROM discoverable_places p
        WHERE ${activeVenue}
          AND latitude BETWEEN ${bounds.latitude[0]}::float8 AND ${bounds.latitude[1]}::float8
          ${longitude}
          AND longitude IS NOT NULL
          AND sin(radians(latitude-${lat}::float8)/2)^2 +
            cos(radians(${lat}::float8))*cos(radians(latitude)) *
            sin(radians(longitude-${lng}::float8)/2)^2 <= sin(5.0/12742)^2
        LIMIT 96
      ), sample AS MATERIALIZED (
        SELECT candidates.*,random() AS sample_order FROM candidates
        ORDER BY sample_order LIMIT ${limit}
      )
      SELECT ${recommendationFields} FROM sample p ${recommendationJoins} ORDER BY p.sample_order`;
  }

  async syncHistory(limit: number, offset: number) {
    const rows = await this.db.place_sync_runs.findMany({
      take: limit,
      skip: offset,
      orderBy: [{ created_at: "desc" }, { id: "desc" }],
    });
    return rows.map(catalogSyncRun);
  }
  async brand(id: string) {
    const [brand] = await this.db.$queryRaw<Array<Record<string, unknown>>>`
      SELECT b.id,b.name,b.name_en,b.name_ar,b.normalized_name,b.description,b.website,b.created_at,b.updated_at,
        (SELECT count(*)::int FROM branches br JOIN discoverable_places p ON p.id=br.place_id
          JOIN areas a ON a.id=p.area_id
          JOIN governorates g ON g.id=a.governorate_id
          JOIN brand_markets m ON m.brand_id=b.id AND m.country_id=g.country_id AND m.is_active
          WHERE br.brand_id=b.id AND ${activeVenue}) AS branch_count,
        coalesce((SELECT jsonb_agg(jsonb_build_object('name', a.name) ORDER BY a.name)
          FROM brand_aliases a WHERE a.brand_id=b.id),'[]'::jsonb) AS aliases,
        ${publicBrandLogo} AS logo_url
      FROM brands b WHERE b.id=${id}::uuid AND b.is_active AND EXISTS (
        SELECT FROM brand_markets m JOIN countries c ON c.id=m.country_id
        WHERE m.brand_id=b.id AND m.is_active AND c.is_active
      )`;
    return brand ?? null;
  }
  async byId(id: string) {
    return (await this.byIds([id]))[0] ?? null;
  }
  async byIds(ids: string[]) {
    if (!ids.length) return [];
    const query = catalogQuerySchema.parse({ details: "true", sort: "id" });
    return (await this.list({ ...query, limit: ids.length }, false, ids)).places;
  }
  async list(q: CatalogQuery, markers = false, placeIds?: string[]) {
    const conditions: Prisma.Sql[] = [placeIds ? Prisma.sql`p.id IN (${Prisma.join(placeIds.map(id => Prisma.sql`${id}::uuid`))})`
      : q.status === "active" ? activeVenue
      : q.status === "temporarily_closed" ? Prisma.sql`p.operational_status='temporarily_closed'`
        : Prisma.sql`false`];
    if (q.brand_id) conditions.push(Prisma.sql`b.id=${q.brand_id}::uuid`);
    if (q.country_id) conditions.push(Prisma.sql`g.country_id=${q.country_id}::uuid`);
    if (q.governorate_id) conditions.push(Prisma.sql`g.id=${q.governorate_id}::uuid`);
    if (q.area_id) conditions.push(Prisma.sql`p.area_id=${q.area_id}::uuid`);
    if (q.featured === "true") conditions.push(Prisma.sql`p.featured=true`);
    if (q.vibe) conditions.push(Prisma.sql`${classifyVibe}=${q.vibe}`);
    if (q.categories.length)
      conditions.push(
        Prisma.sql`p.category_id IN (${Prisma.join(q.categories)})`,
      );
    // OR within each dimension; AND between categories, vibes, search and distance.
    if (q.vibes.length)
      conditions.push(
        Prisma.sql`EXISTS(SELECT 1 FROM place_vibes pv JOIN vibes v ON v.id=pv.vibe_id WHERE pv.place_id=p.id AND v.is_active=true AND pv.vibe_id IN (${Prisma.join(q.vibes)}))`,
      );
    if (q.search) {
      const term = `%${q.search.replace(/[\\%_]/g, "\\$&")}%`;
      conditions.push(
        Prisma.sql`(p.name ILIKE ${term} OR p.name_ar ILIKE ${term} OR p.name_en ILIKE ${term}
          OR a.name_en ILIKE ${term} OR a.name_ar ILIKE ${term} OR g.name_en ILIKE ${term} OR g.name_ar ILIKE ${term}
          OR p.address ILIKE ${term} OR b.name ILIKE ${term}
          OR EXISTS (SELECT FROM brand_aliases ba WHERE ba.brand_id=b.id AND ba.name ILIKE ${term}))`,
      );
    }
    if (q.bbox) {
      const [west, south, east, north] = q.bbox;
      const longitude = west! < east!
        ? Prisma.sql`p.longitude BETWEEN ${west}::float8 AND ${east}::float8`
        : Prisma.sql`(p.longitude >= ${west}::float8 OR p.longitude <= ${east}::float8)`;
      conditions.push(
        Prisma.sql`${longitude} AND p.latitude BETWEEN ${south}::float8 AND ${north}::float8`,
      );
      if (west! < east!) conditions.push(Prisma.sql`
        p.location && ST_MakeEnvelope(${west}::float8,${south}::float8,${east}::float8,${north}::float8,4326)`);
    }
    let distance = Prisma.sql`NULL::float8`;
    if (q.lat !== undefined && q.lng !== undefined) {
      distance = Prisma.sql`6371.0088*2*asin(least(1.0,sqrt(power(sin(radians(p.latitude-${q.lat}::float8)/2),2)+cos(radians(${q.lat}::float8))*cos(radians(p.latitude))*power(sin(radians(p.longitude-${q.lng}::float8)/2),2))))`;
      conditions.push(
        Prisma.sql`p.latitude IS NOT NULL AND p.longitude IS NOT NULL`,
      );
      if (q.radiusKm !== undefined) {
        const bounds = nearbySearchBounds(q.lat, q.lng, q.radiusKm);
        conditions.push(
          Prisma.sql`p.latitude BETWEEN ${bounds.latitude[0]}::float8 AND ${bounds.latitude[1]}::float8`,
        );
        if (bounds.longitudes.length)
          conditions.push(
            Prisma.sql`(${Prisma.join(
              bounds.longitudes.map(
                ([min, max]) =>
                  Prisma.sql`p.longitude BETWEEN ${min}::float8 AND ${max}::float8`,
              ),
              " OR ",
            )})`,
          );
        conditions.push(Prisma.sql`${distance}<=${q.radiusKm}::float8`);
      }
    }
    const bayesian = q.sort === "top_rated" ? new BayesianRatingService() : null;
    const filterRatings = q.minRating !== undefined || !q.includeUnrated;
    const ratingJoin = bayesian || filterRatings
      ? Prisma.sql`LEFT JOIN place_rating_statistics r ON r.place_id=p.id` : Prisma.empty;
    const rankingJoin = bayesian ? Prisma.sql`
      CROSS JOIN rating_prior prior
      CROSS JOIN LATERAL (SELECT coalesce(${bayesian.scoreSql(
        Prisma.sql`r.rating_sum`, Prisma.sql`r.rating_count`,
        Prisma.sql`prior.rating_sum`, Prisma.sql`prior.rating_count`,
      )}, 0) AS score, coalesce(r.rating_count, 0) AS count) ranking`
      : Prisma.empty;
    if (filterRatings) conditions.push(Prisma.sql`r.rating_count > 0`);
    if (q.minRating !== undefined) {
      conditions.push(Prisma.sql`r.rating_sum >= r.rating_count * ${q.minRating.toString()}::numeric`);
    }
    const cursor = decodeCatalogCursor(q);
    if (cursor) {
      if (cursor.rating) {
        conditions.push(Prisma.sql`prior.version = ${cursor.rating.version}
          AND (-ranking.score, -ranking.count, p.id) >
            (-${cursor.value}::numeric, -${cursor.rating.count}::int, ${cursor.id}::uuid)`);
      } else if (q.sort === "id") conditions.push(Prisma.sql`p.id > ${cursor.id}::uuid`);
      else if (q.sort === "updated") conditions.push(Prisma.sql`p.updated_at <= ${cursor.value}::timestamptz AND (p.updated_at < ${cursor.value}::timestamptz OR p.id > ${cursor.id}::uuid)`);
      else if (q.sort === "name") conditions.push(Prisma.sql`(p.name > ${cursor.value} OR (p.name = ${cursor.value} AND p.id > ${cursor.id}::uuid))`);
      else conditions.push(Prisma.sql`(${distance} > ${cursor.value}::float8 OR (${distance} = ${cursor.value}::float8 AND p.id > ${cursor.id}::uuid))`);
    }
    const where = Prisma.join(conditions, " AND ");
    const order =
      bayesian ? Prisma.sql`ranking_score DESC, ranking_count DESC, p.id ASC`
        : q.sort === "id" ? Prisma.sql`p.id ASC` : q.sort === "distance"
        ? Prisma.sql`distance_km ASC,p.id ASC`
        : q.sort === "name"
          ? Prisma.sql`p.name ASC,p.id ASC`
          : Prisma.sql`p.updated_at DESC,p.id ASC`;
    const markerFields = Prisma.sql`p.id,p.name,p.name_ar,p.name_en,p.latitude,p.longitude,p.category_id,p.updated_at`;
    const compact = !markers && q.compact === "true" && q.details !== "true";
    const cardFields = Prisma.sql`p.area,p.vibe,p.status,p.address,budget.budget_level AS price_level`;
    const branchHours = q.brand_id ? Prisma.sql`CASE WHEN EXISTS (
        SELECT FROM place_opening_exceptions e WHERE e.place_id=p.id
          AND e.local_date=timezone(coalesce(p.timezone,'Africa/Cairo'),now())::date
      ) THEN (
        SELECT string_agg(to_char(i.opens_at,'HH24:MI') || ' – ' || to_char(i.closes_at,'HH24:MI'), ', ' ORDER BY i.opens_at)
        FROM place_opening_exceptions e JOIN place_exception_intervals i ON i.exception_id=e.id
        WHERE e.place_id=p.id AND e.local_date=timezone(coalesce(p.timezone,'Africa/Cairo'),now())::date
          AND e.day_status='open'
      ) ELSE (
        SELECT string_agg(to_char(i.opens_at,'HH24:MI') || ' – ' || to_char(i.closes_at,'HH24:MI'), ', ' ORDER BY i.opens_at)
        FROM place_opening_days d JOIN place_opening_intervals i
          ON i.place_id=d.place_id AND i.weekday=d.weekday
        WHERE d.place_id=p.id AND d.day_status='open' AND d.weekday=
          (ARRAY['monday','tuesday','wednesday','thursday','friday','saturday','sunday']::weekday[])
          [extract(isodow FROM timezone(coalesce(p.timezone,'Africa/Cairo'),now()))::integer]
      ) END` : Prisma.sql`NULL::text`;
    const catalogFields = compact ? cardFields : Prisma.sql`${cardFields},p.description,
      budget.min_per_person::text AS price_min,budget.max_per_person::text AS price_max,
      coalesce(budget.currency,p.default_currency) AS currency,
      p.featured,true AS is_active,p.city,p.district,p.phone,p.website,${branchHours} AS opening_hours,
      source.updated_at AS last_synced_at,source.last_seen_at,p.created_at`;
    const pageDetails = markers ? Prisma.empty : Prisma.sql`,
      a.name_en AS area,${classifyVibe} AS vibe,p.address,coalesce(p.description,'') AS description,p.featured,
      g.name_en AS city,a.name_en AS district,p.phone,p.website,p.created_at,
      CASE WHEN p.operational_status='temporarily_closed' THEN 'temporarily_closed' ELSE 'active' END AS status`;
    const fields = markers ? markerFields : Prisma.sql`${markerFields},
      ${catalogFields},
      coalesce(image.image_url,'') AS cover_image_url
      ${compact ? Prisma.empty : Prisma.sql`,coalesce(source.source_id,'manual') AS source,
        source.external_id AS source_id,source.object_type AS source_type,
        coalesce(image.image_url,'') AS image_url`}`;
    const sourceJoin = compact || markers ? Prisma.empty : Prisma.sql`
      LEFT JOIN LATERAL (
        SELECT source_id,object_type,external_id,last_seen_at,updated_at
        FROM place_sources WHERE place_id=p.id AND source_status='active'
        ORDER BY (source_id='overture') DESC,source_id,object_type,external_id LIMIT 1
      ) source ON true`;
    const details = !markers && q.details === "true" ? publicPlaceDetails : Prisma.empty;
    const rows = await this.db.$queryRaw<CatalogPlaceRow[]>
    `WITH ${bayesian ? Prisma.sql`rating_prior AS MATERIALIZED (${bayesian.globalStatisticsSql()}),` : Prisma.empty}
      page AS MATERIALIZED (
        SELECT ${markerFields},p.branch_name,b.id AS brand_id,b.name AS brand_name,
          ${q.details === "true" && !markers ? Prisma.sql`${publicBrandLogo} AS brand_logo_url,
            (b.verification_status='verified') AS brand_verified,` : Prisma.empty}
          p.area_id,g.id AS governorate_id,g.country_id,c.default_currency,k.icon_key AS category_icon,k.map_pin_asset_key,p.timezone,
          g.name_en AS governorate_name_en,g.name_ar AS governorate_name_ar,
          ${distance} AS distance_km${pageDetails}
          ${bayesian ? Prisma.sql`,ranking.score AS ranking_score, ranking.count AS ranking_count` : Prisma.empty}
        FROM discoverable_places p JOIN areas a ON a.id=p.area_id
        JOIN governorates g ON g.id=a.governorate_id JOIN countries c ON c.id=g.country_id
        JOIN place_categories k ON k.id=p.category_id
        LEFT JOIN branches br ON br.place_id=p.id
        LEFT JOIN brand_markets m ON m.brand_id=br.brand_id AND m.country_id=g.country_id AND m.is_active
        LEFT JOIN brands b ON b.id=m.brand_id AND b.is_active
        ${ratingJoin} ${rankingJoin}
        WHERE ${where} ORDER BY ${order} LIMIT ${q.limit + 1} OFFSET ${q.offset}
      ), brand_summaries AS MATERIALIZED (
        SELECT br.brand_id,count(*)::int AS branch_count
        FROM branches br JOIN discoverable_places p ON p.id=br.place_id
        JOIN areas a ON a.id=p.area_id JOIN governorates g ON g.id=a.governorate_id
        JOIN brand_markets m ON m.brand_id=br.brand_id AND m.country_id=g.country_id AND m.is_active
        WHERE ${activeVenue} AND br.brand_id IN (SELECT brand_id FROM page)
        GROUP BY br.brand_id
      )
      SELECT ${fields},p.id AS branch_id,p.branch_name,p.brand_id,
      p.brand_name,coalesce(b.branch_count,0) AS branch_count,p.area_id,p.governorate_id,p.country_id,p.map_pin_asset_key,
      p.governorate_name_en,p.governorate_name_ar,
      ${q.details === "true" && !markers ? Prisma.sql`p.brand_logo_url,p.brand_verified,translations.description_ar,translations.description_en,` : Prisma.empty}
      ${compact || markers ? Prisma.empty : Prisma.sql`coalesce(source.source_id,'manual') || ':' ||
        coalesce(source.object_type,'') AS external_source,source.external_id AS external_place_id,`}
      to_char(p.updated_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"') AS cursor_updated_at,p.distance_km,
      coalesce((SELECT jsonb_agg(pv.vibe_id ORDER BY pv.vibe_id) FROM place_vibes pv JOIN vibes v ON v.id=pv.vibe_id WHERE pv.place_id=p.id AND v.is_active),'[]'::jsonb) AS vibes,
      p.category_icon,
      ${compact || markers ? Prisma.sql`NULL::jsonb` : Prisma.sql`(SELECT jsonb_build_object(
        'id',c.id,'name_en',c.name_en,'name_ar',c.name_ar,'icon',c.icon_key,'map_pin_asset_key',c.map_pin_asset_key,
        'group_id',c.category_group_id,'sort_order',c.sort_order,'is_active',c.is_active)
        FROM place_categories c WHERE c.id=p.category_id)`} AS category ${details}
      ${markers ? Prisma.empty : Prisma.sql`,to_jsonb(s) AS rating_row`}
      ${bayesian ? Prisma.sql`,p.ranking_score::text AS cursor_rating_score, p.ranking_count,
        g.version AS ranking_version, g.rating_count > 0 AS rating_ranking_available` : Prisma.empty}
      FROM page p LEFT JOIN brand_summaries b ON b.brand_id=p.brand_id
      ${q.details === "true" && !markers ? Prisma.sql`JOIN places translations ON translations.id=p.id` : Prisma.empty}
      ${markers ? Prisma.empty : Prisma.sql`LEFT JOIN place_budgets budget ON budget.place_id=p.id`}
      ${markers ? Prisma.empty : Prisma.sql`LEFT JOIN place_rating_statistics s ON s.place_id=p.id`}
      ${bayesian ? Prisma.sql`RIGHT JOIN rating_prior g ON true` : Prisma.empty}
      ${sourceJoin} ${markers ? Prisma.empty : coverImage} ORDER BY ${order}`;
    if (cursor?.rating && cursor.rating.version !== rows[0]?.ranking_version) {
      throw new ConflictError("Place ratings or prior changed. Restart pagination.");
    }
    // The prior still returns one row when the selected area or filters match nothing.
    const places = rows.filter((row): row is CatalogPlaceRow & { id: string } => row.id !== null);
    const hasMore = places.length > q.limit;
    return {
      places: places.slice(0, q.limit).map(({
        cursor_updated_at, cursor_rating_score, ranking_count, ranking_version,
        rating_ranking_available, ...row
      }) => row),
      pagination: {
        limit: q.limit,
        offset: q.offset,
        has_more: hasMore,
        next_offset: hasMore ? q.offset + q.limit : null,
        next_cursor: hasMore && places[q.limit - 1] ? encodeCatalogCursor(q, places[q.limit - 1]!) : null,
        ...(bayesian && { rating_ranking_available: rows[0]?.rating_ranking_available === true }),
      },
    };
  }
  async geojson(q: CatalogQuery) {
    const result = await this.list(q, true);
    return { collection: { type: "FeatureCollection", features: result.places.filter((p) => Number.isFinite(p.latitude) && Number.isFinite(p.longitude)).map((p) => ({
      type: "Feature", id: p.id, geometry: { type: "Point", coordinates: [p.longitude, p.latitude] },
      properties: { place_id: p.id, branch_id: p.id, brand_id: p.brand_id, brand_name: p.brand_name,
        branch_name: p.branch_name, branch_count: p.branch_count, name: p.name, name_ar: p.name_ar,
        name_en: p.name_en, category: p.category_id, vibes: p.vibes, icon: p.category_icon,
        map_pin_asset_key: p.map_pin_asset_key, area_id: p.area_id, governorate_id: p.governorate_id, country_id: p.country_id },
    })) }, pagination: result.pagination };
  }
  async categories() {
    const rows = await this.db.place_categories.findMany({
      where: { is_active: true, category_groups_ref: { is_active: true } },
      orderBy: [{ sort_order: "asc" }, { id: "asc" }],
    });
    return rows.map(({ icon_key, category_group_id, ...row }) => ({ ...row, icon: icon_key, group_id: category_group_id }));
  }
  async vibes() {
    const rows = await this.db.vibes.findMany({
      where: { is_active: true },
      orderBy: [{ sort_order: "asc" }, { id: "asc" }],
    });
    return rows.map(({ icon_key, ...row }) => ({ ...row, icon: icon_key ?? "" }));
  }
  async version() {
    const state = await this.db.catalog_state.findUniqueOrThrow({ where: { catalog_key: "places" } });
    return { version: `${state.generation_id}:${state.revision}`, generation: state.generation_id, revision: state.revision.toString() };
  }
}
