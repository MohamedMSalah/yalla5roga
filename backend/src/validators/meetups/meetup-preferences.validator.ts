import { z } from "zod";
import {
  minimumRatings, OptimizationPriority, searchRegionIdPattern, selectableBudgetLevels,
} from "../../types/meetups/meetup-preferences.js";

function distinctArray<T extends z.ZodType>(entry: T, minimum = 0) {
  return z.array(entry).min(minimum).refine(values => new Set(values).size === values.length, "Select each value at most once");
}

export const meetupPreferencesBody = z.strictObject({
  cityIds: distinctArray(z.string().regex(searchRegionIdPattern), 1),
  categoryIds: distinctArray(z.string().min(1).max(64)),
  budgetLevels: distinctArray(z.enum(selectableBudgetLevels)),
  minimumRating: z.literal(minimumRatings).nullable(),
  additionalPriorities: distinctArray(z.enum(OptimizationPriority)),
  plannedMeetupAt: z.iso.datetime({ offset: true }).transform(value => new Date(value)).nullable(),
  requireOpenAtMeetupTime: z.boolean(),
});
