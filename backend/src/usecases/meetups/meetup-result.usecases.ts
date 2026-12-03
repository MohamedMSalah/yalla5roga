import type { Prisma } from "@prisma/client";
import { MeetupCalculationRepository } from "../../repositories/meetups/meetup-calculation.repository.js";
import { MeetupRecommendationRepository } from "../../repositories/meetups/meetup-recommendation.repository.js";
import { MeetupCandidateFilterService, type MeetupCandidate } from "../../services/meetups/meetup-candidate-filter.service.js";
import { MeetupCandidateRankingService } from "../../services/meetups/meetup-candidate-ranking.service.js";
import { MeetupInvalidationService } from "../../services/meetups/meetup-invalidation.service.js";
import { MeetupResultPrivacySerializer } from "../../services/meetups/meetup-result-privacy.serializer.js";
import { getTravelMatrixService } from "../../services/routing/valhalla-route-preview.service.js";
import { catalogCalculationStatus, meetupCatalogExplanations, meetupDiscoveryLimit, meetupOptimizationPolicyVersion, meetupRecommendationLimit,
  type MeetupCalculation, type MeetupResult } from "../../types/meetups/meetup-result.js";
import type { RoutingParticipant, TravelEstimate } from "../../types/routing/routing-provider.js";
import type { CalculationStatus, MeetupReadinessSummary, MeetupSession } from "../../types/meetups/meetup-session.js";
import { ConflictError, NotFoundError, ValidationError } from "../../utils/errors.js";
import type { MeetupSessionWorkflow } from "./meetup-session.usecases.js";
import { discoveryFingerprint } from "../../services/meetups/meetup-discovery-fingerprint.js";
import { MeetupEventPublisher } from "../../services/meetups/meetup-event-publisher.js";

export class ValidateMeetupResultVersionUseCase {
  constructor(private readonly invalidation = new MeetupInvalidationService()) {}

  async execute(tx: Prisma.TransactionClient, calculation: MeetupCalculation,
    session: { id: string; status: string; input_version: number; expires_at: Date }, fingerprint: string | null) {
    const current = this.invalidation.isCurrent(calculation, session, fingerprint);
    if (!current) await this.invalidation.invalidate(tx, calculation);
    return current;
  }
}

const published = (status: CalculationStatus) =>
  status === "READY" || status === "PARTIAL";
const completed = (status: CalculationStatus) =>
  published(status) || status === "NO_MATCHING_VENUES";

export class GetMeetupResultsUseCase {
  constructor(readonly flow: MeetupSessionWorkflow,
    readonly calculations = new MeetupCalculationRepository(),
    readonly recommendations = new MeetupRecommendationRepository(),
    readonly filters = new MeetupCandidateFilterService(),
    readonly versions = new ValidateMeetupResultVersionUseCase(),
    private readonly invalidation = new MeetupInvalidationService(),
    private readonly serializer = new MeetupResultPrivacySerializer()) {}

  execute(uid: string, sessionId: string, calculationId?: string) {
    return this.flow.withSession(uid, sessionId,
      async (tx, session) => {
        const result = await this.read(tx, session, uid, { calculationId });
        if (calculationId && !result.calculation) throw new NotFoundError("Meetup calculation");
        return result;
      });
  }

