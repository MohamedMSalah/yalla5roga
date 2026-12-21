import type { Prisma } from "@prisma/client";
import { randomUUID } from "node:crypto";
import { RoutingCacheService } from "../../services/routing/routing-cache.service.js";
import { currentRankingGraph, sharedSearchKey } from "../../services/meetups/meetup-discovery-fingerprint.js";
import type { MeetupSearchOutcome } from "../../services/meetups/meetup-geographic-search.service.js";
import { MeetupCalculationRepository } from "../../repositories/meetups/meetup-calculation.repository.js";
import { MeetupRecommendationRepository } from "../../repositories/meetups/meetup-recommendation.repository.js";
import { MeetupCandidateFilterService } from "../../services/meetups/meetup-candidate-filter.service.js";
import { MeetupInvalidationService } from "../../services/meetups/meetup-invalidation.service.js";
import { MeetupResultPrivacySerializer } from "../../services/meetups/meetup-result-privacy.serializer.js";
import { meetupSearchPolicy } from "../../config/meetup-discovery.js";
import { discoveryConfiguration, discoverySearchPreferences } from "../../repositories/meetups/meetup-discovery.repository.js";
import { MeetupSpatialRepository } from "../../repositories/meetups/meetup-spatial.repository.js";
import { canViewSharedArea, eligibleLocationParticipants, MeetupGeographicSearchService, geographicCalculationStatus }
  from "../../services/meetups/meetup-geographic-search.service.js";
import { catalogCalculationStatus, meetupCatalogExplanations, meetupDiscoveryLimit, meetupOptimizationPolicyVersion, meetupRecommendationLimit,
  type MeetupCalculation, type MeetupResult } from "../../types/meetups/meetup-result.js";
import type { CalculationStatus, MeetupLocationParticipant, MeetupReadinessSummary, MeetupSession } from "../../types/meetups/meetup-session.js";
import { AppError, ConflictError, NotFoundError } from "../../utils/errors.js";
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
    options: { calculationId?: string; lockCatalog?: boolean; allowExpiredDiscovery?: boolean;
      captureLocationParticipants?: (participants: MeetupLocationParticipant[]) => void }): Promise<MeetupResult> {
    let participants: MeetupLocationParticipant[] = [];
    const resolved = await this.flow.resolve(tx, session, uid, undefined, rows => { participants = rows; });
    options.captureLocationParticipants?.(participants);
    const { input_fingerprint: fingerprint } = await tx.meetup_sessions.findUniqueOrThrow({
      where: { id: session.id }, select: { input_fingerprint: true },
    });
    const { readiness } = resolved;
    const requested = options.calculationId
      ? await this.calculations.get(tx, session.id, options.calculationId)
      : null;
    const batch = requested?.meetup_discovery_batches_via_calculation_id[0];
    const search = batch?.meetup_discovery_searches_ref;
    const preferences = search ? discoverySearchPreferences(search, resolved.preferences) : resolved.preferences;
    const configuration = search && discoveryConfiguration(search);
    const privatePreferences = search && configuration && search.requester_id !== uid &&
      (configuration.requesterPreferences || configuration.areaIds.length > 0);
    const record = options.calculationId ? requested : await this.calculations.latest(tx, session.id);
    const intended = readiness?.intended ?? 0;
    const included = eligibleLocationParticipants(participants).length;
    const now = new Date();
    const currentSearch = search && resolved.status === "ACTIVE" && search.expires_at > now &&
      !["superseded", "expired"].includes(search.status) && search.input_version === resolved.input_version &&
      search.configuration_fingerprint === discoveryFingerprint(preferences);
    // An incremental search can still display committed pins after the short
    // calculation lifetime. Location and catalog checks still apply to them.
    const retained = Boolean(options.allowExpiredDiscovery && currentSearch && batch &&
      ["completed", "partial"].includes(batch.status) && record && record.completed_at && record.expires_at <= now &&
      ["ready", "partial", "stale"].includes(record.status) && record.input_version === resolved.input_version &&
      record.input_fingerprint === fingerprint && record.optimization_policy_version === meetupOptimizationPolicyVersion);
    const state = retained ? (included === intended ? "READY" : "PARTIAL") : record ? catalogCalculationStatus(record) : null;
    let current = record !== null && (!search || Boolean(currentSearch)) &&
      (retained || await this.versions.execute(tx, record, resolved, fingerprint));
    if (current && !retained && record && state && published(state)) current = await this.calculations.isAvailable(tx, record.id);
    const geometry = current && record && canViewSharedArea(uid, participants)
      ? await this.calculations.sharedGeometry(tx, record.id) : null;
    const shareGeometry = geometry !== null;
    let recommendations: Awaited<ReturnType<MeetupRecommendationRepository["list"]>> = [];
    let eligible: Awaited<ReturnType<MeetupCandidateFilterService["findCatalogCandidates"]>> = [];
    if (record && current && state && published(state)) {
      recommendations = await this.recommendations.list(tx, record.id);
      const placeIds = recommendations.map(row => row.recommendation.place_id);
      if (options.lockCatalog) await this.recommendations.lockCatalogPlaces(tx, placeIds);
      const persisted = await this.filters.findPersistedCandidates(tx, placeIds, [record.id], preferences,
        search?.created_at ?? record.created_at, retained);
      eligible = persisted.map(row => row.candidate);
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

    const deferred = included ? "QUEUED" : "INSUFFICIENT_DATA";
    const discoveredCount = search ? await tx.meetup_discovery_results.count({ where: { search_id: search.id } }) :
      (await this.recommendations.discovered(tx, session.id, resolved.input_version)).length;
    const status = !readiness || (record && !current) ? "STALE" : state ?? deferred;
    const catalogExhausted = recommendations.some(({ recommendation }) => {
      const details = recommendation.ranking_details;
      return details !== null && typeof details === "object" && !Array.isArray(details) && details.catalogExhausted === true;
    });
    return {
      status, sessionStatus: resolved.status, inputVersion: resolved.input_version,
      preferences: privatePreferences ? resolved.preferences : preferences,
      intendedParticipantCount: intended, includedParticipantCount: included,
      unavailableParticipantCount: intended - included, isPartial: included > 0 && included < intended,
      sharedGeometry: current && shareGeometry ? geometry : null,
      discovery: {
        discoveredPlaceCount: discoveredCount,
        status: discoveredCount >= meetupDiscoveryLimit ? "LIMIT_REACHED" :
          current && (search?.status === "exhausted" ||
            state === "NO_MATCHING_VENUES" && record?.failure_code !== "CATALOG_SCAN_BOUNDED" ||
            catalogExhausted) ? "EXHAUSTED" : "MORE_POSSIBLE",
      },
      calculation: record ? this.serializer.calculation(record, status, retained ? search?.expires_at : record.expires_at) : null,
      recommendations: published(status) ? recommendations.map(row =>
        this.serializer.recommendation(row, eligible.find(place => place.placeId === row.recommendation.place_id)!, shareGeometry)) : [],
    };
  }
}

