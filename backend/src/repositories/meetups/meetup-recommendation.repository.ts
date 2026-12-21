import { Prisma } from "@prisma/client";
import type { MeetupLocationPoint } from "../../types/meetups/meetup-session.js";
import type { MeetupCalculation, MeetupGeographicMetrics } from "../../types/meetups/meetup-result.js";
import { discoverableCatalogIds } from "../users/location-privacy.repository.js";

const cardFields = {
  id: true, name: true, name_ar: true, name_en: true, address: true,
  category_id: true, latitude: true, longitude: true, branch_name: true, area_id: true,
  areas_ref: { select: { name_en: true, governorates_ref: { select: {
    id: true, country_id: true, administrative_code: true, name_en: true, name_ar: true,
  } } } },
  place_categories_ref: { select: { category_group_id: true } },
  place_images_via_place_id: {
    where: { publication_status: "published", identity_status: "verified", media_assets_ref: {
      status: "ready", visibility: "public", media_provenance_via_media_asset_id: {
        some: { rights_status: "approved", availability_status: "available" },
      },
    } },
    orderBy: [{ image_role: "asc" }, { sort_order: "asc" }, { id: "asc" }], take: 1,
    select: { media_assets_ref: { select: { id: true, external_url: true } } },
  },
  branch: { select: { brand_id: true, brand: { select: { name: true, is_active: true } } } },
  place_vibes_via_place_id: { where: { vibes_ref: { is_active: true } }, select: { vibe_id: true } },
  place_rating_statistics_via_place_id: true,
  place_budgets_via_place_id: { select: { budget_level: true } },
  place_sources_via_place_id: {
    where: { source_status: "active" }, orderBy: [{ source_id: "asc" }, { external_id: "asc" }],
    take: 1, select: { source_id: true },
  },
} satisfies Prisma.placesSelect;

export class MeetupRecommendationRepository {
  list(tx: Prisma.TransactionClient, calculationId: string) {
    return this.listBatches(tx, [calculationId]);
  }

  async listBatches(tx: Prisma.TransactionClient, calculationIds: string[]) {
    if (!calculationIds.length) return [];
    const rows = await tx.meetup_recommendations.findMany({
      where: { calculation_id: { in: calculationIds } }, orderBy: [{ calculation_id: "asc" }, { rank: "asc" }],
      include: {
        places_ref: { select: cardFields },
      },
    });
    const publicIds = await discoverableCatalogIds(tx, rows.map(row => row.place_id));
    const brandIds = [...new Set(rows.flatMap(row => row.places_ref.branch?.brand_id ?? []))];
    const counts = brandIds.length ? await tx.$queryRaw<Array<{ brand_id: string; country_id: string; count: number }>>`
      SELECT br.brand_id,g.country_id,count(*)::integer AS count
      FROM branches br JOIN discoverable_places p ON p.id=br.place_id
      JOIN areas a ON a.id=p.area_id JOIN governorates g ON g.id=a.governorate_id
      JOIN brand_markets m ON m.brand_id=br.brand_id AND m.country_id=g.country_id AND m.is_active
      WHERE br.brand_id=ANY(${brandIds}::uuid[]) AND p.operational_status IN ('open','unknown')
      GROUP BY br.brand_id,g.country_id
    ` : [];
    const brands = new Map(counts.map(row => [`${row.brand_id}:${row.country_id}`,row.count]));
    return rows.flatMap(({ places_ref: row, ...recommendation }) => {
      if (!publicIds.has(row.id)) return [];
      const region = row.areas_ref.governorates_ref;
      const city = { id: region.administrative_code ?? region.id, name_en: region.name_en, name_ar: region.name_ar };
      const group = row.place_categories_ref.category_group_id;
      const image = row.place_images_via_place_id[0]?.media_assets_ref;
      const branch = row.branch;
      const branchCount = branch?.brand.is_active ? brands.get(`${branch.brand_id}:${region.country_id}`) ?? 0 : 0;
      const brandId = branchCount > 0 ? branch?.brand_id ?? null : null;
      const place = {
        id: row.id, name: row.name, name_ar: row.name_ar, name_en: row.name_en, area: row.areas_ref.name_en,
        address: row.address, vibe: group === "food_drinks" ? "food" : group === "outdoor" ? "outdoor" : row.category_id === "cinemas" ? "movie" : "activity",
        category_id: row.category_id, status: "active", latitude: row.latitude, longitude: row.longitude,
        price_level: row.place_budgets_via_place_id?.budget_level ?? null, cover_image_url: image?.external_url ?? (image ? `media://${image.id}` : ""),
        source: row.place_sources_via_place_id[0]?.source_id ?? "manual", branch_name: row.branch_name,
        area_id: row.area_id, governorate_id: region.id, country_id: region.country_id,
        brand_id: brandId, brand_name: brandId ? branch?.brand.name ?? null : null, branch_count: branchCount,
        branch_id: row.id, vibes: row.place_vibes_via_place_id.map(vibe => vibe.vibe_id),
      };
      return [{ recommendation, place, rating: row.place_rating_statistics_via_place_id, city }];
    });
  }

  async lockCatalogPlaces(tx: Prisma.TransactionClient, ids: readonly string[]) {
    if (!ids.length) return;
    await tx.$queryRaw`SELECT id FROM places WHERE id=ANY(${[...ids]}::uuid[]) ORDER BY id FOR SHARE`;
  }

  async create(tx: Prisma.TransactionClient, calculation: MeetupCalculation, rows: ReadonlyArray<{
    placeId: string; explanationCodes: string[]; catalogExhausted?: boolean;
    metrics: MeetupGeographicMetrics; publishedPoint: MeetupLocationPoint;
  }>) {
    if (!rows.length) return [];
    const recommendations = await tx.meetup_recommendations.createManyAndReturn({
      data: rows.map((row, index) => ({
        calculation_id: calculation.id, place_id: row.placeId, rank: index + 1, explanation_codes: row.explanationCodes,
        average_duration_seconds: 0, minimum_duration_seconds: 0, maximum_duration_seconds: 0,
        total_duration_seconds: 0n, total_distance_meters: 0, duration_spread_seconds: 0,
        fairness_score: row.metrics.fairnessScore, match_score: row.metrics.matchScore, bayesian_rating: row.metrics.bayesianRating,
        ranking_details: { catalogExhausted: row.catalogExhausted ?? false, geographicMetrics: row.metrics,
          publishedPoint: row.publishedPoint },
      })),
    });
    // Discovery publishes these rows in ranking order. Bulk inserts do not guarantee that order.
    return recommendations.sort((left, right) => left.rank - right.rank);
  }

  async discovered(tx: Prisma.TransactionClient, sessionId: string, inputVersion: number) {
    const rows = await tx.meetup_recommendations.findMany({
      where: { meetup_calculations_ref: { meetup_session_id: sessionId, input_version: inputVersion,
        meetup_discovery_batches_via_calculation_id: { none: {} } } },
      select: { place_id: true }, distinct: ["place_id"],
    });
    return rows.map(row => row.place_id);
  }
}