  async read(tx: Prisma.TransactionClient, session: MeetupSession, uid: string,
    options: { calculationId?: string; lockCatalog?: boolean;
      captureRoutingParticipants?: (participants: RoutingParticipant[]) => void }): Promise<MeetupResult> {
    let caller: RoutingParticipant | undefined;
    const resolved = await this.flow.resolve(tx, session, uid, undefined, participants => {
      options.captureRoutingParticipants?.(participants);
      caller = participants.find(participant => participant.id === uid);
    });
    const { input_fingerprint: fingerprint } = await tx.meetup_sessions.findUniqueOrThrow({
      where: { id: session.id }, select: { input_fingerprint: true },
    });
    const { readiness, preferences } = resolved;
    const intended = readiness?.intended ?? 0;
    const included = readiness?.usable ?? 0;
    const requested = options.calculationId
      ? await this.calculations.get(tx, session.id, options.calculationId)
      : null;
    const batch = requested?.meetup_discovery_batches_via_calculation_id[0];
    const search = batch?.meetup_discovery_searches_ref;
    if (search && search.requester_id !== uid) throw new NotFoundError("Meetup calculation");
    const record = options.calculationId ? requested : await this.calculations.latest(tx, session.id);
    const state = record ? catalogCalculationStatus(record) : null;
    let current = record !== null && await this.versions.execute(tx, record, resolved, fingerprint);
    if (current && search) {
      current = resolved.status === "ACTIVE" && search.expires_at > new Date() &&
        !["superseded", "expired"].includes(search.status) && search.input_version === resolved.input_version &&
        search.configuration_fingerprint === discoveryFingerprint(preferences);
    }
    if (current && record && state && published(state)) current = await this.calculations.isAvailable(tx, record.id);
    let recommendations: Awaited<ReturnType<MeetupRecommendationRepository["list"]>> = [];
    let eligible: Awaited<ReturnType<MeetupCandidateFilterService["findCatalogCandidates"]>> = [];
    if (record && current && state && published(state)) {
      recommendations = await this.recommendations.list(tx, record.id, uid);
      const placeIds = recommendations.map(row => row.recommendation.place_id);
      if (options.lockCatalog) await this.recommendations.lockCatalogPlaces(tx, placeIds);
      eligible = await this.filters.findCatalogCandidates(tx, placeIds, preferences, search?.created_at ?? new Date());
      if (search) {
        const eligibleIds = new Set(eligible.map(place => place.placeId));
        recommendations = recommendations.filter(row => row.city && eligibleIds.has(row.recommendation.place_id));
        current = recommendations.length > 0;
      } else if (!recommendations.length || eligible.length !== recommendations.length ||
          recommendations.some((row, index) => !row.city || row.recommendation.rank !== index + 1)) {
        await this.invalidation.invalidate(tx, record);
        current = false;
      }
    }

    const deferred = preferences.cityIds.length ? "ROUTING_UNAVAILABLE" : "INSUFFICIENT_DATA";
    const discoveredCount = search ? await tx.meetup_discovery_results.count({ where: { search_id: search.id } }) :
      (await this.recommendations.discovered(tx, session.id, resolved.input_version)).length;
    const status = !readiness || (record && !current) ? "STALE" : state ?? deferred;
    const catalogExhausted = recommendations.some(({ recommendation }) => {
      const details = recommendation.ranking_details;
      return details !== null && typeof details === "object" && !Array.isArray(details) && details.catalogExhausted === true;
    });
    return {
      status, sessionStatus: resolved.status, inputVersion: resolved.input_version, preferences,
      intendedParticipantCount: intended, includedParticipantCount: included,
      unavailableParticipantCount: intended - included, isPartial: included > 0 && included < intended,
      discovery: {
        discoveredPlaceCount: discoveredCount,
        status: discoveredCount >= meetupDiscoveryLimit ? "LIMIT_REACHED" :
          current && (search?.status === "exhausted" ||
            state === "NO_MATCHING_VENUES" && record?.failure_code !== "CATALOG_SCAN_BOUNDED" ||
            catalogExhausted) ? "EXHAUSTED" : "MORE_POSSIBLE",
      },
      calculation: record ? this.serializer.calculation(record, status, search?.expires_at) : null,
      recommendations: published(status) ? recommendations.map(row =>
        this.serializer.recommendation(row, eligible.find(place => place.placeId === row.recommendation.place_id)!, uid, caller)) : [],
    };
  }
}

type DiscoveryRequest = { response: MeetupResult } | {
  base: MeetupResult;
  participants: RoutingParticipant[];
  attempt: number;
  fingerprint: string;
  readiness: Omit<MeetupReadinessSummary, "participants">;
};

export class RefreshMeetupResultsUseCase {
  constructor(private readonly results: GetMeetupResultsUseCase,
    private readonly matrix = getTravelMatrixService,
    private readonly ranking = new MeetupCandidateRankingService(),
    private readonly events = new MeetupEventPublisher()) {}

