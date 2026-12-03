export const discoveryStages = [
  "search_started", "participant_validation", "reachable_regions_calculating", "shared_region_calculating",
  "expansion_started", "expansion_geometry_ready", "candidates_selected", "routing_started", "routing_progress",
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
  routedCount: number;
};
