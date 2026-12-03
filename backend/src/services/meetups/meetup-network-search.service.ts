import { meetupSearchPolicy } from "../../config/meetup-discovery.js";
import type { ReachableGeometry } from "../../repositories/meetups/meetup-spatial.repository.js";
import type { DiscoveryStage } from "../../types/meetups/meetup-discovery.js";
import type { MeetupPreferences } from "../../types/meetups/meetup-preferences.js";
import type { RoutingParticipant, TravelEstimate } from "../../types/routing/routing-provider.js";
import { AppError } from "../../utils/errors.js";
import type { MeetupCandidate } from "./meetup-candidate-filter.service.js";
import { MeetupCandidateRankingService, usableMatrixCell, type RoutedMeetupCandidate } from "./meetup-candidate-ranking.service.js";
import { getReachableRegionService, getTravelMatrixService } from "../routing/valhalla-route-preview.service.js";

export type MeetupContour = {
  step: number;
  contourMinutes: number;
  sharedGeometry: ReachableGeometry | null;
  participantRegions: { participantId: string; geometry: ReachableGeometry }[];
};

type ProgressCounts = { candidate_count?: number; routed_count?: number };
type SearchIO = {
  intersect(groups: readonly (readonly unknown[])[]): Promise<{ shared: ReachableGeometry | null; regions: ReachableGeometry[] }>;
  candidates(geometry: ReachableGeometry, limit: number): Promise<{ candidates: MeetupCandidate[]; limited: boolean }>;
  stage?(stage: DiscoveryStage, counts?: ProgressCounts): Promise<void>;
  contour?(contour: MeetupContour): void;
};
type SearchOptions = {
  participants: readonly RoutingParticipant[];
  preferences: MeetupPreferences;
  limit: number;
  signal: AbortSignal;
  io: SearchIO;
  captureContours?: boolean;
  cacheScope?: string;
};
type SearchPolicy = { contours: readonly number[]; candidateLimit: number; candidateBatch: number; maxParticipants: number };
let activeSearches = 0;
export type MeetupSearchOutcome = {
  ranked: RoutedMeetupCandidate[];
  participants: RoutingParticipant[];
  geometry: ReachableGeometry | null;
  candidateCount: number;
  iterations: number;
  exhausted: boolean;
  failureCode: "PARTICIPANT_LIMIT" | "ROUTING_INPUTS_REQUIRED" | "UNSUPPORTED_TRANSPORTATION" | "ROUTING_UNAVAILABLE" |
    "COVERAGE_UNAVAILABLE" | "SHARED_AREA_EMPTY" | "CATALOG_EMPTY" | "MATRIX_PARTIAL" | "CANDIDATE_LIMIT" |
    "DESTINATIONS_UNREACHABLE" | "INVALID_REACHABLE_GEOMETRY" | "REACHABLE_GEOMETRY_LIMIT" | null;
};

export function eligibleRoutingParticipants(participants: readonly RoutingParticipant[]) {
  return participants.filter(({ origin, profile, routingAuthorized }) => Boolean(
    routingAuthorized && profile && origin && Number.isFinite(origin.latitude) && Math.abs(origin.latitude) <= 90 &&
    Number.isFinite(origin.longitude) && Math.abs(origin.longitude) <= 180,
  ));
}

export function canViewSharedReachability(uid: string, standalone: boolean, participants: readonly RoutingParticipant[]) {
  const included = eligibleRoutingParticipants(participants);
  return included.length > 0 && (standalone || included.every(person => person.id === uid));
}

export class MeetupNetworkSearchService {
  constructor(private readonly regions: () => Pick<ReturnType<typeof getReachableRegionService>, "calculate"> = getReachableRegionService,
    private readonly matrix: () => Pick<ReturnType<typeof getTravelMatrixService>, "estimate"> = getTravelMatrixService,
    private readonly ranking = new MeetupCandidateRankingService(), private readonly policy: SearchPolicy = meetupSearchPolicy) {}

