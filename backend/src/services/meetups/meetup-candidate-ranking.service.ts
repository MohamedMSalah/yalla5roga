import { meetupOptimizationPolicy, type OptimizationPolicy } from "../../config/meetup-optimization-policy.js";
import { OptimizationPriority, type MeetupPreferences } from "../../types/meetups/meetup-preferences.js";
import type { MeetupRoutingMetrics } from "../../types/meetups/meetup-result.js";
import type { TravelEstimate } from "../../types/routing/routing-provider.js";
import type { MeetupCandidate } from "./meetup-candidate-filter.service.js";

export interface RoutedMeetupCandidate {
  candidate: MeetupCandidate;
  metrics: MeetupRoutingMetrics;
  estimates: TravelEstimate[];
}

export function usableMatrixCell(estimate: TravelEstimate) {
  return estimate.status === "REACHABLE" &&
    estimate.duration_seconds !== null && Number.isFinite(estimate.duration_seconds) && estimate.duration_seconds >= 0 &&
    estimate.distance_meters !== null && Number.isFinite(estimate.distance_meters) && estimate.distance_meters >= 0;
}

const optimizationWeights = {
  BALANCED: [0.27, 0.29, 0.15, 0.09, 0.20],
  SHORTEST_TOTAL_TIME: [0.64, 0.18, 0.04, 0.02, 0.12],
  SHORTEST_DISTANCE: [0.07, 0.07, 0.65, 0.11, 0.10],
  MAXIMUM_FAIRNESS: [0.13, 0.25, 0.06, 0.06, 0.50],
} as const;
const travelUtility = (value: number, scale: number) => scale / (scale + value);
const budgetUtility = { AFFORDABLE: 1, MODERATE: 0.6, EXPENSIVE: 0.2, UNKNOWN: 0 } as const;

function lowerIsBetter(values: readonly number[]) {
  const min = Math.min(...values), max = Math.max(...values);
  return (value: number) => min === max ? 0 : (max - value) / (max - min);
}

export class MeetupCandidateRankingService {
  constructor(private readonly policy: OptimizationPolicy = meetupOptimizationPolicy) {}

  rankRouted(candidates: readonly MeetupCandidate[], rows: readonly TravelEstimate[],
    participantIds: readonly string[], preferences: MeetupPreferences): RoutedMeetupCandidate[] {
    if (!participantIds.length) return [];
    const byPlace = new Map<string, Map<string, TravelEstimate>>();
    for (const row of rows) {
      if (!usableMatrixCell(row)) continue;
      const byPerson = byPlace.get(row.place_id) ?? new Map<string, TravelEstimate>();
      byPerson.set(row.participant_id, row);
      byPlace.set(row.place_id, byPerson);
    }
    const weights = optimizationWeights[preferences.optimization ?? "BALANCED"];
    const ranking: RoutedMeetupCandidate[] = [];
    for (const candidate of candidates) {
      const placeRows = byPlace.get(candidate.placeId);
      const estimates = participantIds.flatMap(id => placeRows?.get(id) ?? []);
      if (estimates.length !== participantIds.length) continue;
      const durations = estimates.map(row => row.duration_seconds!);
      const distances = estimates.map(row => row.distance_meters!);
      const total = durations.reduce((sum, duration) => sum + duration, 0);
      const max = Math.max(...durations);
      const mean = total / estimates.length;
      const spread = max - Math.min(...durations);
      const deviation = Math.sqrt(durations.reduce((sum, duration) => sum + (duration - mean) ** 2, 0) / estimates.length);
      const fairness = max ? 1 - spread / max : 1;
      const distance = distances.reduce((sum, meters) => sum + meters, 0);
      const meanDistance = distance / estimates.length;
      const maxDistance = Math.max(...distances);
      const [averageWeight, maxWeight, distanceWeight, maxDistanceWeight, fairnessWeight] = weights;
      const routeScore = averageWeight * travelUtility(mean, 1500) + maxWeight * travelUtility(max, 1500) +
        distanceWeight * travelUtility(meanDistance, 8000) + maxDistanceWeight * travelUtility(maxDistance, 8000) +
        fairnessWeight * fairness;
      const ratingWeight = preferences.additionalPriorities.includes("TOP_RATED") ? 0.16 : 0;
      const budgetWeight = preferences.additionalPriorities.includes("BUDGET_FRIENDLY") ? 0.16 : 0;
      const matchScore = (1 - ratingWeight - budgetWeight) * routeScore +
        ratingWeight * (candidate.bayesianRating ?? 0) / 5 + budgetWeight * budgetUtility[candidate.budgetLevel];
      ranking.push({ candidate, estimates, metrics: {
        participantCount: estimates.length, averageTravelTimeSeconds: mean, maximumTravelTimeSeconds: max,
        totalTravelTimeSeconds: total, averageTravelDistanceMeters: meanDistance, maximumTravelDistanceMeters: maxDistance,
        totalTravelDistanceMeters: distance, travelTimeSpreadSeconds: spread, travelTimeStdDevSeconds: deviation,
        fairnessScore: fairness, bayesianRating: candidate.bayesianRating, matchScore,
      } });
    }
    return ranking.sort((a, b) => b.metrics.matchScore - a.metrics.matchScore ||
      a.metrics.maximumTravelTimeSeconds - b.metrics.maximumTravelTimeSeconds ||
      Number(a.candidate.placeId > b.candidate.placeId) - Number(a.candidate.placeId < b.candidate.placeId));
  }

  rank(candidates: readonly MeetupCandidate[], preferences: MeetupPreferences): MeetupCandidate[] {
    const priorities: readonly OptimizationPriority[] = preferences.additionalPriorities;
    const weights = this.policy.priorityWeights;
    const byScore = (a: { candidate: MeetupCandidate; score: number },
      b: { candidate: MeetupCandidate; score: number }) =>
      b.score - a.score;
    const ranked = candidates.map(candidate => ({
      candidate,
      score: priorities.includes("TOP_RATED") ? (candidate.bayesianRating ?? 0) / 5 * weights.TOP_RATED : 0,
    })).sort(byScore);
    if (priorities.includes("BUDGET_FRIENDLY")) {
      const cohorts = new Map<string, { index: number; amount: number }[]>();
      ranked.forEach(({ candidate }, index) => {
        const price = candidate.comparablePrice;
        if (!price) return;
        const key = JSON.stringify([price.categoryId, price.basis, price.currency]);
        const cohort = cohorts.get(key) ?? [];
        cohort.push({ index, amount: price.amount });
        cohorts.set(key, cohort);
      });
      // Keep each price cohort in its existing slots. A price can only reorder comparable places.
      for (const cohort of cohorts.values()) {
        if (cohort.length < 2) continue;
        const affordability = lowerIsBetter(cohort.map(price => price.amount));
        const ordered = cohort.map(({ index, amount }) => ({
          ...ranked[index]!, score: ranked[index]!.score + affordability(amount) * weights.BUDGET_FRIENDLY,
        })).sort(byScore);
        cohort.forEach(({ index }, i) => { ranked[index] = ordered[i]!; });
      }
    }
    return ranked.map(item => item.candidate);
  }

}
