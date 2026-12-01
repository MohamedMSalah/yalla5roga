import { ratingStatistics } from "../../repositories/places/place-rating-statistics.repository.js";
import type { MeetupRecommendationRepository } from "../../repositories/meetups/meetup-recommendation.repository.js";
import type { MeetupCandidate } from "./meetup-candidate-filter.service.js";
import type { TravelEstimate } from "../../types/routing/routing-provider.js";
import { catalogExplanationCodes, type MeetupCalculation, type MeetupResult,
  type PublicMeetupRecommendation } from "../../types/meetups/meetup-result.js";

type RankedPlace = Awaited<ReturnType<MeetupRecommendationRepository["list"]>>[number];

export class MeetupResultPrivacySerializer {
  calculation(record: MeetupCalculation, status: MeetupResult["status"],
    expiresAt = record.expires_at): NonNullable<MeetupResult["calculation"]> {
    return {
      id: record.id, inputVersion: record.input_version, attempt: record.attempt,
      optimizationPolicyVersion: record.optimization_policy_version,
      calculatedAt: record.calculated_at, expiresAt,
      safeFailureCode: status === "FAILED" ? "CALCULATION_FAILED" : null,
    };
  }

  recommendation(row: RankedPlace, eligible: MeetupCandidate, uid: string, includeEstimates = true): PublicMeetupRecommendation {
    const { recommendation, place, rating, city } = row;
    const { averageRating, ratingCount } = ratingStatistics(rating);
    const estimates = recommendation.travel_estimates as unknown as TravelEstimate[] | null;
    const own = includeEstimates ? estimates?.find(estimate => estimate.participant_id === uid) : undefined;
    const travelEstimates = own ? [own] : [];
    return {
      placeId: recommendation.place_id, place: { ...place, city: city! }, rank: recommendation.rank, averageRating, ratingCount,
      budgetLevel: eligible.budgetLevel,
      explanationCodes: catalogExplanationCodes.filter(code => recommendation.explanation_codes.includes(code)),
      discoveryBatchId: recommendation.calculation_id,
      travelEstimates, myTravelTimeSeconds: own?.duration_seconds ?? null, myRoadDistanceMeters: own?.distance_meters ?? null,
      estimateStatus: own?.status ?? "TEMPORARILY_UNAVAILABLE",
    };
  }
}
