import type { meetup_calculations, meetup_calculation_status, meetup_recommendations, meetup_session_status, places } from "@prisma/client";
import type { BudgetLevel, MeetupPreferences } from "./meetup-preferences.js";
import type { TravelEstimate } from "../routing/routing-provider.js";

export type MeetupCalculation = meetup_calculations;
export type MeetupRecommendation = meetup_recommendations;
export const meetupOptimizationPolicyVersion = "3";
export { meetupDiscoveryLimit, meetupRecommendationLimit } from "../../config/meetup-discovery.js";

export const catalogExplanationCodes = [
  "MATCHES_CATEGORY", "MATCHES_BUDGET", "MEETS_MINIMUM_RATING", "OPEN_AT_MEETUP_TIME",
] as const;

export function meetupCatalogExplanations(preferences: MeetupPreferences) {
  const [category, budget, rating, openingHours] = catalogExplanationCodes;
  return [
    ...(preferences.categoryIds.length ? [category] : []),
    ...(preferences.budgetLevels.length ? [budget] : []),
    ...(preferences.minimumRating !== null ? [rating] : []),
    ...(preferences.requireOpenAtMeetupTime ? [openingHours] : []),
  ];
}

type MeetupPlaceSummary = Pick<places, "id" | "name" | "name_ar" | "name_en" | "area" | "address" |
  "vibe" | "category_id" | "status" | "latitude" | "longitude" | "price_level" | "cover_image_url" |
  "source" | "branch_name" | "brand_id"> & {
  branch_id: string;
  brand_name: string | null;
  branch_count: number;
  vibes: string[];
  city: { id: string; name_en: string; name_ar: string };
};

export interface PublicMeetupRecommendation {
  placeId: string;
  place: MeetupPlaceSummary;
  rank: number;
  averageRating: number | null;
  ratingCount: number;
  budgetLevel: BudgetLevel;
  explanationCodes: (typeof catalogExplanationCodes)[number][];
  discoveryBatchId: string;
  travelEstimates: readonly TravelEstimate[];
  myTravelTimeSeconds: number | null;
  myRoadDistanceMeters: number | null;
  estimateStatus: TravelEstimate["status"];
}

export type MeetupResult = {
  status: meetup_calculation_status;
  sessionStatus: meetup_session_status;
  inputVersion: number;
  intendedParticipantCount: number;
  includedParticipantCount: number;
  unavailableParticipantCount: number;
  isPartial: boolean;
  discovery: {
    discoveredPlaceCount: number;
    status: "MORE_POSSIBLE" | "EXHAUSTED" | "LIMIT_REACHED";
  };
  preferences: MeetupPreferences;
  calculation: {
    id: string;
    inputVersion: number;
    attempt: number;
    optimizationPolicyVersion: string;
    calculatedAt: Date | null;
    expiresAt: Date | null;
    safeFailureCode: string | null;
  } | null;
  recommendations: readonly PublicMeetupRecommendation[];
};
