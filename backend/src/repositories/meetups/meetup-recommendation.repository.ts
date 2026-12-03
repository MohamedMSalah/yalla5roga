import { Prisma } from "@prisma/client";
import type { RoutingPoint, TravelEstimate } from "../../types/routing/routing-provider.js";
import type { MeetupCalculation, MeetupRoutingMetrics } from "../../types/meetups/meetup-result.js";
import { discoverableCatalogIds } from "../users/location-privacy.repository.js";

const cardFields = {
  id: true, name: true, name_ar: true, name_en: true, address: true,
  category_id: true, latitude: true, longitude: true, branch_name: true, brand_id: true, area_id: true,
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
  brands_ref: { select: { name: true, is_active: true } },
  place_vibes_via_place_id: { where: { vibes_ref: { is_active: true } }, select: { vibe_id: true } },
  place_rating_statistics_via_place_id: true,
  place_budgets_via_place_id: { select: { budget_level: true } },
  place_sources_via_place_id: {
    where: { source_status: "active" }, orderBy: [{ source_id: "asc" }, { external_id: "asc" }],
    take: 1, select: { source_id: true },
  },
} satisfies Prisma.placesSelect;

export class MeetupRecommendationRepository {
  list(tx: Prisma.TransactionClient, calculationId: string, userId: string) {
    return this.listBatches(tx, [calculationId], userId);
  }

  async listBatches(tx: Prisma.TransactionClient, calculationIds: string[], userId: string) {
    if (!calculationIds.length) return [];
    const rows = await tx.meetup_recommendations.findMany({
      where: { calculation_id: { in: calculationIds } }, orderBy: [{ calculation_id: "asc" }, { rank: "asc" }],
      include: {
        places_ref: { select: cardFields },
        meetup_calculations_ref: { select: { completed_at: true, routing_graph_version: true } },
        meetup_travel_estimates_via_recommendation_id: {
          where: { meetup_participants_ref: { user_id: userId } },
          select: { transport_mode: true, route_status: true, duration_seconds: true, distance_meters: true,
            meetup_participants_ref: { select: { user_id: true } } },
        },
      },
    });
    const publicIds = await discoverableCatalogIds(tx, rows.map(row => row.place_id));
    const brandIds = rows.flatMap(row => row.places_ref.brand_id ?? []);
    const counts = brandIds.length ? await tx.$queryRaw<Array<{ brand_id: string; country_id: string; count: number }>>`
      SELECT p.brand_id,g.country_id,count(*)::integer AS count FROM discoverable_places p
      JOIN areas a ON a.id=p.area_id JOIN governorates g ON g.id=a.governorate_id
      JOIN brand_markets m ON m.brand_id=p.brand_id AND m.country_id=g.country_id AND m.is_active
      WHERE p.brand_id=ANY(${brandIds}::uuid[]) AND p.operational_status IN ('open','unknown')
      GROUP BY p.brand_id,g.country_id
    ` : [];
    const brands = new Map(counts.map(row => [`${row.brand_id}:${row.country_id}`,row.count]));
    return rows.flatMap(({ places_ref: row, meetup_calculations_ref: calculation,
      meetup_travel_estimates_via_recommendation_id: travel, ...recommendation }) => {
      if (!publicIds.has(row.id)) return [];
      const region = row.areas_ref.governorates_ref;
      const city = { id: region.administrative_code ?? region.id, name_en: region.name_en, name_ar: region.name_ar };
      const group = row.place_categories_ref.category_group_id;
      const image = row.place_images_via_place_id[0]?.media_assets_ref;
      const branchCount = row.brand_id && row.brands_ref?.is_active ? brands.get(`${row.brand_id}:${region.country_id}`) ?? 0 : 0;
      const brandId = branchCount > 0 ? row.brand_id : null;
      const estimates: TravelEstimate[] = travel.flatMap(estimate => {
        const participant = estimate.meetup_participants_ref.user_id;
        if (!participant || !calculation.completed_at) return [];
        const status = estimate.route_status === "available" ? "REACHABLE"
          : estimate.route_status === "unsupported_mode" ? "UNSUPPORTED_TRANSPORTATION" : "TEMPORARILY_UNAVAILABLE";
        return [{ participant_id: participant, place_id: row.id, transportation_mode: estimate.transport_mode,
          duration_seconds: estimate.duration_seconds, distance_meters: estimate.distance_meters, status,
          reason_code: null, estimate_quality: status === "REACHABLE" ? "ESTIMATED" : null,
          calculated_at: calculation.completed_at.toISOString(), routing_graph_version: calculation.routing_graph_version }];
      });
      const place = {
        id: row.id, name: row.name, name_ar: row.name_ar, name_en: row.name_en, area: row.areas_ref.name_en,
        address: row.address, vibe: group === "food_drinks" ? "food" : group === "outdoor" ? "outdoor" : row.category_id === "cinemas" ? "movie" : "activity",
        category_id: row.category_id, status: "active", latitude: row.latitude, longitude: row.longitude,
        price_level: row.place_budgets_via_place_id?.budget_level ?? null, cover_image_url: image?.external_url ?? (image ? `media://${image.id}` : ""),
        source: row.place_sources_via_place_id[0]?.source_id ?? "manual", branch_name: row.branch_name,
        area_id: row.area_id, governorate_id: region.id, country_id: region.country_id,
        brand_id: brandId, brand_name: brandId ? row.brands_ref!.name : null, branch_count: branchCount,
        branch_id: row.id, vibes: row.place_vibes_via_place_id.map(vibe => vibe.vibe_id),
      };
      return [{ recommendation, place, rating: row.place_rating_statistics_via_place_id, city, estimates }];
    });
  }

