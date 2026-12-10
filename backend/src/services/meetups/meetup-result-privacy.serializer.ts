import { ratingStatistics } from "../../repositories/places/place-rating-statistics.repository.js";
import type { MeetupRecommendationRepository } from "../../repositories/meetups/meetup-recommendation.repository.js";
import type { MeetupCandidate } from "./meetup-candidate-filter.service.js";
import { catalogExplanationCodes, type MeetupCalculation, type MeetupResult,
  type MeetupGeographicMetrics, type PublicMeetupRecommendation } from "../../types/meetups/meetup-result.js";

type RankedPlace = Awaited<ReturnType<MeetupRecommendationRepository["list"]>>[number];

export class MeetupResultPrivacySerializer {
  calculation(record: MeetupCalculation, status: MeetupResult["status"],
    expiresAt = record.expires_at): NonNullable<MeetupResult["calculation"]> {
    return {
      id: record.id, inputVersion: record.input_version, attempt: record.attempt,
      optimizationPolicyVersion: record.optimization_policy_version,
      calculatedAt: record.completed_at, expiresAt,
      safeFailureCode: status === "STALE" ? null : record.failure_code ?? (status === "FAILED" ? "CALCULATION_FAILED" : null),
    };
  }

  recommendation(row: RankedPlace, eligible: MeetupCandidate, exposeMetrics = false): PublicMeetupRecommendation {
    const { recommendation, place, rating, city } = row;
    const { averageRating, ratingCount } = ratingStatistics(rating);
    const details = recommendation.ranking_details;
    const geographicMetrics = details && typeof details === "object" && !Array.isArray(details) && details.geographicMetrics;
    return {
      placeId: recommendation.place_id, place: { ...place, city }, rank: recommendation.rank, averageRating, ratingCount,
      budgetLevel: eligible.budgetLevel,
      explanationCodes: catalogExplanationCodes.filter(code => recommendation.explanation_codes.includes(code)),
      discoveryBatchId: recommendation.calculation_id,
      ...(exposeMetrics && geographicMetrics && { geographicMetrics: geographicMetrics as MeetupGeographicMetrics }),
    };
  }
}
