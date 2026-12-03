import assert from "node:assert/strict";
import test from "node:test";
import { MeetupCandidateRankingService } from "../src/services/meetups/meetup-candidate-ranking.service.js";
import type { MeetupCandidate } from "../src/services/meetups/meetup-candidate-filter.service.js";
import { defaultMeetupPreferences } from "../src/types/meetups/meetup-preferences.js";
import type { TravelEstimate } from "../src/types/routing/routing-provider.js";

const ranker = new MeetupCandidateRankingService();
const place = (id: string, bayesianRating = 4): MeetupCandidate => ({
  placeId: id, categoryId: "cafes", budgetLevel: "MODERATE", comparablePrice: null,
  point: { latitude: 30, longitude: 31 }, averageRating: 5, bayesianRating,
});
const estimate = (id: string, participant: string, duration: number | null, distance = duration): TravelEstimate => ({
  place_id: id, participant_id: participant, transportation_mode: "CAR", duration_seconds: duration,
  distance_meters: distance, status: duration === null ? "UNREACHABLE" : "REACHABLE", reason_code: null,
  estimate_quality: duration === null ? null : "ESTIMATED", calculated_at: new Date(0).toISOString(),
  routing_graph_version: "test-graph",
});

test("balanced ranking penalizes a substantially worse trip for one participant", () => {
  const ranked = ranker.rankRouted([place("skewed"), place("balanced")], [
    estimate("skewed", "a", 60), estimate("skewed", "b", 1500),
    estimate("balanced", "a", 840), estimate("balanced", "b", 960),
  ], ["a", "b"], defaultMeetupPreferences());
  assert.deepEqual(ranked.map(row => row.candidate.placeId), ["balanced", "skewed"]);
  assert.equal(ranked[0]?.metrics.totalTravelTimeSeconds, 1800);
  assert.equal(ranked[0]?.metrics.travelTimeStdDevSeconds, 60);
});

test("routing results need a valid matrix cell for every one of six participants", () => {
  const ids = ["a", "b", "c", "d", "e", "f"];
  const ranked = ranker.rankRouted([place("all"), place("missing"), place("unreachable"), place("invalid")], [
    ...ids.map(id => estimate("all", id, 0)),
    ...ids.slice(0, 5).map(id => estimate("missing", id, 450)),
    ...ids.map(id => estimate("unreachable", id, id === "f" ? null : 500)),
    ...ids.map(id => estimate("invalid", id, 400, id === "f" ? -20 : 150)),
  ], ids, defaultMeetupPreferences());
  assert.deepEqual(ranked.map(row => row.candidate.placeId), ["all"]);
  assert.equal(ranked[0]?.metrics.participantCount, 6);
});

test("distance, time and confidence-aware rating priorities change the order deterministically", () => {
  const places = [place("d", 4.1), place("t", 4.8), place("r", 4.8)];
  const rows = [estimate("d", "a", 440, 100), estimate("t", "a", 200, 400),
    estimate("r", "a", 200, 400)];
  const preferences = defaultMeetupPreferences();
  assert.equal(ranker.rankRouted(places, rows, ["a"], { ...preferences, optimization: "SHORTEST_DISTANCE" })[0]?.candidate.placeId, "d");
  assert.deepEqual(ranker.rankRouted(places, rows, ["a"], {
    ...preferences, optimization: "SHORTEST_TOTAL_TIME", additionalPriorities: ["TOP_RATED"],
  }).map(row => row.candidate.placeId), ["r", "t", "d"]);
});
