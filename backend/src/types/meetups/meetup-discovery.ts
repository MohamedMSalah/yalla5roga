export const discoveryStages = [
  "search_started", "participant_validation", "shared_area_calculating",
  "expansion_started", "candidates_selected",
  "recommendations_ranking", "batch_results_ready", "search_completed",
  "search_failed", "search_deadline_reached", "search_cancelled", "search_exhausted", "search_limit_reached",
] as const;

export type DiscoveryStage = typeof discoveryStages[number];

export type DiscoveryEvent = {
  sessionId: string;
  searchId: string;
  batchId: string;
  inputVersion: number;
  stage: DiscoveryStage;
  candidateCount: number;
  rankedCount: number;
};
