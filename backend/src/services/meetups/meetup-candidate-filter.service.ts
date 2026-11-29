import { Prisma, type price_level } from "@prisma/client";
import { createHash } from "node:crypto";
import { type BudgetLevel, type MeetupPreferences, OptimizationPriority } from "../../types/meetups/meetup-preferences.js";
import type { RoutingPoint } from "../../types/routing/routing-provider.js";
import { BayesianRatingService } from "../places/bayesian-rating.service.js";
import { isOpenAt } from "./meetup-opening-hours.js";
import { ResolvePlaceBudgetLevelService, type ComparablePlacePrice } from "./resolve-place-budget-level.service.js";

const catalogFields = {
  id: true, category_id: true, price_level: true, currency: true, opening_hours: true,
  latitude: true, longitude: true,
  place_hours: { select: { day: true, opens_at: true, closes_at: true, is_closed: true, source: true } },
  place_prices: { select: { label: true, amount: true, currency: true, source: true, evidence: true } },
  rating_statistics: { select: { rating_sum: true, rating_count: true } },
} satisfies Prisma.placesSelect;
type CatalogPlace = Prisma.placesGetPayload<{ select: typeof catalogFields }>;

export interface MeetupCandidate {
  placeId: string;
  categoryId: string | null;
  budgetLevel: BudgetLevel;
  comparablePrice: ComparablePlacePrice | null;
  averageRating: number | null;
  bayesianRating: number | null;
  point: RoutingPoint;
}

const catalogPrices: Record<MeetupPreferences["budgetLevels"][number], price_level[]> = {
  AFFORDABLE: ["free", "budget"],
  MODERATE: ["moderate"],
  EXPENSIVE: ["expensive", "luxury"],
};

const samplePageSize = 64;
const maxSamplePages = 4;
export type MeetupScanCursor = { wrapped: boolean; after?: string };

export class MeetupCandidateFilterService {
  constructor(private readonly budgets = new ResolvePlaceBudgetLevelService(),
    private readonly ratings = new BayesianRatingService()) {}

  async sample(tx: Prisma.TransactionClient, preferences: MeetupPreferences, excluded: readonly string[],
    sessionId: string, attempt: number, limit: number, evaluatedAt: Date) {
    const scan = await this.scan(tx, preferences, excluded, `${sessionId}:${attempt}`,
      { wrapped: false }, limit, evaluatedAt, maxSamplePages);
    return { candidates: scan.candidates, exhausted: scan.scannedAll && scan.candidates.length <= limit };
  }

  async scan(tx: Prisma.TransactionClient, preferences: MeetupPreferences, excluded: readonly string[],
    seed: string, cursor: MeetupScanCursor, limit: number, evaluatedAt: Date, pages: number) {
    const hex = createHash("sha256").update(seed).digest("hex");
    const pivot = `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20, 32)}`;
    const candidates: MeetupCandidate[] = [];
    const categories = new Set<string>();
    const diversityTarget = preferences.categoryIds.length ? 0 : Math.min(3, limit);
    let { after, wrapped } = cursor;
    for (let page = 0; page < pages; page++) {
      const ids = await this.sampleIds(tx, preferences, excluded, pivot, wrapped, after);
      const pageIds = ids.slice(0, samplePageSize);
      const matches = await this.findCatalogCandidates(tx, pageIds, preferences, evaluatedAt);
      const byId = new Map(matches.map(place => [place.placeId, place]));
      for (const id of pageIds) {
        const candidate = byId.get(id);
        if (!candidate) continue;
        candidates.push(candidate);
        if (candidate.categoryId) categories.add(candidate.categoryId);
      }
      if (wrapped && ids.length <= samplePageSize) {
        return { candidates, scannedAll: true, cursor: { wrapped, after } };
      }
      if (ids.length <= samplePageSize) {
        wrapped = true;
        after = undefined;
      } else {
        after = pageIds.at(-1);
        if (candidates.length >= limit && categories.size >= diversityTarget) break;
      }
    }
    return { candidates, scannedAll: false, cursor: { wrapped, after } };
  }

