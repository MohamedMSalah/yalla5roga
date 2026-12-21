import { createHash } from "node:crypto";
import type { Prisma } from "@prisma/client";
import { getRoutingHealthService } from "../routing/valhalla-route-preview.service.js";
import type { MeetupSession } from "../../types/meetups/meetup-session.js";
import { meetupDiscoveryLimit, meetupRecommendationLimit, meetupSearchPolicy } from "../../config/meetup-discovery.js";
import type { MeetupPreferences } from "../../types/meetups/meetup-preferences.js";
import { meetupOptimizationPolicyVersion } from "../../types/meetups/meetup-result.js";

export function discoveryPreferenceKey(preferences: MeetupPreferences) {
  return [
    [...preferences.cityIds].sort(), [...preferences.categoryIds].sort(), [...preferences.budgetLevels].sort(),
    [...preferences.additionalPriorities].sort(), preferences.minimumRating,
    preferences.requireOpenAtMeetupTime, preferences.plannedMeetupAt,
    preferences.countryId ?? null, [...preferences.governorateIds ?? []].sort(),
    [...preferences.areaIds ?? []].sort(), preferences.optimization ?? "BALANCED",
  ];
}

export function discoveryFingerprint(preferences: MeetupPreferences) {
  return createHash("sha256").update(JSON.stringify([
    meetupOptimizationPolicyVersion, meetupDiscoveryLimit, meetupRecommendationLimit, discoveryPreferenceKey(preferences),
    ...(meetupSearchPolicy.routeRanking ? [meetupSearchPolicy.matrixCandidates, meetupSearchPolicy.matrixPairs] : []),
    ...(process.env.SMART_MEETUP_EXPANSION_METERS ? [meetupSearchPolicy.expansionMeters] : []),
  ])).digest("hex");
}

export async function currentRankingGraph() {
  if (!meetupSearchPolicy.routeRanking) return "geographic";
  return (await getRoutingHealthService()?.check({ signal: AbortSignal.timeout(4000) }))?.graphVersion ?? null;
}

// Use the existing consent/location dependency digest. Never store coordinates in a search key.
export async function sharedSearchKey(tx: Prisma.TransactionClient, session: MeetupSession,
  preferences: MeetupPreferences, graph: string | null) {
  if (!graph || !session.input_fingerprint) return null;
  const state = await tx.catalog_state.findUniqueOrThrow({ where: { catalog_key: "places" } });
  return createHash("sha256").update(JSON.stringify([
    "shared-v1", session.id, session.group_id, session.outing_id, session.input_version, session.input_fingerprint,
    discoveryFingerprint(preferences), meetupSearchPolicy.candidateLimit, meetupSearchPolicy.maxParticipants,
    graph, state.generation_id, String(state.revision),
  ])).digest("hex");
}
