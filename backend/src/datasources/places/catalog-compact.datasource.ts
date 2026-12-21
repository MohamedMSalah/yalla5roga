import { Prisma } from "@prisma/client";
import { verifiedGovernorate } from "../../repositories/geography/verified-geography.js";
import { BayesianRatingService } from "../../services/places/bayesian-rating.service.js";
import { coverImage, publicBrandLogo, publicCatalogDetailPage } from "./catalog.datasource.js";

export const compactCatalogSchemaVersion = 1;
export const compactCatalogKinds = [
  "area", "brand", "category", "category_group", "country", "governorate", "vibe", "place",
] as const;
export type CompactCatalogKind = typeof compactCatalogKinds[number];
export type CompactCatalogEntry = { kind: CompactCatalogKind; id: string };
export type CompactCatalogPosition = { kind: "" | CompactCatalogKind; id: string };
export type CompactCatalogChange = CompactCatalogEntry & { record: Record<string, unknown> | null };

const placeKind = compactCatalogKinds.indexOf("place");
const aliases = { select: { name: true }, orderBy: [{ normalized_name: "asc" }, { locale: "asc" }] } as const;
const uniqueNames = (names: ReadonlyArray<{ name: string }>) => [...new Set(names.map(({ name }) => name))];
const taxonomy = { id: true, name_en: true, name_ar: true, icon_key: true, sort_order: true } as const;
type RatingPrior = { weight: number; sum: number; count: number };
let priorRequest: { key: string; result: Promise<RatingPrior> } | undefined;

export function readCatalogRatingPrior(tx: Prisma.TransactionClient, head: { generation: string; revision: string }) {
  const weight = BayesianRatingService.configuredPriorWeight();
  const key = `${head.generation}:${head.revision}:${weight}`;
  if (priorRequest?.key === key) return priorRequest.result;
  const result = tx.$queryRaw<Array<{ sum: number; count: number }>>`
    SELECT coalesce(sum(rating_sum),0)::float8 AS sum, coalesce(sum(rating_count),0)::float8 AS count
    FROM place_rating_statistics r
    WHERE r.rating_count > 0 AND EXISTS (SELECT FROM discoverable_places p WHERE p.id = r.place_id)`
    .then(([totals]) => ({ weight, sum: totals?.sum ?? 0, count: totals?.count ?? 0 }))
    .catch(error => {
      if (priorRequest?.result === result) priorRequest = undefined;
      throw error;
    });
  priorRequest = { key, result };
  return result;
}

/**
 * Keyset pagination keeps the eligible place scan bounded and visits definitions
 * before the first place, so a consumer can index records as it imports them.
 */
export async function compactCatalogEntries(
  tx: Prisma.TransactionClient,
  position: CompactCatalogPosition,
  limit: number,
) {
  const ordinal = compactCatalogKinds.indexOf(position.kind as CompactCatalogKind);
  const page = await tx.$queryRaw<Array<CompactCatalogEntry & { ordinal: number }>>`
    WITH definitions AS (
      SELECT 0 AS ordinal,'area'::text AS kind,a.id::text AS id FROM areas a
        JOIN governorates g ON g.id=a.governorate_id JOIN countries c ON c.id=g.country_id
        WHERE ${ordinal} <= 0 AND a.status='verified' AND g.status='verified' AND c.is_active
      UNION ALL
      SELECT 1,'brand',b.id::text FROM brands b WHERE ${ordinal} <= 1 AND b.is_active AND EXISTS (
        SELECT FROM brand_markets m JOIN countries c ON c.id=m.country_id
        WHERE m.brand_id=b.id AND m.is_active AND c.is_active
      )
      UNION ALL
      SELECT 2,'category',p.id FROM place_categories p JOIN category_groups g ON g.id=p.category_group_id
        WHERE ${ordinal} <= 2 AND p.is_active AND g.is_active
      UNION ALL
      SELECT 3,'category_group',id FROM category_groups WHERE ${ordinal} <= 3 AND is_active
      UNION ALL
      SELECT 4,'country',id::text FROM countries WHERE ${ordinal} <= 4 AND is_active
      UNION ALL
      SELECT 5,'governorate',g.id::text FROM governorates g JOIN countries c ON c.id=g.country_id
        WHERE ${ordinal} <= 5 AND g.status='verified' AND c.is_active
      UNION ALL
      SELECT 6,'vibe',id FROM vibes WHERE ${ordinal} <= 6 AND is_active
    ), places AS (
      SELECT ${placeKind} AS ordinal,'place' AS kind,p.id::text AS id
      FROM discoverable_places p
      WHERE p.id > ${ordinal === placeKind ? position.id : "00000000-0000-0000-0000-000000000000"}::uuid
      ORDER BY p.id LIMIT ${limit}
    )
    SELECT ordinal,kind,id FROM (
      SELECT ordinal,kind,id FROM definitions
      WHERE (ordinal,id COLLATE "C") > (${ordinal},${position.id} COLLATE "C")
      UNION ALL SELECT ordinal,kind,id FROM places
    ) entries ORDER BY ordinal,id COLLATE "C" LIMIT ${limit}`;
  return page.map(({ kind, id }) => ({ kind, id }));
}

