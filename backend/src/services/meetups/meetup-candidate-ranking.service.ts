import type { MeetupPreferences } from "../../types/meetups/meetup-preferences.js";
import type { MeetupGeographicMetrics } from "../../types/meetups/meetup-result.js";
import type { GeographicCandidate, MeetupCandidate } from "./meetup-candidate-filter.service.js";

export type RankedMeetupCandidate = { candidate: MeetupCandidate; metrics: MeetupGeographicMetrics };

const weights = {
  BALANCED: [0.32, 0.45, 0.23],
  SHORTEST_DISTANCE: [0.55, 0.32, 0.13],
  MAXIMUM_FAIRNESS: [0.17, 0.48, 0.35],
} as const;
const distanceUtility = (meters: number) => 8000 / (8000 + meters);
const budgetUtility = { AFFORDABLE: 1, MODERATE: 0.6, EXPENSIVE: 0.2, UNKNOWN: 0 } as const;

export class MeetupCandidateRankingService {
  rank(candidates: readonly GeographicCandidate[], preferences: MeetupPreferences, limit: number,
    travelSeconds?: ReadonlyMap<string, number[]>): RankedMeetupCandidate[] {
    const [averageWeight, maximumWeight, fairnessWeight] = weights[preferences.optimization ?? "BALANCED"];
    const ratingWeight = preferences.additionalPriorities.includes("TOP_RATED") ? 0.16 : 0;
    const budgetWeight = preferences.additionalPriorities.includes("BUDGET_FRIENDLY") ? 0.16 : 0;
    const pool = candidates.map(({ candidate, distancesMeters }) => {
      const participantCount = distancesMeters.length;
      const averageDistanceMeters = distancesMeters.reduce((sum, meters) => sum + meters, 0) / participantCount;
      const maximumDistanceMeters = Math.max(...distancesMeters);
      const distanceSpreadMeters = maximumDistanceMeters - Math.min(...distancesMeters);
      const fairnessScore = distanceUtility(distanceSpreadMeters);
      const geographicScore = averageWeight * distanceUtility(averageDistanceMeters) +
        maximumWeight * distanceUtility(maximumDistanceMeters) + fairnessWeight * fairnessScore;
      const durations = travelSeconds?.get(candidate.placeId);
      let accessibility = geographicScore;
      if (durations?.length === participantCount) {
        const average = durations.reduce((sum, seconds) => sum + seconds, 0) / participantCount;
        const longest = Math.max(...durations);
        const utility = (seconds: number) => 1800 / (1800 + seconds);
        const travelScore = averageWeight * utility(average) + maximumWeight * utility(longest) +
          fairnessWeight * utility(longest - Math.min(...durations));
        accessibility = (geographicScore + travelScore) / 2;
      }
      // Without first-party feedback, leave this venue's accessibility score unchanged.
      const ratingUtility = candidate.bayesianRating == null ? accessibility : candidate.bayesianRating / 5;
      const matchScore = (1 - ratingWeight - budgetWeight) * accessibility +
        ratingWeight * ratingUtility + budgetWeight * budgetUtility[candidate.budgetLevel];
      return { candidate, metrics: { participantCount, averageDistanceMeters, maximumDistanceMeters,
        distanceSpreadMeters, fairnessScore, bayesianRating: candidate.bayesianRating, matchScore } };
    });

    // A bounded repetition penalty keeps different categories and physical
    // branches in contention without overruling meaningful distance differences.
    const ranked: RankedMeetupCandidate[] = [];
    const brands = new Map<string, number>();
    const categories = new Map<string, number>();
    const timesUsed = (counts: Map<string, number>, id: string | null | undefined) => id ? counts.get(id) ?? 0 : 0;
    const score = ({ candidate, metrics }: RankedMeetupCandidate) => metrics.matchScore -
      Math.min(0.09, 0.035 * timesUsed(brands, candidate.brandId)) -
      Math.min(0.045, 0.015 * timesUsed(categories, candidate.categoryId));

    while (pool.length && ranked.length < limit) {
      // Diversity penalties change after each selection. Only the next
      // winner is needed, so scan once using the same deterministic ties.
      let best = 0;
      let bestScore = score(pool[0]);
      for (let i = 1; i < pool.length; i++) {
        const value = score(pool[i]);
        const order = bestScore - value ||
          pool[i].metrics.maximumDistanceMeters - pool[best].metrics.maximumDistanceMeters ||
          pool[i].candidate.placeId.localeCompare(pool[best].candidate.placeId);
        if (order < 0) {
          best = i;
          bestScore = value;
        }
      }
      const [selected] = pool.splice(best, 1);
      ranked.push(selected);
      const { brandId, categoryId } = selected.candidate;
      if (brandId) brands.set(brandId, timesUsed(brands, brandId) + 1);
      if (categoryId) categories.set(categoryId, timesUsed(categories, categoryId) + 1);
    }
    return ranked;
  }
}
