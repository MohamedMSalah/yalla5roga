import assert from "node:assert/strict";
import test from "node:test";
import { canViewSharedReachability, MeetupNetworkSearchService } from "../src/services/meetups/meetup-network-search.service.js";
import type { MeetupCandidate } from "../src/services/meetups/meetup-candidate-filter.service.js";
import type { MeetupPreferences } from "../src/types/meetups/meetup-preferences.js";
import { defaultMeetupPreferences } from "../src/types/meetups/meetup-preferences.js";
import type { ReachableRegion, RoutingOutcome, RoutingParticipant, RoutingDestination, TravelEstimate } from "../src/types/routing/routing-provider.js";

const geometry = { type: "Polygon", coordinates: [[[31, 30], [31.3, 30], [31.3, 30.3], [31, 30.3], [31, 30]]] } satisfies ReachableRegion["geometries"][number];
const mode = ["CAR", "MOTORCYCLE", "WALKING", "BICYCLE"] as const;
const participants: RoutingParticipant[] = Array.from({ length: 6 }, (_, index) => ({
  id: String(index), scope: "fixture", origin: { latitude: 30.01 + index / 100, longitude: 31.02 + index / 100 },
  profile: { mode: mode[index % mode.length]! }, routingAuthorized: true,
}));
const place = (id: string): MeetupCandidate => ({
  placeId: id, categoryId: "cafes", budgetLevel: "AFFORDABLE", comparablePrice: null, averageRating: 4.5,
  bayesianRating: 4, point: { latitude: 30.05, longitude: 31.05 },
});

function fixture(settings: {
  region?: (minutes: number) => RoutingOutcome<ReachableRegion>;
  matrix?: (row: TravelEstimate) => TravelEstimate | null;
} = {}) {
  const contours: number[] = [];
  const requests: [string[], string[]][] = [];
  const service = new MeetupNetworkSearchService(() => ({
    async calculate(inputs, minutes) {
      contours.push(minutes);
      return inputs.map(() => settings.region?.(minutes) ?? { status: "REACHABLE", value: { geometries: [geometry], graphVersion: "g" } });
    },
  }), () => ({
    async estimate(inputs: readonly RoutingParticipant[], places: readonly RoutingDestination[]) {
      requests.push([inputs.map(person => person.profile!.mode), places.map(place => place.id)]);
      return inputs.flatMap(person => places.flatMap(place => {
        const row: TravelEstimate = {
          participant_id: person.id, place_id: place.id, transportation_mode: person.profile!.mode,
          duration_seconds: 300, distance_meters: 1000, status: "REACHABLE", reason_code: null,
          estimate_quality: "ESTIMATED", calculated_at: new Date(0).toISOString(), routing_graph_version: "g",
        };
        return (settings.matrix ? settings.matrix(row) : row) ?? [];
      }));
    },
  }), undefined, { contours: [10, 20, 40], candidateBatch: 2, candidateLimit: 15, maxParticipants: 8 });
  return { service, contours, requests };
}

const preferences: MeetupPreferences = {
  ...defaultMeetupPreferences(), countryId: "egypt", governorateIds: ["cairo", "giza"],
  minimumRating: 4.5, categoryIds: ["cafes"], budgetLevels: ["AFFORDABLE"],
};
const signal = () => new AbortController().signal;

test("empty intersection and too few eligible venues drive expansion, requiring each authorized profile", async () => {
  const { service, contours, requests } = fixture();
  const tested = [place("cairo"), place("giza-branch-a"), place("giza-branch-b")];
  const controller = new AbortController();
  const result = await service.search({ participants, preferences, limit: 3, signal: controller.signal, io: {
    async intersect(regions) {
      assert.equal(regions.length, 6);
      return { shared: contours.at(-1) === 10 ? null : geometry, regions: [] };
    },
    async candidates(region) {
      assert.equal(region, geometry);
      return { candidates: contours.at(-1) === 20 ? tested.slice(0, 1) : tested, limited: false };
    },
  } });
  assert.deepEqual(contours, [10, 20, 40]);
  assert.deepEqual(requests.map(([, places]) => places), [["cairo"], ["giza-branch-a", "giza-branch-b"]]);
  assert.ok(requests.every(([profiles]) => new Set(profiles).size === 4));
  assert.deepEqual(result.ranked.map(row => row.candidate.placeId), ["cairo", "giza-branch-a", "giza-branch-b"]);
  assert.equal(result.ranked[0]?.metrics.participantCount, 6);
  assert.equal(result.failureCode, null);
});

test("an incomplete matrix and an unreachable destination never become fully reachable results", async () => {
  const { service } = fixture({ matrix: row => row.place_id === "unreachable"
    ? { ...row, status: "UNREACHABLE", duration_seconds: null, distance_meters: null }
    : row.place_id === "partial" && row.participant_id === "5" ? null : row });
  const result = await service.search({ participants, preferences, limit: 3, signal: signal(), io: {
    async intersect() { return { shared: geometry, regions: [] }; },
    async candidates() { return { candidates: [place("all"), place("partial"), place("unreachable")], limited: false }; },
  } });
  assert.deepEqual(result.ranked.map(row => row.candidate.placeId), ["all"]);
  assert.equal(result.failureCode, "MATRIX_PARTIAL");
  assert.equal(result.exhausted, false);
});

test("routing outage and unsupported transit never query the spatial catalogue", async () => {
  for (const status of ["TEMPORARILY_UNAVAILABLE", "UNSUPPORTED_TRANSPORTATION", "UNREACHABLE"] as const) {
    const { service, requests } = fixture({ region: () => ({ status }) });
    const result = await service.search({ participants, preferences, limit: 3, signal: signal(), io: {
      async intersect() { assert.fail("no geometry to intersect"); },
      async candidates() { assert.fail("no shared region to search"); },
    } });
    assert.deepEqual(requests, []);
    assert.deepEqual(result.ranked, []);
    assert.equal(result.failureCode, ({
      TEMPORARILY_UNAVAILABLE: "ROUTING_UNAVAILABLE", UNSUPPORTED_TRANSPORTATION: "UNSUPPORTED_TRANSPORTATION",
      UNREACHABLE: "COVERAGE_UNAVAILABLE",
    })[status]);
  }
});

test("a search can cancel while another search continues and group geometry remains restricted", async () => {
  const { service } = fixture();
  const controller = new AbortController();
  const io = {
    async intersect() { return { shared: geometry, regions: [] }; },
    async candidates() { return { candidates: [place("winner")], limited: false }; },
  };
  const [cancelled, kept] = await Promise.allSettled([
    service.search({ participants, preferences, limit: 1, signal: controller.signal, io: {
      ...io, async stage(stage) { if (stage === "routing_started") controller.abort(); },
    } }),
    service.search({ participants, preferences, limit: 1, signal: signal(), io }),
  ]);
  assert.equal(cancelled.status, "rejected");
  assert.equal(kept.status, "fulfilled");
  assert.equal(canViewSharedReachability("0", false, participants), false);
  assert.equal(canViewSharedReachability("0", false, [participants[0]!]), true);
  assert.equal(canViewSharedReachability("0", true, participants), true);
});
