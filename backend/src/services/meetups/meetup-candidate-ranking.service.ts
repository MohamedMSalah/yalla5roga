import { meetupOptimizationPolicy, type OptimizationPolicy } from "../../config/meetup-optimization-policy.js";
import { OptimizationPriority, type MeetupPreferences } from "../../types/meetups/meetup-preferences.js";
import type { MeetupCandidate } from "./meetup-candidate-filter.service.js";

function lowerIsBetter(values: readonly number[]) {
  const min = Math.min(...values), max = Math.max(...values);
  return (value: number) => min === max ? 0 : (max - value) / (max - min);
}

export class MeetupCandidateRankingService {
  constructor(private readonly policy: OptimizationPolicy = meetupOptimizationPolicy) {}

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

  sample(candidates: readonly MeetupCandidate[], preferences: MeetupPreferences, limit: number) {
    const ranked = this.rank(candidates, preferences);
    if (preferences.categoryIds.length) return ranked.slice(0, limit);

    const byCategory = new Map<string | null, MeetupCandidate[]>();
    for (const candidate of ranked) {
      const group = byCategory.get(candidate.categoryId) ?? [];
      group.push(candidate);
      byCategory.set(candidate.categoryId, group);
    }
    const sample: MeetupCandidate[] = [];
    for (let round = 0; sample.length < Math.min(limit, ranked.length); round++) {
      for (const group of byCategory.values()) {
        if (group[round]) sample.push(group[round]);
        if (sample.length === limit) break;
      }
    }
    return sample;
  }
}
