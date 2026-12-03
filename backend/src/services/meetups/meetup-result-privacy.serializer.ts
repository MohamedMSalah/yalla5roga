import { ratingStatistics } from "../../repositories/places/place-rating-statistics.repository.js";
import type { MeetupRecommendationRepository } from "../../repositories/meetups/meetup-recommendation.repository.js";
import type { MeetupCandidate } from "./meetup-candidate-filter.service.js";
import type { RoutingParticipant, TravelEstimate } from "../../types/routing/routing-provider.js";
import { catalogExplanationCodes, type MeetupCalculation, type MeetupResult,
  type MeetupRoutingMetrics, type PublicMeetupRecommendation } from "../../types/meetups/meetup-result.js";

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

  recommendation(row: RankedPlace, eligible: MeetupCandidate, uid: string, caller?: RoutingParticipant,
    exposeMetrics = false): PublicMeetupRecommendation {
    const { recommendation, place, rating, city, estimates } = row;
    const { averageRating, ratingCount } = ratingStatistics(rating);
    const own = estimates.find(estimate => estimate.participant_id === uid) ??
      (caller?.id === uid ? this.unavailableEstimate(caller, recommendation.place_id, recommendation.created_at) : undefined);
    const travelEstimates = own ? [own] : [];
    const details = recommendation.ranking_details;
    const routingMetrics = details && typeof details === "object" && !Array.isArray(details) && details.routingMetrics;
    return {
      placeId: recommendation.place_id, place: { ...place, city }, rank: recommendation.rank, averageRating, ratingCount,
      budgetLevel: eligible.budgetLevel,
      explanationCodes: catalogExplanationCodes.filter(code => recommendation.explanation_codes.includes(code)),
      discoveryBatchId: recommendation.calculation_id,
      travelEstimates, myTravelTimeSeconds: own?.duration_seconds ?? null, myRoadDistanceMeters: own?.distance_meters ?? null,
      estimateStatus: own?.status ?? "TEMPORARILY_UNAVAILABLE",
      ...(exposeMetrics && routingMetrics && { routingMetrics: routingMetrics as MeetupRoutingMetrics }),
    };
  }

  private unavailableEstimate(caller: RoutingParticipant, placeId: string, calculatedAt: Date): TravelEstimate {
    return {
      participant_id: caller.id, place_id: placeId, transportation_mode: caller.profile?.mode ?? null,
      duration_seconds: null, distance_meters: null,
      status: !caller.origin ? "STARTING_LOCATION_REQUIRED" : !caller.routingAuthorized ? "ROUTING_CONSENT_REQUIRED" :
        !caller.profile ? "TRANSPORTATION_MODE_REQUIRED" : "TEMPORARILY_UNAVAILABLE",
      reason_code: null, estimate_quality: null, calculated_at: calculatedAt.toISOString(), routing_graph_version: null,
    };
  }
}
