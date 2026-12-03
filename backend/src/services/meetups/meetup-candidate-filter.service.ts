import { Prisma, type place_budgets_budget_level } from "@prisma/client";
import { createHash } from "node:crypto";
import { type BudgetLevel, type MeetupPreferences, OptimizationPriority } from "../../types/meetups/meetup-preferences.js";
import type { RoutingPoint } from "../../types/routing/routing-provider.js";
import { BayesianRatingService } from "../places/bayesian-rating.service.js";
import { isNormalizedOpenAt } from "./meetup-opening-hours.js";
import { ResolvePlaceBudgetLevelService, type ComparablePlacePrice } from "./resolve-place-budget-level.service.js";

const catalogFields = {
  id: true, category_id: true, latitude: true, longitude: true, timezone: true,
  place_budgets_via_place_id: { select: { budget_level: true, currency: true } },
  place_opening_days_via_place_id: { select: { weekday: true, day_status: true,
    place_opening_intervals_via_place_id_weekday: { select: { opens_at: true, closes_at: true, closes_next_day: true } },
  } },
  place_opening_exceptions_via_place_id: { select: { local_date: true, day_status: true,
    place_exception_intervals_via_exception_id: { select: { opens_at: true, closes_at: true, closes_next_day: true } },
  } },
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
  point: RoutingPoint;
}

const catalogPrices: Record<MeetupPreferences["budgetLevels"][number], place_budgets_budget_level[]> = {
  AFFORDABLE: ["free", "budget"],
  MODERATE: ["moderate"],
  EXPENSIVE: ["expensive", "luxury"],
};

const samplePageSize = 64;
const maxSamplePages = 4;
export type MeetupScanCursor = { wrapped: boolean; after?: string };

export function meetupScanPivot(seed: string) {
  const hex = createHash("sha256").update(seed).digest("hex");
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20, 32)}`;
}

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
    const pivot = meetupScanPivot(seed);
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
    if (!preferences.cityIds.length) return [];
    const uuidList = (ids: readonly string[]) => Prisma.join(ids.map(id => Prisma.sql`${id}::uuid`));
    const regions = Prisma.join(preferences.cityIds);
    const categories = preferences.categoryIds.length ? Prisma.sql`
      AND p.category_id IN (${Prisma.join(preferences.categoryIds)})` : Prisma.empty;
    const budgets = preferences.budgetLevels.length ? Prisma.sql`
      AND EXISTS (SELECT FROM place_budgets b WHERE b.place_id=p.id AND b.currency='EGP' AND b.budget_level IN (
        ${Prisma.join(preferences.budgetLevels.flatMap(level => catalogPrices[level]).map(level => Prisma.sql`${level}::place_budgets_budget_level`))}
      ))` : Prisma.empty;
    const rating = preferences.minimumRating === null ? Prisma.empty : Prisma.sql`
      AND EXISTS (SELECT 1 FROM place_rating_statistics r WHERE r.place_id = p.id
        AND r.rating_count > 0 AND r.rating_sum::numeric / NULLIF(r.rating_count, 0) >= ${preferences.minimumRating}::numeric)`;
    const unseen = excluded.length ? Prisma.sql`AND p.id NOT IN (${uuidList(excluded)})` : Prisma.empty;
    const range = wrapped ? Prisma.sql`p.id < ${pivot}::uuid` : Prisma.sql`p.id >= ${pivot}::uuid`;
    const cursor = after ? Prisma.sql`AND p.id > ${after}::uuid` : Prisma.empty;
    const take = samplePageSize + 1;
    const records = await tx.$queryRaw<{ id: string }[]>`
      SELECT sample.id FROM governorates region
      CROSS JOIN LATERAL (
        SELECT p.id FROM discoverable_places p JOIN areas a ON a.id=p.area_id
        WHERE a.governorate_id=region.id AND p.operational_status IN ('open','unknown')
          AND ${range} ${cursor} ${categories} ${budgets} ${rating} ${unseen}
        ORDER BY p.id LIMIT ${take}
      ) sample
      WHERE region.administrative_code IN (${regions}) AND region.status='verified'
      ORDER BY sample.id LIMIT ${take}
    `;
    return records.map(row => row.id);
  }

  async findCatalogCandidates(tx: Prisma.TransactionClient, placeIds: readonly string[],
    preferences: MeetupPreferences, evaluatedAt: Date): Promise<MeetupCandidate[]> {
    if (!preferences.cityIds.length || !placeIds.length) return [];
    const ids = await tx.$queryRaw<Array<{ id: string }>>`
      SELECT p.id FROM discoverable_places p JOIN areas a ON a.id=p.area_id
      JOIN governorates g ON g.id=a.governorate_id
      WHERE p.id=ANY(${[...placeIds]}::uuid[]) AND g.administrative_code=ANY(${preferences.cityIds}::text[])
        AND p.operational_status IN ('open','unknown')
    `;
    const places = await tx.places.findMany({
      where: {
        id: { in: ids.map(row => row.id) },
        ...(preferences.categoryIds.length && {
          category_id: { in: preferences.categoryIds },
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
    const budget = { category_id: place.category_id, currency: place.place_budgets_via_place_id?.currency ?? null,
      price_level: place.place_budgets_via_place_id?.budget_level ?? null, place_prices: place.place_prices_via_place_id };
    const budgetLevel = this.budgets.resolve(budget);
    const budgets: readonly BudgetLevel[] = preferences.budgetLevels;
    if (budgets.length && !budgets.includes(budgetLevel)) return null;

    const rating = place.place_rating_statistics_via_place_id;
    const average = rating && rating.rating_count > 0 ? Number(rating.rating_sum) / rating.rating_count : null;
    if (preferences.minimumRating !== null && (average === null || average < preferences.minimumRating)) return null;
    if (preferences.requireOpenAtMeetupTime && !isNormalizedOpenAt(place, preferences.plannedMeetupAt ?? evaluatedAt)) return null;

    return {
      placeId: place.id,
      categoryId: place.category_id,
      budgetLevel,
      comparablePrice: this.budgets.comparablePrice(budget),
      averageRating: average,
      point: { latitude, longitude },
      bayesianRating: rating && rating.rating_count > 0 && prior !== null
        ? this.ratings.score(Number(rating.rating_sum), rating.rating_count, prior) : null,
    };
  }
}
