import type { Prisma, meetup_preference_budgets_budget_level } from "@prisma/client";
import { defaultMeetupPreferences, minimumRatings, OptimizationPriority, type MeetupPreferences } from "../../types/meetups/meetup-preferences.js";
import type { MeetupOptimization, MeetupSession } from "../../types/meetups/meetup-session.js";
import { ValidationError } from "../../utils/errors.js";

const budgetToWire = { affordable: "AFFORDABLE", moderate: "MODERATE", expensive: "EXPENSIVE" } as const;
const budgetToRow: Record<MeetupPreferences["budgetLevels"][number], meetup_preference_budgets_budget_level> = {
  AFFORDABLE: "affordable", MODERATE: "moderate", EXPENSIVE: "expensive",
};

const activeRegion = {
  status: "verified", countries_ref: { is_active: true },
} satisfies Prisma.governoratesWhereInput;

const optimizationToRow = {
  BALANCED: "balanced", SHORTEST_TOTAL_TIME: "fastest_overall", SHORTEST_DISTANCE: "shortest_distance",
  MAXIMUM_FAIRNESS: "equal_travel",
} as const;
const optimizationToWire = {
  balanced: "BALANCED", fastest_overall: "SHORTEST_TOTAL_TIME", shortest_distance: "SHORTEST_DISTANCE",
  equal_travel: "MAXIMUM_FAIRNESS",
} as const;

export class MeetupPreferencesRepository {
  async get(tx: Prisma.TransactionClient, session: MeetupSession): Promise<MeetupPreferences> {
    const row = await tx.meetup_preferences.findUnique({
      where: { meetup_session_id: session.id },
      include: {
        meetup_preference_categories_via_meetup_session_id: { select: { category_id: true } },
        meetup_preference_governorates_via_meetup_session_id: {
          select: { governorate_id: true, governorates_ref: { select: { administrative_code: true } } },
        },
        meetup_preference_budgets_via_meetup_session_id: { select: { budget_level: true } },
      },
    });
    if (!row) return defaultMeetupPreferences();
    return {
      countryId: row.country_id,
      governorateIds: row.meetup_preference_governorates_via_meetup_session_id.map(link => link.governorate_id).sort(),
      optimization: optimizationToWire[row.optimization_mode],
      cityIds: row.meetup_preference_governorates_via_meetup_session_id
        .flatMap(link => link.governorates_ref.administrative_code ?? []).sort(),
      categoryIds: row.meetup_preference_categories_via_meetup_session_id.map(link => link.category_id).sort(),
      budgetLevels: row.meetup_preference_budgets_via_meetup_session_id.map(link => budgetToWire[link.budget_level]).sort(),
      minimumRating: minimumRatings.find(rating => rating === row.minimum_rating?.toNumber()) ?? null,
      additionalPriorities: [
        ...(row.prioritize_top_rated ? [OptimizationPriority.TOP_RATED] : []),
        ...(row.prioritize_low_budget ? [OptimizationPriority.BUDGET_FRIENDLY] : []),
      ].sort(),
      plannedMeetupAt: row.planned_meetup_at,
      requireOpenAtMeetupTime: row.require_open_at_time,
    };
  }

  async optimization(tx: Prisma.TransactionClient, sessionId: string): Promise<MeetupOptimization> {
    const row = await tx.meetup_preferences.findUnique({
      where: { meetup_session_id: sessionId }, select: { optimization_mode: true },
    });
    return optimizationToWire[row?.optimization_mode ?? "balanced"];
  }

  async updateOptimization(tx: Prisma.TransactionClient, sessionId: string, optimization: MeetupOptimization) {
    const mode = optimizationToRow[optimization];
    if (await this.optimization(tx, sessionId) === optimization) return;
    const country = await this.defaultCountry(tx);
    await tx.meetup_preferences.upsert({
      where: { meetup_session_id: sessionId },
      create: { meetup_session_id: sessionId, country_id: country.id, optimization_mode: mode },
      update: { optimization_mode: mode },
    });
  }

  private async defaultCountry(tx: Prisma.TransactionClient) {
    const country = await tx.countries.findUnique({ where: { iso2: "EG", is_active: true }, select: { id: true } });
    if (!country) throw new ValidationError("No active meetup country is configured");
    return country;
  }

  async validateCategories(tx: Prisma.TransactionClient, ids: string[]) {
    if (!ids.length) return;
    const count = await tx.place_categories.count({ where: { id: { in: ids }, is_active: true, category_groups_ref: { is_active: true } } });
    if (ids.length !== count) throw new ValidationError("Unknown or inactive meetup category");
  }

