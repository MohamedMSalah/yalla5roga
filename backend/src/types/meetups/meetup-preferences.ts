import type { MeetupOptimization } from "./meetup-session.js";

export const selectableBudgetLevels = ["AFFORDABLE", "MODERATE", "EXPENSIVE"] as const;
export const BudgetLevel = { AFFORDABLE: "AFFORDABLE", MODERATE: "MODERATE", EXPENSIVE: "EXPENSIVE", UNKNOWN: "UNKNOWN" } as const;
export type BudgetLevel = typeof BudgetLevel[keyof typeof BudgetLevel];

export const OptimizationPriority = { TOP_RATED: "TOP_RATED", BUDGET_FRIENDLY: "BUDGET_FRIENDLY" } as const;
export type OptimizationPriority = typeof OptimizationPriority[keyof typeof OptimizationPriority];
export const minimumRatings = [3, 4, 4.5] as const;
export const searchRegionIdPattern = /^[A-Z]{2}-[A-Z0-9]{1,12}$/;

export interface MeetupPreferences {
  cityIds: string[];
  countryId?: string;
  governorateIds?: string[];
  areaIds?: string[];
  optimization?: MeetupOptimization;
  categoryIds: string[];
  budgetLevels: (typeof selectableBudgetLevels)[number][];
  minimumRating: typeof minimumRatings[number] | null;
  additionalPriorities: OptimizationPriority[];
  plannedMeetupAt: Date | null;
  requireOpenAtMeetupTime: boolean;
}

export function defaultMeetupPreferences(): MeetupPreferences {
  return {
    cityIds: [],
    categoryIds: [],
    budgetLevels: [],
    minimumRating: null,
    additionalPriorities: [],
    plannedMeetupAt: null,
    requireOpenAtMeetupTime: false,
  };
}
