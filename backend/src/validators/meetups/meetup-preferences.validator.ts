import { z } from "zod";
import {
  minimumRatings, OptimizationPriority, searchRegionIdPattern, selectableBudgetLevels,
} from "../../types/meetups/meetup-preferences.js";
import { meetupOptimizations } from "../../types/meetups/meetup-session.js";

export const meetupFilterSelectionLimit = 64;

function distinctArray<T extends z.ZodType>(entry: T) {
  return z.array(entry).max(meetupFilterSelectionLimit)
    .refine(values => new Set(values).size === values.length, "Select each value at most once");
}

const geographicId = z.uuid().transform(value => value.toLowerCase());
export const meetupAreaIds = distinctArray(geographicId);

export const meetupPreferencesBody = z.strictObject({
  countryId: geographicId.optional(),
  governorateIds: distinctArray(geographicId).optional(),
  cityIds: distinctArray(z.string().regex(searchRegionIdPattern)).default([]),
  categoryIds: distinctArray(z.string().min(1).max(64)).default([]),
  budgetLevels: distinctArray(z.enum(selectableBudgetLevels)).default([]),
  minimumRating: z.literal(minimumRatings).nullable().default(null),
  additionalPriorities: distinctArray(z.enum(OptimizationPriority)).default([]),
  plannedMeetupAt: z.iso.datetime({ offset: true }).transform(value => new Date(value)).nullable().default(null),
  requireOpenAtMeetupTime: z.boolean().default(false),
  optimization: z.enum(meetupOptimizations).optional(),
});
