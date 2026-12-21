import type { Prisma } from "@prisma/client";
import type { BudgetLevel, MeetupPreferences } from "../../types/meetups/meetup-preferences.js";
import type { MeetupLocationPoint } from "../../types/meetups/meetup-session.js";
import { MeetupSpatialRepository, type GeographicArea, type SharedAreaGeometry } from "../../repositories/meetups/meetup-spatial.repository.js";
import { BayesianRatingService } from "../places/bayesian-rating.service.js";
import { ResolvePlaceBudgetLevelService, type ComparablePlacePrice } from "./resolve-place-budget-level.service.js";

const catalogFields = {
  id: true, category_id: true, latitude: true, longitude: true, area_id: true,
  branch: { select: { brand_id: true } },
  areas_ref: { select: { governorate_id: true, governorates_ref: { select: { country_id: true } } } },
  place_budgets_via_place_id: { select: { budget_level: true, currency: true } },
  place_prices_via_place_id: { select: { label: true, amount: true, currency: true, source: true, evidence: true, pricing_unit: true } },
  place_rating_statistics_via_place_id: { select: { rating_sum: true, rating_count: true } },
} satisfies Prisma.placesSelect;
type CatalogPlace = Prisma.placesGetPayload<{ select: typeof catalogFields }>;

export interface MeetupCandidate {
  placeId: string;
  categoryId: string | null;
  budgetLevel: BudgetLevel;
  comparablePrice: ComparablePlacePrice | null;
  averageRating: number | null;
  bayesianRating: number | null;
  ratingCount?: number;
  brandId?: string | null;
  areaId?: string;
  governorateId?: string;
  countryId?: string;
  point: MeetupLocationPoint;
}

export type GeographicCandidate = { candidate: MeetupCandidate; distancesMeters: number[] };

export class MeetupCandidateFilterService {
  constructor(private readonly budgets = new ResolvePlaceBudgetLevelService(),
    private readonly ratings = new BayesianRatingService(), private readonly spatial = new MeetupSpatialRepository()) {}

  async withinSharedArea(tx: Prisma.TransactionClient, preferences: MeetupPreferences, area: GeographicArea,
    excluded: readonly string[], limit: number, evaluatedAt: Date) {
    const { rows, geometry } = await this.spatial.geographicCandidates(tx, preferences, area, evaluatedAt, excluded, limit + 1);
    const selected = rows.slice(0, limit);
    const distances = new Map(selected.map(row => [row.id, row.meters]));
    const candidates = await this.loadCatalogCandidates(tx, selected.map(row => row.id),
      preferences.additionalPriorities.includes("TOP_RATED"));
    return { geometry, candidates: candidates.map(candidate => ({
      candidate, distancesMeters: distances.get(candidate.placeId)!,
    })), limited: rows.length > limit };
  }

  async findCatalogCandidates(tx: Prisma.TransactionClient, placeIds: readonly string[],
    preferences: MeetupPreferences, evaluatedAt: Date, geometry?: SharedAreaGeometry): Promise<MeetupCandidate[]> {
    if (!placeIds.length) return [];
    const ids = await this.spatial.candidateIds(tx, preferences, geometry, evaluatedAt, { only: placeIds, take: placeIds.length });
    return this.loadCatalogCandidates(tx, ids.map(row => row.id));
  }

  async findPersistedCandidates(tx: Prisma.TransactionClient, placeIds: readonly string[], calculationIds: readonly string[],
    preferences: MeetupPreferences, evaluatedAt: Date, includeExpiredPins = false) {
    if (!placeIds.length || !calculationIds.length) return [];
    const rows = await this.spatial.persistedCandidateIds(tx, preferences, placeIds, calculationIds, evaluatedAt, includeExpiredPins);
    if (!rows.length) return [];
    const ids = [...new Set(rows.map(row => row.id))];
    const candidates = await this.loadCatalogCandidates(tx, ids);
    const byPlace = new Map(candidates.map(candidate => [candidate.placeId, candidate]));
    return rows.flatMap(row => {
      const candidate = byPlace.get(row.id);
      return candidate ? [{ calculationId: row.calculation_id, candidate }] : [];
    });
  }

  private async ratingPrior(tx: Prisma.TransactionClient) {
    const [global] = await tx.$queryRaw<{ rating_sum: bigint; rating_count: bigint }[]>(this.ratings.globalStatisticsSql());
    return global && Number(global.rating_count) > 0 ? Number(global.rating_sum) / Number(global.rating_count) : null;
  }

  private async loadCatalogCandidates(tx: Prisma.TransactionClient, ids: string[], includeRatingPrior = false): Promise<MeetupCandidate[]> {
    if (!ids.length) return [];
    const prior = includeRatingPrior ? await this.ratingPrior(tx) : null;
    const places = await tx.places.findMany({
      where: { id: { in: ids } },
      orderBy: { id: "asc" },
      select: catalogFields,
    });
    const result: MeetupCandidate[] = [];
    for (const place of places) {
      const candidate = this.toCandidate(place, prior);
      if (candidate) result.push(candidate);
    }
    return result;
  }

  private toCandidate(place: CatalogPlace, prior: number | null): MeetupCandidate | null {
    const { latitude, longitude } = place;
    if (latitude === null || longitude === null || !(latitude >= -90 && latitude <= 90) ||
        !(longitude >= -180 && longitude <= 180)) return null;
    const budget = { category_id: place.category_id, currency: place.place_budgets_via_place_id?.currency ?? null,
      price_level: place.place_budgets_via_place_id?.budget_level ?? null, place_prices: place.place_prices_via_place_id };
    const budgetLevel = this.budgets.resolve(budget);
    const rating = place.place_rating_statistics_via_place_id;
    const average = rating && rating.rating_count > 0 ? Number(rating.rating_sum) / rating.rating_count : null;

    return {
      placeId: place.id,
      categoryId: place.category_id,
      budgetLevel,
      comparablePrice: this.budgets.comparablePrice(budget),
      averageRating: average,
      ratingCount: rating?.rating_count ?? 0,
      brandId: place.branch?.brand_id ?? null,
      areaId: place.area_id,
      governorateId: place.areas_ref.governorate_id,
      countryId: place.areas_ref.governorates_ref.country_id,
      point: { latitude, longitude },
      bayesianRating: rating && rating.rating_count > 0 && prior !== null
        ? this.ratings.score(Number(rating.rating_sum), rating.rating_count, prior) : null,
    };
  }
}
