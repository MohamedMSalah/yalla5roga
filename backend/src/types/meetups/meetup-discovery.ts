export const discoveryStages = [
  "search_started", "candidates_selected", "routing_started", "routing_progress",
  "expansion_started", "expansion_geometry_ready", "batch_results_ready", "search_completed",
  "search_failed", "search_cancelled", "search_exhausted", "search_limit_reached",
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
  geometry?: { cityId: string; boundary: unknown }[];
};