  async search(options: SearchOptions): Promise<MeetupSearchOutcome> {
    options.signal.throwIfAborted();
    if (activeSearches >= meetupSearchPolicy.maxConcurrentSearches) {
      throw new AppError(429, "Smart Meetup is busy. Retry shortly.", "meetup_search_busy");
    }
    activeSearches++;
    try {
      return await this.run(options);
    } finally {
      activeSearches--;
    }
  }

  private async run({ participants: inputs, preferences, limit, signal, io, captureContours, cacheScope }: SearchOptions): Promise<MeetupSearchOutcome> {
    const participants = eligibleRoutingParticipants(inputs).map(person => cacheScope ?
      { ...person, scope: JSON.stringify([cacheScope, person.scope]) } : person);
    const ids = participants.map(person => person.id);
    const outcome: MeetupSearchOutcome = {
      participants, ranked: [], geometry: null, candidateCount: 0, iterations: 0, exhausted: false, failureCode: null,
    };
    const stage = async (name: DiscoveryStage, counts?: ProgressCounts) => {
      signal.throwIfAborted();
      await io.stage?.(name, counts);
      signal.throwIfAborted();
    };
    await stage("participant_validation");
    if (!participants.length) return { ...outcome, failureCode: "ROUTING_INPUTS_REQUIRED" };
    if (participants.length > this.policy.maxParticipants) return { ...outcome, failureCode: "PARTICIPANT_LIMIT" };

    const estimatesByLocation = new Map<string, { key: string; estimates: TravelEstimate[] }>();
    let remaining = this.policy.candidateLimit;
    let incompleteMatrix = false;
    let moreCandidates = false;
    for (const [i, contourMinutes] of this.policy.contours.entries()) {
      outcome.iterations = i + 1;
      if (i) await stage("expansion_started");
      await stage("reachable_regions_calculating");
      const contours = await this.regions().calculate(participants, contourMinutes, signal);
      const failures = contours.filter(region => region.status !== "REACHABLE");
      if (contours.length !== participants.length || failures.length) {
        const code = failures.some(region => region.status === "UNSUPPORTED_TRANSPORTATION") ? "UNSUPPORTED_TRANSPORTATION" :
          failures.some(region => region.reason === "REACHABLE_GEOMETRY_LIMIT") ? "REACHABLE_GEOMETRY_LIMIT" :
          failures.length && failures.every(region => region.status === "UNREACHABLE") ? "COVERAGE_UNAVAILABLE" : "ROUTING_UNAVAILABLE";
        return { ...outcome, failureCode: code };
      }
      const reachable = contours.flatMap(region => region.status === "REACHABLE" ? [region.value] : []);
      const graphs = new Set(reachable.flatMap(region => region.graphVersion ?? []));
      if (graphs.size > 1) return { ...outcome, failureCode: "ROUTING_UNAVAILABLE" };
      const [graphVersion] = graphs;
      await stage("shared_region_calculating");
      const inputs = reachable.map(region => region.geometries);
      let overlap: Awaited<ReturnType<SearchIO["intersect"]>> = { shared: null, regions: [] };
      if (inputs.every(group => group.length)) {
        try {
          overlap = await io.intersect(inputs);
        } catch (error) {
          if (error && typeof error === "object" && "code" in error) {
            if (error.code === "MEETUP_INVALID_REACHABLE_GEOMETRY") return { ...outcome, failureCode: "INVALID_REACHABLE_GEOMETRY" };
            if (error.code === "MEETUP_GEOMETRY_LIMIT") return { ...outcome, failureCode: "REACHABLE_GEOMETRY_LIMIT" };
          }
          throw error;
        }
      }
      const { shared, regions } = overlap;
      signal.throwIfAborted();
      if (captureContours) io.contour?.({
        step: i + 1, contourMinutes, sharedGeometry: shared, participantRegions: regions.flatMap((geometry, index) =>
          geometry && participants[index] ? [{ participantId: participants[index].id, geometry }] : []),
      });
      if (!shared) continue;
      if (!outcome.ranked.length) outcome.geometry = shared;
      await stage("expansion_geometry_ready");
      const { candidates, limited } = await io.candidates(shared, this.policy.candidateLimit);
      moreCandidates ||= limited;
      await stage("candidates_selected", { candidate_count: candidates.length });
      if (!candidates.length) continue;
      const key = (place: MeetupCandidate) => JSON.stringify([graphVersion, place.point.latitude, place.point.longitude]);
      const missing = candidates.filter(place => estimatesByLocation.get(place.placeId)?.key !== key(place));
      if (missing.length) await stage("routing_started");
      for (let offset = 0; offset < missing.length && remaining > 0;) {
        const requested = missing.slice(offset, offset + Math.min(this.policy.candidateBatch, remaining));
        if (!requested.length) break;
        signal.throwIfAborted();
        const cells = await this.matrix().estimate(participants, requested.map(place => ({ id: place.placeId, point: place.point })), signal);
        signal.throwIfAborted();
        const placeCells = new Map<string, TravelEstimate[]>();
        for (const row of cells) {
          if (graphVersion && row.routing_graph_version !== graphVersion) continue;
          const previous = placeCells.get(row.place_id) ?? [];
          previous.push(row);
          placeCells.set(row.place_id, previous);
        }
        for (const place of requested) {
          const rows = placeCells.get(place.placeId) ?? [];
          const returned = new Set(rows.filter(row => usableMatrixCell(row) || row.status === "UNREACHABLE")
            .map(row => row.participant_id));
          incompleteMatrix ||= ids.some(id => !returned.has(id));
          estimatesByLocation.set(place.placeId, { key: key(place), estimates: rows });
        }
        remaining -= requested.length;
        offset += requested.length;
        await stage("routing_progress", { routed_count: Math.min(candidates.length, candidates.length - missing.length + offset) });
      }
      outcome.candidateCount = this.policy.candidateLimit - remaining;
      await stage("recommendations_ranking");
      const estimates = candidates.flatMap(place => {
        const current = estimatesByLocation.get(place.placeId);
        return current?.key === key(place) ? current.estimates : [];
      });
      const ranked = this.ranking.rankRouted(candidates, estimates, ids, preferences);
      if (ranked.length > outcome.ranked.length) {
        outcome.ranked = ranked;
        outcome.geometry = shared;
      }
      if (ranked.length >= limit) {
        return { ...outcome, ranked: ranked.slice(0, limit), geometry: shared,
          exhausted: i + 1 === this.policy.contours.length && ranked.length === limit && !moreCandidates && !incompleteMatrix,
          failureCode: incompleteMatrix ? "MATRIX_PARTIAL" : null };
      }
      if (!remaining) break;
    }
    return { ...outcome, ranked: outcome.ranked.slice(0, limit),
      exhausted: !incompleteMatrix && (!outcome.ranked.length || (!moreCandidates && remaining > 0)),
      failureCode: incompleteMatrix ? "MATRIX_PARTIAL" : outcome.ranked.length ? null : !outcome.geometry ? "SHARED_AREA_EMPTY" :
        !outcome.candidateCount ? "CATALOG_EMPTY" : !remaining || moreCandidates ? "CANDIDATE_LIMIT" : "DESTINATIONS_UNREACHABLE" };
  }
}

export function networkCalculationStatus(result: MeetupSearchOutcome, intended: number) {
  if (result.ranked.length) return result.participants.length === intended ? "ready" : "partial";
  if (result.failureCode === "ROUTING_INPUTS_REQUIRED" || result.failureCode === "PARTICIPANT_LIMIT") return "insufficient_data";
  return result.exhausted ? "no_matching_venues" : "routing_unavailable";
}
