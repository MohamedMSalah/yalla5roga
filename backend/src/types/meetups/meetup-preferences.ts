import { meetup_budget_level } from "@prisma/client";

export const BudgetLevel = { ...meetup_budget_level, UNKNOWN: "UNKNOWN" } as const;
export type BudgetLevel = typeof BudgetLevel[keyof typeof BudgetLevel];
export const selectableBudgetLevels = Object.values(meetup_budget_level);

export const OptimizationPriority = { TOP_RATED: "TOP_RATED", BUDGET_FRIENDLY: "BUDGET_FRIENDLY" } as const;
export type OptimizationPriority = typeof OptimizationPriority[keyof typeof OptimizationPriority];
export const minimumRatings = [3, 4, 4.5] as const;
export const searchRegionIdPattern = /^[A-Z]{2}-[A-Z0-9]{1,12}$/;

export interface MeetupPreferences {
  cityIds: string[];
  categoryIds: string[];
  budgetLevels: meetup_budget_level[];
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
