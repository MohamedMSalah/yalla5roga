import { valhallaMaxIsochroneMinutes } from "./valhalla.js";

function limit(name: string, maximum: number, fallback = maximum) {
  const configured = Number(process.env[name]);
  return Number.isInteger(configured) && configured > 0 ? Math.min(configured, maximum) : fallback;
}

export const meetupDiscoveryLimit = limit("SMART_MEETUP_MAX_RESULTS", 50);
// A Smart Meetup search publishes its complete ranked result set in one batch
// (up to the discovery limit). The client reveals cached rows progressively.
export const meetupRecommendationLimit = limit("SMART_MEETUP_BATCH_SIZE", 50);

const configuredContours = process.env.SMART_MEETUP_CONTOURS_MINUTES?.split(",").map(Number);
export const meetupSearchPolicy = {
  contours: configuredContours?.length && configuredContours.length <= 8 &&
    configuredContours.every((minutes, i) => Number.isInteger(minutes) && minutes >= 1 && minutes <= valhallaMaxIsochroneMinutes &&
      (i === 0 || minutes > configuredContours[i - 1]!)) ? configuredContours : [15, 25, 40, 60, 90],
  candidateLimit: limit("SMART_MEETUP_MAX_ROUTED_CANDIDATES", 500, 180),
  candidateBatch: limit("SMART_MEETUP_MATRIX_CANDIDATE_BATCH", 100, 40),
  maxParticipants: limit("SMART_MEETUP_MAX_ROUTING_PARTICIPANTS", 30),
  maxConcurrentSearches: limit("SMART_MEETUP_MAX_CONCURRENT_SEARCHES", 16, 8),
  deadlineMs: limit("SMART_MEETUP_SEARCH_DEADLINE_MS", 90_000, 65_000),
} as const;