export async function projectCompactCatalog(
  tx: Prisma.TransactionClient, entries: CompactCatalogEntry[], revision: string, includeDetails = false,
): Promise<CompactCatalogChange[]> {
  const ids = (kind: CompactCatalogKind) => entries.filter(row => row.kind === kind).map(row => row.id);
  const countryIds = ids("country");
  const governorateIds = ids("governorate");
  const areaIds = ids("area");
  const categoryIds = ids("category");
  const groupIds = ids("category_group");
  const vibeIds = ids("vibe");
  const placeIds = ids("place");
  const brandIds = ids("brand");
  const [places, countries, governorates, areas, categories, groups, vibes, brands, brandLogos] = await Promise.all([
    placeIds.length ? tx.$queryRaw<Array<{ id: string } & Record<string, unknown>>>`
      WITH page AS MATERIALIZED (
        SELECT p.id,p.name,p.name_en,p.name_ar,p.latitude,p.longitude,p.address,p.updated_at,p.featured,
          ${includeDetails ? Prisma.sql`p.description,p.phone,p.website,p.timezone,` : Prisma.empty}
          p.publication_status,p.operational_status,p.area_id,a.name_en AS area,
          g.id AS governorate_id,g.country_id,p.category_id,k.category_group_id,k.icon_key AS category_icon,
          k.map_pin_asset_key,b.id AS brand_id,b.name AS brand_name,p.branch_name,
          CASE WHEN k.category_group_id = 'food_drinks' THEN 'food'
            WHEN k.category_group_id = 'outdoor' THEN 'outdoor'
            WHEN k.id IN ('cinema','cinemas','movie_theater') THEN 'movie'
            ELSE 'activity' END AS vibe
        FROM discoverable_places p JOIN areas a ON a.id=p.area_id JOIN governorates g ON g.id=a.governorate_id
        JOIN place_categories k ON k.id=p.category_id
        LEFT JOIN branches br ON br.place_id=p.id
        LEFT JOIN brand_markets m ON m.brand_id=br.brand_id AND m.country_id=g.country_id AND m.is_active
        LEFT JOIN brands b ON b.id=m.brand_id AND b.is_active
        WHERE p.id IN (${Prisma.join(placeIds.map(id => Prisma.sql`${id}::uuid`))})
      ) ${includeDetails ? publicCatalogDetailPage : Prisma.empty}
      SELECT p.*,
        CASE WHEN p.operational_status='temporarily_closed' THEN 'temporarily_closed' ELSE 'active' END AS status,
        p.id AS branch_id, ARRAY[]::text[] AS aliases,
        ${includeDetails ? Prisma.sql`coalesce(gallery.photos->0->>'image_url','')` : Prisma.sql`coalesce(image.image_url,'')`} AS cover_image_url,
        budget.budget_level AS price_level,budget.min_per_person::text AS price_min,
        budget.max_per_person::text AS price_max,budget.currency,
        coalesce((SELECT jsonb_agg(pv.vibe_id ORDER BY pv.vibe_id)
          FROM place_vibes pv JOIN vibes v ON v.id=pv.vibe_id WHERE pv.place_id=p.id AND v.is_active),'[]'::jsonb) AS vibes,
        jsonb_build_object(
          'averageRating',s.rating_sum::float8 / nullif(s.rating_count,0),
          'ratingCount',coalesce(s.rating_count,0),'ratingSum',coalesce(s.rating_sum,0),
          'writtenReviewCount',coalesce(s.written_review_count,0),'updatedAt',s.updated_at,
          'distribution',jsonb_build_object('1',coalesce(s.one_star_count,0),'2',coalesce(s.two_star_count,0),
            '3',coalesce(s.three_star_count,0),'4',coalesce(s.four_star_count,0),'5',coalesce(s.five_star_count,0))
        ) AS rating_statistics ${includeDetails ? Prisma.sql`,coalesce(gallery.photos,'[]'::jsonb) AS place_images,
          coalesce(hours.hours,'[]'::jsonb) AS place_hours,coalesce(prices.prices,'[]'::jsonb) AS place_prices` : Prisma.empty}
      FROM page p LEFT JOIN place_budgets budget ON budget.place_id=p.id
      LEFT JOIN place_rating_statistics s ON s.place_id=p.id ${includeDetails ? Prisma.sql`
        LEFT JOIN catalog_galleries gallery ON gallery.place_id=p.id LEFT JOIN catalog_hours hours ON hours.place_id=p.id
        LEFT JOIN catalog_prices prices ON prices.place_id=p.id` : coverImage}
    ` : [],
    countryIds.length ? tx.countries.findMany({ where: { id: { in: countryIds }, is_active: true },
      select: { id: true, name_en: true, name_ar: true, iso2: true } }) : [],
    governorateIds.length ? tx.governorates.findMany({ where: { id: { in: governorateIds }, ...verifiedGovernorate },
      select: { id: true, country_id: true, administrative_code: true, name_en: true, name_ar: true,
        governorate_aliases_via_governorate_id: { ...aliases, orderBy: [...aliases.orderBy] } } }) : [],
    areaIds.length ? tx.areas.findMany({ where: {
      id: { in: areaIds }, status: "verified", governorates_ref: verifiedGovernorate,
    }, select: { id: true, governorate_id: true, name_en: true, name_ar: true,
      area_aliases_via_area_id: { ...aliases, orderBy: [...aliases.orderBy] } } }) : [],
    categoryIds.length ? tx.place_categories.findMany({ where: {
      id: { in: categoryIds }, is_active: true, category_groups_ref: { is_active: true },
    }, select: { ...taxonomy, category_group_id: true, map_pin_asset_key: true } }) : [],
    groupIds.length ? tx.category_groups.findMany({ where: { id: { in: groupIds }, is_active: true }, select: taxonomy }) : [],
    vibeIds.length ? tx.vibes.findMany({ where: { id: { in: vibeIds }, is_active: true }, select: taxonomy }) : [],
    brandIds.length ? tx.brands.findMany({ where: { id: { in: brandIds }, is_active: true, brand_markets_via_brand_id: {
      some: { is_active: true, countries_ref: { is_active: true } },
    } }, select: { id: true, name: true, name_en: true, name_ar: true,
      brand_aliases_via_brand_id: { ...aliases, orderBy: [...aliases.orderBy] } } }) : [],
    includeDetails && brandIds.length ? tx.$queryRaw<Array<{ id: string; logo_url: string | null }>>`
      SELECT b.id, ${publicBrandLogo} AS logo_url FROM brands b
      WHERE b.id IN (${Prisma.join(brandIds.map(id => Prisma.sql`${id}::uuid`))})` : [],
  ]);
  const logos = new Map(brandLogos.map(brand => [brand.id, brand.logo_url]));
  const records = new Map<string, Record<string, unknown>>([
    ...places.map(row => [`place:${row.id}`, { ...row, revision }] as const),
    ...brands.map(({ brand_aliases_via_brand_id: names, ...row }) =>
      [`brand:${row.id}`, { ...row, aliases: uniqueNames(names),
        ...(includeDetails ? { logo_url: logos.get(row.id) ?? null } : {}) }] as const),
    ...countries.map(row => [`country:${row.id}`, { ...row, aliases: [] }] as const),
    ...governorates.map(({ governorate_aliases_via_governorate_id: names, ...row }) =>
      [`governorate:${row.id}`, { ...row, aliases: uniqueNames(names) }] as const),
    ...areas.map(({ area_aliases_via_area_id: names, ...row }) =>
      [`area:${row.id}`, { ...row, aliases: uniqueNames(names) }] as const),
    ...categories.map(({ icon_key, category_group_id, ...row }) =>
      [`category:${row.id}`, { ...row, icon: icon_key, group_id: category_group_id }] as const),
    ...groups.map(({ icon_key, ...row }) => [`category_group:${row.id}`, { ...row, icon: icon_key ?? "" }] as const),
    ...vibes.map(({ icon_key, ...row }) => [`vibe:${row.id}`, { ...row, icon: icon_key ?? "" }] as const),
  ]);
  return entries.map(({ kind, id }) => ({ kind, id, record: records.get(`${kind}:${id}`) ?? null }));
}
