import type { Prisma } from "@prisma/client";
import { defaultMeetupPreferences, type MeetupPreferences } from "../../types/meetups/meetup-preferences.js";
import type { MeetupSession } from "../../types/meetups/meetup-session.js";
import { ValidationError } from "../../utils/errors.js";

export class MeetupPreferencesRepository {
  async get(tx: Prisma.TransactionClient, session: MeetupSession): Promise<MeetupPreferences> {
    const row = await tx.meetup_preferences.findUnique({
      where: { meetup_session_id: session.id },
      include: {
        categories: { select: { category_id: true } },
        search_regions: {
          where: { search_region: { is_active: true } },
          select: { search_region_id: true },
        },
      },
    });
    if (!row) return defaultMeetupPreferences();
    return {
      cityIds: row.search_regions.map(region => region.search_region_id).sort(),
      categoryIds: row.categories.map(category => category.category_id).sort(),
      budgetLevels: row.selected_budget_levels.sort(),
      minimumRating: (row.minimum_rating?.toNumber() ?? null) as MeetupPreferences["minimumRating"],
      additionalPriorities: row.additional_priorities.filter(priority => priority !== "SHORTEST_DISTANCE").sort(),
      plannedMeetupAt: row.planned_meetup_at,
      requireOpenAtMeetupTime: row.require_open_at_meetup_time,
    };
  }

  async validateCategories(tx: Prisma.TransactionClient, ids: string[]) {
    if (!ids.length) return;
    const count = await tx.place_categories.count({ where: { id: { in: ids }, is_active: true } });
    if (ids.length !== count) throw new ValidationError("Unknown or inactive meetup category");
  }

  async replace(tx: Prisma.TransactionClient, sessionId: string, preferences: MeetupPreferences) {
    const data = {
      selected_budget_levels: preferences.budgetLevels,
      minimum_rating: preferences.minimumRating,
      additional_priorities: preferences.additionalPriorities,
      planned_meetup_at: preferences.plannedMeetupAt,
      require_open_at_meetup_time: preferences.requireOpenAtMeetupTime,
    };
    const where = { meetup_session_id: sessionId };
    await tx.meetup_preferences.upsert({ where, create: { ...where, ...data }, update: data });
    await tx.meetup_preference_search_regions.deleteMany({ where });
    if (preferences.cityIds.length) {
      await tx.meetup_preference_search_regions.createMany({
        data: preferences.cityIds.map(search_region_id => ({ ...where, search_region_id })),
      });
    }
    await tx.meetup_preference_categories.deleteMany({ where });
    if (preferences.categoryIds.length) {
      await tx.meetup_preference_categories.createMany({
        data: preferences.categoryIds.map(category_id => ({ ...where, category_id })),
      });
    }
  }

  async validateCities(tx: Prisma.TransactionClient, ids: string[]) {
    if (!ids.length) throw new ValidationError("Select at least one active meetup search region");
    const count = await tx.search_regions.count({ where: { id: { in: ids }, is_active: true } });
    if (ids.length !== count) throw new ValidationError("Unknown or inactive meetup search region");
  }

  searchRegions(tx: Pick<Prisma.TransactionClient, "search_regions">) {
    return tx.search_regions.findMany({
      where: { is_active: true },
      select: { id: true, name_en: true, name_ar: true },
      orderBy: { name_en: "asc" },
    });
  }

  filterOptions(tx: Pick<Prisma.TransactionClient, "place_categories">) {
    return tx.place_categories.findMany({
      where: { is_active: true },
      select: { id: true, name_en: true, name_ar: true },
      orderBy: [{ sort_order: "asc" }, { id: "asc" }],
    });
  }
}