  private async sampleIds(tx: Prisma.TransactionClient, preferences: MeetupPreferences,
    excluded: readonly string[], pivot: string, wrapped: boolean, after?: string) {
    const uuidList = (ids: readonly string[]) => Prisma.join(ids.map(id => Prisma.sql`${id}::uuid`));
    const regions = Prisma.join(preferences.cityIds);
    const categories = preferences.categoryIds.length ? Prisma.sql`
      AND p.category_id IN (${Prisma.join(preferences.categoryIds)})` : Prisma.empty;
    const budgets = preferences.budgetLevels.length ? Prisma.sql`
      AND p.currency = 'EGP' AND p.price_level IN (
        ${Prisma.join(preferences.budgetLevels.flatMap(level => catalogPrices[level]).map(level => Prisma.sql`${level}::price_level`))}
      )` : Prisma.empty;
    const rating = preferences.minimumRating === null ? Prisma.empty : Prisma.sql`
      AND EXISTS (SELECT 1 FROM place_rating_statistics r WHERE r.place_id = p.id
        AND r.rating_count > 0 AND r.rating_sum::numeric / NULLIF(r.rating_count, 0) >= ${preferences.minimumRating}::numeric)`;
    const unseen = excluded.length ? Prisma.sql`AND p.id NOT IN (${uuidList(excluded)})` : Prisma.empty;
    const range = wrapped ? Prisma.sql`p.id < ${pivot}::uuid` : Prisma.sql`p.id >= ${pivot}::uuid`;
    const cursor = after ? Prisma.sql`AND p.id > ${after}::uuid` : Prisma.empty;
    const take = samplePageSize + 1;
    const records = await tx.$queryRaw<{ id: string }[]>`
      SELECT sample.id FROM search_regions region
      CROSS JOIN LATERAL (
        SELECT p.id FROM places p
        WHERE p.search_region_id = region.id AND p.is_active AND p.status = 'active'
          AND p.latitude BETWEEN -90 AND 90 AND p.longitude BETWEEN -180 AND 180
          AND ${range} ${cursor} ${categories} ${budgets} ${rating} ${unseen}
        ORDER BY p.id LIMIT ${take}
      ) sample
      WHERE region.id IN (${regions}) AND region.is_active
      ORDER BY sample.id LIMIT ${take}
    `;
    return records.map(row => row.id);
  }

  async findCatalogCandidates(tx: Prisma.TransactionClient, placeIds: readonly string[],
    preferences: MeetupPreferences, evaluatedAt: Date): Promise<MeetupCandidate[]> {
    if (!preferences.cityIds.length || !placeIds.length) return [];
    const places = await tx.places.findMany({
      where: {
        search_region_id: { in: preferences.cityIds },
        search_region: { is_active: true },
        id: { in: [...placeIds] },
        ...(preferences.budgetLevels.length && {
          price_level: { in: preferences.budgetLevels.flatMap(level => catalogPrices[level]) },
          currency: "EGP",
        }),
        status: "active",
        is_active: true,
        ...(preferences.categoryIds.length && {
          category_id: { in: preferences.categoryIds },
          category: { is_active: true },
        }),
      },
      select: catalogFields,
    });
    const global = preferences.additionalPriorities.includes(OptimizationPriority.TOP_RATED)
      ? (await tx.$queryRaw<{ rating_sum: bigint; rating_count: bigint }[]>(this.ratings.globalStatisticsSql()))[0]
      : undefined;
    const prior = global && Number(global.rating_count) > 0
      ? Number(global.rating_sum) / Number(global.rating_count) : null;
    const result: MeetupCandidate[] = [];
    for (const place of places) {
      const candidate = this.filterCatalogPlace(place, preferences, evaluatedAt, prior);
      if (candidate) result.push(candidate);
    }
    return result;
  }

  private filterCatalogPlace(place: CatalogPlace, preferences: MeetupPreferences,
    evaluatedAt: Date, prior: number | null): MeetupCandidate | null {
    const { latitude, longitude } = place;
    if (latitude === null || longitude === null || !(latitude >= -90 && latitude <= 90) ||
        !(longitude >= -180 && longitude <= 180)) return null;
    const budgetLevel = this.budgets.resolve(place);
    const budgets: readonly BudgetLevel[] = preferences.budgetLevels;
    if (budgets.length && !budgets.includes(budgetLevel)) return null;

    const rating = place.rating_statistics;
    const average = rating && rating.rating_count > 0 ? rating.rating_sum / rating.rating_count : null;
    if (preferences.minimumRating !== null && (average === null || average < preferences.minimumRating)) return null;
    if (preferences.requireOpenAtMeetupTime && !isOpenAt(place, preferences.plannedMeetupAt ?? evaluatedAt)) return null;

    return {
      placeId: place.id,
      categoryId: place.category_id,
      budgetLevel,
      comparablePrice: this.budgets.comparablePrice(place),
      averageRating: average,
      point: { latitude, longitude },
      bayesianRating: rating && rating.rating_count > 0 && prior !== null
        ? this.ratings.score(rating.rating_sum, rating.rating_count, prior) : null,
    };
  }
}