  // Keep provider calls outside retried database transactions.
  async execute(uid: string, sessionId: string, afterBatchId?: string): Promise<MeetupResult> {
    const prepared = await this.results.flow.withSession(uid, sessionId, async (tx, session) => {
      const request = await this.request(tx, session, uid, afterBatchId);
      if ("response" in request) return request;
      const { base, attempt } = request;
      const discovered = await this.results.recommendations.discovered(tx, session.id, base.inputVersion);
      const limit = Math.min(meetupRecommendationLimit, meetupDiscoveryLimit - discovered.length);
      const { candidates, exhausted } = limit > 0
        ? await this.results.filters.sample(tx, base.preferences, discovered, session.id, attempt, limit, new Date())
        : { candidates: [], exhausted: true };
      return { ...request, exhausted, venues: this.ranking.sample(candidates, base.preferences, limit) };
    }, { activeOnly: true });
    if ("response" in prepared) return prepared.response;

    const destinations = prepared.venues.map(place => ({ id: place.placeId, point: place.point }));
    const estimates = destinations.length ? await this.matrix().estimate(prepared.participants, destinations) : [];
    const byPlace = new Map<string, TravelEstimate[]>();
    for (const estimate of estimates) {
      const rows = byPlace.get(estimate.place_id) ?? [];
      rows.push(estimate);
      byPlace.set(estimate.place_id, rows);
    }

    return this.results.flow.withSession(uid, sessionId, async (tx, session) => {
      await tx.$queryRaw`SELECT id FROM meetup_sessions WHERE id = ${session.id}::uuid FOR UPDATE`;
      const request = await this.request(tx, session, uid, afterBatchId);
      if ("response" in request) return request.response;
      if (request.base.inputVersion !== prepared.base.inputVersion || request.attempt !== prepared.attempt ||
          request.fingerprint !== prepared.fingerprint) throw this.stale();

      const placeIds = destinations.map(place => place.id);
      await this.results.recommendations.lockCatalogPlaces(tx, placeIds);
      const now = new Date();
      const { preferences, inputVersion } = request.base;
      const current = await this.results.filters.findCatalogCandidates(tx, placeIds, preferences, now);
      const points = new Map(current.map(place => [place.placeId, place.point]));
      if (destinations.some(({ id, point }) => {
        const expected = points.get(id);
        return !expected || expected.latitude !== point.latitude || expected.longitude !== point.longitude;
      })) throw this.stale();
      const attempt = await this.results.calculations.nextAttempt(tx, session.id, inputVersion);
      const record = await this.results.calculations.create(tx, session.id, inputVersion,
        request.fingerprint, attempt, request.readiness, session.expires_at);
      const explanationCodes = meetupCatalogExplanations(preferences);
      const { allVenuesRouted, routingGraphVersion } = await this.results.recommendations.create(tx, record, placeIds.map(placeId => ({
        placeId, explanationCodes, estimates: byPlace.get(placeId) ?? [], catalogExhausted: prepared.exhausted,
      })));
      // V2's ready states require at least one available estimate for every catalog recommendation.
      const status = !placeIds.length ? "no_matching_venues" : !allVenuesRouted ? "routing_unavailable"
        : request.readiness.status === "PARTIAL" ? "partial" : "ready";
      await tx.meetup_calculations.update({
        where: { id: record.id },
        data: {
          status, candidate_count: placeIds.length, completed_at: new Date(),
          routing_graph_version: routingGraphVersion,
          failure_code: !placeIds.length && !prepared.exhausted ? "CATALOG_SCAN_BOUNDED" : null,
          expires_at: new Date(Math.min(session.expires_at.getTime(), now.getTime() + 30 * 60 * 1000)),
        },
      });
      await this.events.enqueue(tx, { sessionId, inputVersion, changeType: "CALCULATION_COMPLETED", calculationAttempt: attempt });
      const currentSession = await this.results.flow.repository.get(tx, sessionId);
      return this.results.read(tx, currentSession, uid, { calculationId: record.id });
    }, { activeOnly: true });
  }

  private async request(tx: Prisma.TransactionClient, session: MeetupSession, uid: string,
    afterBatchId?: string): Promise<DiscoveryRequest> {
    let participants: RoutingParticipant[] = [];
    const base = await this.results.read(tx, session, uid, {
      captureRoutingParticipants: rows => { participants = rows; },
    });
    await this.results.flow.preferences.validateCities(tx, base.preferences.cityIds);
    await this.results.flow.preferences.validateCategories(tx, base.preferences.categoryIds);
    const finished = completed(base.status);
    if (afterBatchId) {
      if (!finished || !base.calculation) throw this.stale();
      if (base.calculation.id !== afterBatchId) {
        const previous = await this.results.calculations.get(tx, session.id, afterBatchId);
        if (!previous || previous.meetup_discovery_batches_via_calculation_id.length || previous.input_version !== base.inputVersion ||
            previous.optimization_policy_version !== meetupOptimizationPolicyVersion ||
            !completed(catalogCalculationStatus(previous)) || previous.expires_at <= new Date()) throw this.stale();
        const next = await this.results.calculations.getAttempt(tx, session.id, base.inputVersion, previous.attempt + 1);
        if (!next) throw this.stale();
        const response = next.id === base.calculation.id ? base :
          await this.results.read(tx, await this.results.flow.repository.get(tx, session.id), uid, { calculationId: next.id });
        if (!completed(response.status)) throw this.stale();
        return { response };
      }
      if (base.discovery.status !== "MORE_POSSIBLE") {
        throw new ConflictError("Discovery has reached its limit or has no more eligible venues", "meetup_discovery_complete");
      }
    } else if (finished) {
      return { response: base };
    }
    const current = await this.results.flow.repository.get(tx, session.id);
    const readiness = {
      intended: base.intendedParticipantCount, usable: base.includedParticipantCount,
      requiring_setup: base.unavailableParticipantCount,
      status: base.isPartial ? "PARTIAL" : base.includedParticipantCount ? "READY" : "INSUFFICIENT_DATA",
    } as const;
    if (!current.input_fingerprint) throw this.stale();
    const attempt = base.calculation?.inputVersion === base.inputVersion ? base.calculation.attempt + 1 : 1;
    return { base, participants, attempt, fingerprint: current.input_fingerprint, readiness };
  }

  private stale() {
    return new ConflictError("Refresh the Smart Meetup recommendations", "stale_meetup_result");
  }
}