  async replace(tx: Prisma.TransactionClient, sessionId: string, preferences: MeetupPreferences) {
    const { regions, countryId } = await this.validateGeography(tx, preferences);
    const where = { meetup_session_id: sessionId };
    const data = {
      country_id: countryId, minimum_rating: preferences.minimumRating,
      prioritize_top_rated: preferences.additionalPriorities.includes(OptimizationPriority.TOP_RATED),
      prioritize_low_budget: preferences.additionalPriorities.includes(OptimizationPriority.BUDGET_FRIENDLY),
      planned_meetup_at: preferences.plannedMeetupAt, require_open_at_time: preferences.requireOpenAtMeetupTime,
      ...(preferences.optimization && { optimization_mode: optimizationToRow[preferences.optimization] }),
    };
    // Old geography links must be removed before checking the new country association.
    await tx.meetup_preference_governorates.deleteMany({ where });
    await tx.meetup_preferences.upsert({ where, create: { ...where, ...data }, update: data });
    if (regions.length) await tx.meetup_preference_governorates.createMany({
      data: regions.map(region => ({ ...where, governorate_id: region.id })),
    });
    await tx.meetup_preference_categories.deleteMany({ where });
    if (preferences.categoryIds.length) await tx.meetup_preference_categories.createMany({
      data: preferences.categoryIds.map(category_id => ({ ...where, category_id })),
    });
    await tx.meetup_preference_budgets.deleteMany({ where });
    if (preferences.budgetLevels.length) await tx.meetup_preference_budgets.createMany({
      data: preferences.budgetLevels.map(level => ({ ...where, budget_level: budgetToRow[level] })),
    });
  }

  async validateGeography(tx: Prisma.TransactionClient, prefs: MeetupPreferences) {
    const ids = prefs.governorateIds ?? [];
    const aliases = await this.selectedRegions(tx, [], prefs.cityIds, prefs.countryId);
    const regions = ids.length ? await this.selectedRegions(tx, ids, [], prefs.countryId) : aliases;
    if (aliases.some(alias => !regions.some(region => region.id === alias.id)) ||
        new Set(regions.map(region => region.country_id)).size > 1) {
      throw new ValidationError("Select verified meetup regions in one active country");
    }
    const countryId = prefs.countryId ?? regions[0]?.country_id ?? (await this.defaultCountry(tx)).id;
    if (prefs.countryId && !await tx.countries.findUnique({
      where: { id: prefs.countryId, is_active: true }, select: { id: true },
    })) throw new ValidationError("Select an active meetup country");
    if (prefs.areaIds?.length) {
      const count = await tx.areas.count({ where: { id: { in: prefs.areaIds }, status: "verified",
        governorates_ref: { ...activeRegion, country_id: countryId,
          ...(regions.length > 0 && { id: { in: regions.map(region => region.id) } }) },
      } });
      if (count !== prefs.areaIds.length) throw new ValidationError("Select verified areas within the selected meetup geography");
    }
    return { regions, countryId };
  }

  private async selectedRegions(tx: Prisma.TransactionClient, ids: string[], codes: string[], countryId?: string) {
    if (!ids.length && !codes.length) return [];
    const regions = await tx.governorates.findMany({
      where: { ...activeRegion, country_id: countryId,
        ...(ids.length ? { id: { in: ids } } : { administrative_code: { in: codes } }) },
      select: { id: true, country_id: true, administrative_code: true },
    });
    if (regions.length !== ids.length + codes.length) throw new ValidationError("Select verified meetup regions in one active country");
    return regions;
  }

  async searchRegions(tx: Pick<Prisma.TransactionClient, "governorates">) {
    const rows = await tx.governorates.findMany({
      where: { ...activeRegion, administrative_code: { not: null } },
      select: { administrative_code: true, name_en: true, name_ar: true },
      orderBy: [{ name_en: "asc" }, { administrative_code: "asc" }],
    });
    return rows.flatMap(({ administrative_code, ...row }) => administrative_code ? [{ id: administrative_code, ...row }] : []);
  }

  async geographyOptions(tx: Pick<Prisma.TransactionClient, "countries" | "governorates" | "areas">) {
    const [countries, governorates, areas] = await Promise.all([
      tx.countries.findMany({ where: { is_active: true }, select: { id: true, iso2: true, name_en: true, name_ar: true },
        orderBy: [{ name_en: "asc" }, { id: "asc" }] }),
      tx.governorates.findMany({ where: activeRegion,
        select: { id: true, country_id: true, administrative_code: true, name_en: true, name_ar: true },
        orderBy: [{ name_en: "asc" }, { id: "asc" }] }),
      tx.areas.findMany({ where: { status: "verified", governorates_ref: activeRegion },
        select: { id: true, governorate_id: true, name_en: true, name_ar: true },
        orderBy: [{ name_en: "asc" }, { id: "asc" }] }),
    ]);
    return { countries, governorates, areas };
  }

  filterOptions(tx: Pick<Prisma.TransactionClient, "place_categories">) {
    return tx.place_categories.findMany({
      where: { is_active: true, category_groups_ref: { is_active: true } },
      select: { id: true, name_en: true, name_ar: true },
      orderBy: [{ sort_order: "asc" }, { id: "asc" }],
    });
  }
}
