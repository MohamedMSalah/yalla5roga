function limit(name: string, maximum: number, fallback = maximum) {
  const configured = Number(process.env[name]);
  return Number.isInteger(configured) && configured > 0 ? Math.min(configured, maximum) : fallback;
}

export const meetupDiscoveryLimit = limit("SMART_MEETUP_MAX_RESULTS", 50);
export const meetupRecommendationLimit = limit("SMART_MEETUP_BATCH_SIZE", meetupDiscoveryLimit,
  Math.min(10, meetupDiscoveryLimit));

export function expansionSteps(raw?: string) {
  const steps = raw?.split(",").map(value => Number(value.trim()));
  return steps && steps.length <= 8 && steps.every((n,i) => Number.isSafeInteger(n) && n > (steps[i-1] ?? 0) && n <= 128000)
    ? steps : [1500, 4000, 8000, 16000, 32000, 64000];
}

export const meetupSearchPolicy = {
  expansionMeters: expansionSteps(process.env.SMART_MEETUP_EXPANSION_METERS),
  routeRanking: process.env.SMART_MEETUP_ROUTE_RANKING === "true" && process.env.VALHALLA_ENABLED === "true",
  matrixCandidates: limit("SMART_MEETUP_MATRIX_CANDIDATES", 50, 20),
  matrixPairs: limit("SMART_MEETUP_MATRIX_PAIRS", 1500, 300),
  candidateLimit: limit("SMART_MEETUP_MAX_CANDIDATES", 500, 180),
  maxParticipants: limit("SMART_MEETUP_MAX_PARTICIPANTS", 30),
  maxConcurrentSearches: limit("SMART_MEETUP_MAX_CONCURRENT_SEARCHES", 16, 8),
  deadlineMs: limit("SMART_MEETUP_SEARCH_DEADLINE_MS", 90_000, 65_000),
} as const;