type DiscoveryRequest = { response: MeetupResult } | {
  base: MeetupResult;
  participants: MeetupLocationParticipant[];
  attempt: number;
  fingerprint: string;
  readiness: Omit<MeetupReadinessSummary, "participants">;
};

export class RefreshMeetupResultsUseCase {
  private readonly selections = new RoutingCacheService<MeetupSearchOutcome>(0, 1, () => false, "selection");
  constructor(private readonly results: GetMeetupResultsUseCase,
    private readonly geographic = new MeetupGeographicSearchService(),
    private readonly spatial = new MeetupSpatialRepository(),
    private readonly events = new MeetupEventPublisher()) {}

  // Keep the bounded spatial search outside retried session transactions.
  async execute(uid: string, sessionId: string, afterBatchId?: string, disconnect?: AbortSignal): Promise<MeetupResult> {
    const deadline = AbortSignal.timeout(meetupSearchPolicy.deadlineMs);
    const signal = disconnect ? AbortSignal.any([disconnect, deadline]) : deadline;
    const graph = await currentRankingGraph();
    const prepared = await this.results.flow.withSession(uid, sessionId, async (tx, session) => {
      const request = await this.request(tx, session, uid, afterBatchId);
      if ("response" in request) return request;
      const discovered = await this.results.recommendations.discovered(tx, session.id, request.base.inputVersion);
      const current = await this.results.flow.repository.get(tx, sessionId);
      const identity = await sharedSearchKey(tx, current, request.base.preferences, graph);
      const key = JSON.stringify([identity ?? randomUUID(), request.attempt, [...discovered].sort()]);
      return { ...request, key, discovered, evaluatedAt: new Date() };
    }, { activeOnly: true });
    if ("response" in prepared) return prepared.response;

    const limit = Math.min(meetupRecommendationLimit, meetupDiscoveryLimit - prepared.discovered.length);
    const compute = (signal: AbortSignal) => this.geographic.search({
      participants: prepared.participants, preferences: prepared.base.preferences, limit, signal,
      io: {
        routingParticipants: () => this.results.flow.routingParticipants(uid, sessionId, prepared.base.inputVersion, prepared.fingerprint),
        coveringRadius: (origins, shared) => this.results.flow.repository.spatialSearch(shared, tx => this.spatial.coveringRadius(tx, origins)),
        candidates: (geometry, count) => this.results.flow.repository.spatialSearch(signal, tx =>
          this.results.filters.withinSharedArea(tx, prepared.base.preferences, geometry, prepared.discovered, count, prepared.evaluatedAt)),
      },
    });
    const selection = await this.selections.resolve([prepared.key], async (_, shared) =>
      new Map([[prepared.key, await compute(shared)]]), signal)
      .then(values => values.get(prepared.key)!).catch((error: unknown) => {
      if (deadline.aborted) throw new AppError(504, "Smart Meetup calculation exceeded its deadline", "DEADLINE_EXCEEDED");
      throw error;
    });

    return this.results.flow.withSession(uid, sessionId, async (tx, session) => {
      signal.throwIfAborted();
      await tx.$queryRaw`SELECT id FROM meetup_sessions WHERE id = ${session.id}::uuid FOR UPDATE`;
      const request = await this.request(tx, session, uid, afterBatchId);
      if ("response" in request) return request.response;
      if (request.base.inputVersion !== prepared.base.inputVersion || request.attempt !== prepared.attempt ||
          request.fingerprint !== prepared.fingerprint) throw this.stale();

      const placeIds = selection.ranked.map(row => row.candidate.placeId);
      await this.results.recommendations.lockCatalogPlaces(tx, placeIds);
      const { preferences, inputVersion } = request.base;
      const current = await this.results.filters.findCatalogCandidates(tx, placeIds, preferences,
        prepared.evaluatedAt);
      const points = new Map(current.map(place => [place.placeId, place.point]));
      if (selection.ranked.some(({ candidate }) => points.get(candidate.placeId)?.latitude !== candidate.point.latitude ||
          points.get(candidate.placeId)?.longitude !== candidate.point.longitude)) throw this.stale();
      signal.throwIfAborted();
      const attempt = await this.results.calculations.nextAttempt(tx, session.id, inputVersion);
      const expires = new Date(Math.min(session.expires_at.getTime(), Date.now() + 30 * 60 * 1000));
      const usable = selection.participantCount;
      const record = await this.results.calculations.create(tx, session.id, inputVersion, request.fingerprint, attempt,
        { ...request.readiness, usable, requiring_setup: request.readiness.intended - usable }, expires);
      const explanationCodes = meetupCatalogExplanations(preferences);
      await this.results.recommendations.create(tx, record,
        selection.ranked.map(({ candidate, metrics }) => ({
          placeId: candidate.placeId, publishedPoint: candidate.point, explanationCodes, metrics, catalogExhausted: selection.exhausted,
        })));
      if (selection.geometry) await this.results.calculations.saveSharedGeometry(tx, record.id, selection.geometry);
      const status = geographicCalculationStatus(selection, request.readiness.intended);
      await tx.meetup_calculations.update({ where: { id: record.id }, data: {
        status, candidate_count: selection.candidateCount,
        expansion_iterations: selection.iterations, completed_at: new Date(),
        failure_code: selection.failureCode,
      } });
      signal.throwIfAborted();
      await this.events.enqueue(
        tx,
        { sessionId, inputVersion, changeType: "CALCULATION_COMPLETED", calculationAttempt: attempt },
        status === "ready" || status === "partial" ? { requester: uid, expiresAt: expires } : undefined,
      );
      const currentSession = await this.results.flow.repository.get(tx, sessionId);
      return this.results.read(tx, currentSession, uid, { calculationId: record.id });
    }, { activeOnly: true });
  }

  private async request(tx: Prisma.TransactionClient, session: MeetupSession, uid: string,
    afterBatchId?: string): Promise<DiscoveryRequest> {
    let participants: MeetupLocationParticipant[] = [];
    const base = await this.results.read(tx, session, uid, {
      captureLocationParticipants: rows => { participants = rows; },
    });
    await this.results.flow.preferences.validateGeography(tx, base.preferences);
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
