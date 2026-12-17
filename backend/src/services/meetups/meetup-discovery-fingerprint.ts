import { createHash } from "node:crypto";
import { meetupDiscoveryLimit, meetupRecommendationLimit, meetupSearchPolicy } from "../../config/meetup-discovery.js";
import type { MeetupPreferences } from "../../types/meetups/meetup-preferences.js";
import { meetupOptimizationPolicyVersion } from "../../types/meetups/meetup-result.js";

export function discoveryPreferenceKey(preferences: MeetupPreferences) {
  return [
    [...preferences.cityIds].sort(), [...preferences.categoryIds].sort(), [...preferences.budgetLevels].sort(),
    [...preferences.additionalPriorities].sort(), preferences.minimumRating,
    preferences.requireOpenAtMeetupTime, preferences.plannedMeetupAt,
    preferences.countryId ?? null, [...preferences.governorateIds ?? []].sort(),
    [...preferences.areaIds ?? []].sort(), preferences.optimization ?? "BALANCED",
  ];
}

export function discoveryFingerprint(preferences: MeetupPreferences) {
  return createHash("sha256").update(JSON.stringify([
    meetupOptimizationPolicyVersion, meetupDiscoveryLimit, meetupRecommendationLimit, discoveryPreferenceKey(preferences),
    ...(meetupSearchPolicy.routeRanking ? [meetupSearchPolicy.matrixCandidates, meetupSearchPolicy.matrixPairs] : []),
    ...(process.env.SMART_MEETUP_EXPANSION_METERS ? [meetupSearchPolicy.expansionMeters] : []),
  ])).digest("hex");
}
