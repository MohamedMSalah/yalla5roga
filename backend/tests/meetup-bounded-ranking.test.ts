import { test } from "node:test";
import assert from "node:assert/strict";
import { expansionSteps, meetupRecommendationLimit, meetupSearchPolicy } from "../src/config/meetup-discovery.js";
import { MeetupGeographicSearchService } from "../src/services/meetups/meetup-geographic-search.service.js";
import type { TravelMatrixService } from "../src/services/routing/travel-matrix.service.js";
import { defaultMeetupPreferences } from "../src/types/meetups/meetup-preferences.js";

test("sparse expansion accepts bounded increasing padding only", () => {
  assert.deepEqual(expansionSteps("1500, 8000, 90000"), [1500, 8000, 90000]);
  for (const invalid of ["0", "40,40", "10,1", "1.5", "x", "128001", "1,2,3,4,5,6,7,8,9"]) {
    assert.deepEqual(expansionSteps(invalid), expansionSteps());
  }
});

test("pre-rank before a single bounded mixed-mode matrix, fail closed for missing consent and incomplete cells", async () => {
  const participants = ["a", "b"].map((id, i) =>
    ({ id, locationAuthorized: true, origin: { latitude: 30, longitude: 31 + i * 0.01 } }));
  const candidates = Array.from({length: 150}, (_, i) => ({
    candidate: { placeId: String(i), categoryId: null, point: { latitude: 30 + i * 0.001, longitude: 31 },
      budgetLevel: "UNKNOWN" as const, comparablePrice: null, averageRating: null, bayesianRating: null },
    distancesMeters: [1000 + i, 1000 + i],
  }));
  let calls = 0;
  let incomplete = false;
  const matrix: Pick<TravelMatrixService, "canEstimate" | "estimate"> = {
    canEstimate: person => person.routingAuthorized,
    estimate: async (people, places) => {
      calls++;
      assert.deepEqual(people.map(person => person.profile?.mode), ["CAR", "WALKING"]);
      assert.equal(places.length, meetupSearchPolicy.matrixCandidates);
      assert.ok(people.length * places.length <= meetupSearchPolicy.matrixPairs);
      return people.flatMap(person => places.map(place => ({
        status: "REACHABLE" as const, participant_id: person.id, place_id: place.id,
        duration_seconds: incomplete ? null : place.id === "5" ? 600 : person.id === "a" ? 120 : 3600,
        distance_meters: 4000, transportation_mode: person.profile!.mode, calculated_at: new Date().toISOString(),
        routing_graph_version: "fixture", estimate_quality: "ESTIMATED" as const, reason_code: null,
      })));
    },
  };
  const search = new MeetupGeographicSearchService(undefined, () => matrix, true);
  const run = (allowed = true) => search.search({
    preferences: defaultMeetupPreferences(), participants, limit: meetupRecommendationLimit, signal: new AbortController().signal,
    io: {
      coveringRadius: async () => 500,
      candidates: async () => ({ candidates, limited: false, geometry: null }),
      routingParticipants: async () => participants.map(({id,origin}, i) => ({ id, origin, scope: id,
        profile: { mode: i ? "WALKING" as const : "CAR" as const }, routingAuthorized: allowed || i === 0 })),
    },
  });
  assert.equal((await run(false)).ranked[0].candidate.placeId, "0");
  assert.equal(calls, 0);
  const result = await run();
  assert.equal(calls, 1);
  assert.equal(result.ranked.length, 10);
  assert.equal(result.ranked[0].candidate.placeId, "5");
  assert.ok(!JSON.stringify(result).includes("duration_seconds"));
  incomplete = true;
  assert.equal((await run()).ranked[0].candidate.placeId, "0");
});