  async lockCatalogPlaces(tx: Prisma.TransactionClient, ids: readonly string[]) {
    if (!ids.length) return;
    await tx.$queryRaw`SELECT id FROM places WHERE id=ANY(${[...ids]}::uuid[]) ORDER BY id FOR SHARE`;
  }

  async create(tx: Prisma.TransactionClient, calculation: MeetupCalculation, rows: ReadonlyArray<{
    placeId: string; explanationCodes: string[]; estimates: TravelEstimate[]; catalogExhausted?: boolean;
    metrics?: MeetupRoutingMetrics; publishedPoint?: RoutingPoint;
  }>) {
    if (!rows.length) return { recommendations: [], allVenuesRouted: false, routingGraphVersion: null };
    const participants = await tx.$queryRaw<Array<{ id: string; user_id: string | null; authorization_revision: string | null }>>`
      SELECT p.id,p.user_id,pr.authorization_revision FROM meetup_participants p
      LEFT JOIN user_location_privacy pr ON pr.user_id=p.user_id
      WHERE p.meetup_session_id=${calculation.meetup_session_id}::uuid AND v2_routing_allowed(p.id)
    `;
    const byId = new Map(participants.map(participant => [participant.user_id ?? participant.id, participant]));
    const members = new Map<string, Prisma.meetup_calculation_participantsCreateManyInput>();
    for (const row of rows) for (const estimate of row.estimates) {
      const participant = byId.get(estimate.participant_id);
      const mode = estimate.transportation_mode;
      if (!participant || !mode || members.has(participant.id)) continue;
      const reachable = rows.some(row => row.estimates.some(current => current.participant_id === estimate.participant_id &&
        current.status === "REACHABLE" && current.duration_seconds !== null && current.distance_meters !== null));
      members.set(participant.id, {
        calculation_id: calculation.id, participant_id: participant.id, transport_mode: mode,
        authorization_revision: participant.authorization_revision, input_fingerprint: calculation.input_fingerprint,
        routing_status: reachable && mode !== "METRO" ? "included" : mode === "METRO" ? "unsupported_mode" : "no_route",
      });
    }
    if (members.size) await tx.meetup_calculation_participants.createMany({ data: [...members.values()] });
    const recommendations = [];
    const routingGraphVersions = new Set<string | null>();
    let allVenuesRouted = true;
    for (const [index, row] of rows.entries()) {
      const available = row.estimates.filter(estimate => {
        const participant = byId.get(estimate.participant_id);
        return participant && members.get(participant.id)?.routing_status === "included" &&
          estimate.status === "REACHABLE" && estimate.duration_seconds !== null && estimate.distance_meters !== null;
      });
      const durations = available.flatMap(estimate => estimate.duration_seconds === null ? [] : [Math.round(estimate.duration_seconds)]);
      for (const estimate of available) routingGraphVersions.add(estimate.routing_graph_version);
      if (!durations.length || available.length !== row.estimates.length) allVenuesRouted = false;
      const total = durations.reduce((sum, item) => sum + item, 0);
      const minimum = durations.length ? Math.min(...durations) : 0;
      const maximum = durations.length ? Math.max(...durations) : 0;
      const recommendation = await tx.meetup_recommendations.create({
        data: { calculation_id: calculation.id, place_id: row.placeId, rank: index + 1, explanation_codes: row.explanationCodes,
          average_duration_seconds: durations.length ? total / durations.length : 0, minimum_duration_seconds: minimum,
          maximum_duration_seconds: maximum, total_duration_seconds: BigInt(total),
          total_distance_meters: available.reduce((sum, estimate) => sum + (estimate.distance_meters ?? 0), 0),
          duration_spread_seconds: maximum - minimum, fairness_score: row.metrics?.fairnessScore ?? 0,
          match_score: row.metrics?.matchScore ?? 0, bayesian_rating: row.metrics?.bayesianRating,
          ranking_details: row.metrics || row.publishedPoint || row.catalogExhausted !== undefined ? {
            ...(row.catalogExhausted !== undefined && { catalogExhausted: row.catalogExhausted }),
            ...(row.metrics && { routingMetrics: row.metrics }),
            ...(row.publishedPoint && { publishedPoint: row.publishedPoint }),
          } : undefined,
        },
      });
      await tx.meetup_calculation_candidates.create({ data: {
        calculation_id: calculation.id, place_id: row.placeId, candidate_order: index + 1,
        routing_status: durations.length ? (durations.length === members.size ? "routed" : "partial") : "unreachable",
      } });
      const estimates = row.estimates.flatMap(estimate => {
        const participant = byId.get(estimate.participant_id);
        const member = participant && members.get(participant.id);
        if (!member) return [];
        const routed = member.routing_status === "included" && estimate.status === "REACHABLE" &&
          estimate.duration_seconds !== null && estimate.distance_meters !== null;
        const routeStatus = routed ? "available" : estimate.status === "UNSUPPORTED_TRANSPORTATION" ? "unsupported_mode" : "unavailable";
        return [{ recommendation_id: recommendation.id, participant_id: member.participant_id,
          transport_mode: member.transport_mode, route_status: routeStatus,
          duration_seconds: routed && estimate.duration_seconds !== null ? Math.round(estimate.duration_seconds) : null,
          distance_meters: routed ? estimate.distance_meters : null,
        } satisfies Prisma.meetup_travel_estimatesCreateManyInput];
      });
      if (estimates.length) await tx.meetup_travel_estimates.createMany({ data: estimates, skipDuplicates: true });
      recommendations.push(recommendation);
    }
    const [graphVersion] = routingGraphVersions;
    return { recommendations, allVenuesRouted,
      routingGraphVersion: routingGraphVersions.size === 1 ? graphVersion ?? null : null };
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
