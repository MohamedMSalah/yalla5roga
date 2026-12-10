function limit(name: string, maximum: number, fallback = maximum) {
  const configured = Number(process.env[name]);
  return Number.isInteger(configured) && configured > 0 ? Math.min(configured, maximum) : fallback;
}

export const meetupDiscoveryLimit = limit("SMART_MEETUP_MAX_RESULTS", 50);
export const meetupRecommendationLimit = limit("SMART_MEETUP_BATCH_SIZE", meetupDiscoveryLimit,
  Math.min(10, meetupDiscoveryLimit));

export const meetupSearchPolicy = {
  expansionMeters: [1500, 4000, 8000, 16000, 32000, 64000],
  candidateLimit: limit("SMART_MEETUP_MAX_CANDIDATES", 500, 180),
  maxParticipants: limit("SMART_MEETUP_MAX_PARTICIPANTS", 30),
  maxConcurrentSearches: limit("SMART_MEETUP_MAX_CONCURRENT_SEARCHES", 16, 8),
  deadlineMs: limit("SMART_MEETUP_SEARCH_DEADLINE_MS", 90_000, 65_000),
} as const;
