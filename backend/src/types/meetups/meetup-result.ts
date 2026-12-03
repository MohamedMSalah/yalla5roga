import type { meetup_calculations, meetup_recommendations, place_budgets_budget_level } from "@prisma/client";
import type { BudgetLevel, MeetupPreferences } from "./meetup-preferences.js";
import type { TravelEstimate } from "../routing/routing-provider.js";
import { wireCalculationStatus, type CalculationStatus, type wireSessionStatus } from "./meetup-session.js";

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

type MeetupPlaceSummary = {
  id: string; name: string; name_ar: string | null; name_en: string | null; area: string; address: string | null;
  vibe: string; category_id: string; status: string; latitude: number; longitude: number;
  price_level: place_budgets_budget_level | null; cover_image_url: string; source: string;
  branch_name: string | null; brand_id: string | null;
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
  status: CalculationStatus;
  sessionStatus: (typeof wireSessionStatus)[keyof typeof wireSessionStatus];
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
export function catalogCalculationStatus(
  record: Pick<MeetupCalculation, "status" | "candidate_count" | "completed_at" | "included_participant_count" | "intended_participant_count">,
): CalculationStatus {
  if (record.status === "routing_unavailable" && record.completed_at && record.candidate_count > 0) {
    return record.included_participant_count > 0 && record.included_participant_count < record.intended_participant_count
      ? "PARTIAL" : "READY";
  }
  return wireCalculationStatus[record.status];
}
