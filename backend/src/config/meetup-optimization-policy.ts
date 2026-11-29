import { OptimizationPriority } from "../types/meetups/meetup-preferences.js";

export interface OptimizationPolicy {
  priorityWeights: Readonly<Record<OptimizationPriority, number>>;
}

export const meetupOptimizationPolicy: OptimizationPolicy = {
  priorityWeights: {
    TOP_RATED: 1,
    BUDGET_FRIENDLY: 1,
  },
};
