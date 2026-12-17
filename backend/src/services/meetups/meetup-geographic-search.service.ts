import { stage as monitor } from "../../monitoring/issues.js";
import { meetupSearchPolicy } from "../../config/meetup-discovery.js";
import type { GeographicArea, SharedAreaGeometry } from "../../repositories/meetups/meetup-spatial.repository.js";
import type { DiscoveryStage } from "../../types/meetups/meetup-discovery.js";
import type { MeetupPreferences } from "../../types/meetups/meetup-preferences.js";
import type { MeetupLocationParticipant } from "../../types/meetups/meetup-session.js";
import { AppError } from "../../utils/errors.js";
import type { RoutingParticipant } from "../../types/routing/routing-provider.js";
import type { TravelMatrixService } from "../routing/travel-matrix.service.js";
import { getTravelMatrixService } from "../routing/valhalla-route-preview.service.js";
import type { GeographicCandidate } from "./meetup-candidate-filter.service.js";
import { MeetupCandidateRankingService, type RankedMeetupCandidate } from "./meetup-candidate-ranking.service.js";

export function eligibleLocationParticipants(participants: readonly MeetupLocationParticipant[]) {
  return participants.flatMap(person => {
    const point = person.origin;
    return person.locationAuthorized && point && Number.isFinite(point.latitude) && Math.abs(point.latitude) <= 90 &&
      Number.isFinite(point.longitude) && Math.abs(point.longitude) <= 180 ? [{ id: person.id, point }] : [];
  });
}

export function canViewSharedArea(uid: string, participants: readonly MeetupLocationParticipant[]) {
  const included = eligibleLocationParticipants(participants);
  return included.length === 1 && included[0].id === uid;
}

type Points = GeographicArea["origins"];
type SearchOptions = {
  participants: readonly MeetupLocationParticipant[];
  preferences: MeetupPreferences;
  limit: number;
  signal: AbortSignal;
  io: {
    routingParticipants?(): Promise<RoutingParticipant[]>;
    coveringRadius(origins: Points): Promise<number>;
    candidates(area: GeographicArea, limit: number): Promise<{
      candidates: GeographicCandidate[];
      limited: boolean;
      geometry: SharedAreaGeometry | null;
    }>;
    stage?(stage: DiscoveryStage, counts?: { candidate_count: number }): Promise<void>;
  };
};

export type MeetupSearchOutcome = {
  ranked: RankedMeetupCandidate[];
  participantCount: number;
  geometry: SharedAreaGeometry | null;
  candidateCount: number;
  iterations: number;
  exhausted: boolean;
  failureCode: "PARTICIPANT_LIMIT" | "LOCATION_INPUTS_REQUIRED" | "CATALOG_EMPTY" | null;
};

let activeSearches = 0;

export class MeetupGeographicSearchService {
  constructor(private readonly ranking = new MeetupCandidateRankingService(),
    private readonly matrix: () => Pick<TravelMatrixService, "canEstimate" | "estimate"> = getTravelMatrixService,
    private readonly routeRanking = meetupSearchPolicy.routeRanking) {}

  private async rank(candidates: GeographicCandidate[], { preferences, participants, limit, signal, io }: SearchOptions) {
    const included = eligibleLocationParticipants(participants);
    const count = Math.min(meetupSearchPolicy.matrixCandidates, Math.floor(meetupSearchPolicy.matrixPairs / included.length));
    const route = this.routeRanking && io.routingParticipants && count >= limit && candidates.length > 1;
    const ranked = this.ranking.rank(candidates, preferences, route ? count : limit);
    const fallback = ranked.slice(0, limit);
    if (!route) return fallback;
    const authorized = await io.routingParticipants!();
    signal.throwIfAborted();
    const matrix = this.matrix();
    if (authorized.length !== included.length || authorized.some((person, i) => !matrix.canEstimate(person) ||
      person.id !== included[i].id || person.origin?.latitude !== included[i].point.latitude ||
      person.origin?.longitude !== included[i].point.longitude)) return fallback;

    const destinations = ranked.map(({ candidate }) => ({ id: candidate.placeId, point: candidate.point }));
    const estimates = await monitor("valhalla.meetup_matrix", () =>
      matrix.estimate(authorized, destinations, signal), 0, signal).catch(() => {
      signal.throwIfAborted();
      return [];
    });
    signal.throwIfAborted();
    // Do not score incomplete groups or mix partial provider data with geographic scores.
    const durations = new Map<string, number[]>();
    for (const destination of destinations) {
      const times = new Map(estimates.filter(cell => cell.place_id === destination.id)
        .map(cell => [cell.participant_id, cell]));
      const seconds: number[] = [];
      for (const person of authorized) {
        const cell = times.get(person.id);
        if (cell?.status !== "REACHABLE" || cell.duration_seconds === null ||
          !Number.isFinite(cell.duration_seconds) || cell.duration_seconds < 0) return fallback;
        seconds.push(cell.duration_seconds);
      }
      durations.set(destination.id, seconds);
    }
    return this.ranking.rank(candidates.filter(row => durations.has(row.candidate.placeId)), preferences, limit, durations);
  }

  async search(options: SearchOptions): Promise<MeetupSearchOutcome> {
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

  private async run({ participants, preferences, limit, signal, io }: SearchOptions): Promise<MeetupSearchOutcome> {
    const stage = async (name: DiscoveryStage, counts?: { candidate_count: number }) => {
      signal.throwIfAborted();
      await io.stage?.(name, counts);
    };
    await stage("participant_validation");
    const origins = await monitor("location_consent", () => eligibleLocationParticipants(participants).map(person => person.point));
    const result: MeetupSearchOutcome = { ranked: [], participantCount: origins.length, geometry: null,
      candidateCount: 0, iterations: 0, exhausted: false, failureCode: null };
    if (!origins.length) return { ...result, failureCode: "LOCATION_INPUTS_REQUIRED" };
    if (origins.length > meetupSearchPolicy.maxParticipants) return { ...result, failureCode: "PARTICIPANT_LIMIT" };
    if (limit <= 0) return { ...result, exhausted: true };

    await stage("shared_area_calculating");
    const base = await monitor("shared_area", () => io.coveringRadius(origins), 0, signal);
    for (const padding of meetupSearchPolicy.expansionMeters) {
      if (result.iterations++) await stage("expansion_started");
      const { candidates, limited, geometry } = await monitor("postgis_filter", () => io.candidates({ origins, radiusMeters: base + padding },
        Math.max(limit, meetupSearchPolicy.candidateLimit)), result.iterations - 1, signal);
      result.candidateCount = candidates.length;
      result.geometry = geometry;
      await stage("candidates_selected", { candidate_count: candidates.length });
      if (candidates.length >= limit || result.iterations === meetupSearchPolicy.expansionMeters.length) {
        await stage("recommendations_ranking");
        result.ranked = await monitor("candidate_ranking", () => this.rank(candidates, { participants, preferences, limit, signal, io }));
        result.exhausted = result.iterations === meetupSearchPolicy.expansionMeters.length &&
          candidates.length <= limit && !limited;
        result.failureCode = result.ranked.length ? null : "CATALOG_EMPTY";
        break;
      }
    }
    return result;
  }
}

export function geographicCalculationStatus(result: MeetupSearchOutcome, intended: number) {
  if (result.ranked.length) return result.participantCount === intended ? "ready" : "partial";
  return result.exhausted ? "no_matching_venues" : "insufficient_data";
}
