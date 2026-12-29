import { createHash, randomUUID } from "node:crypto";
import { currentRankingGraph, sharedSearchKey } from "../../services/meetups/meetup-discovery-fingerprint.js";
import { increment } from "../../monitoring/metrics.js";
import type { Prisma } from "@prisma/client";
import { meetupDiscoveryLimit, meetupRecommendationLimit, meetupSearchPolicy } from "../../config/meetup-discovery.js";
import { getChatIo } from "../../realtime/chat-emitter.js";
import { stage as monitor } from "../../monitoring/issues.js";
import { errorCode, logger } from "../../monitoring/logger.js";
import { discoveryConfiguration, discoverySearchPreferences, MeetupDiscoveryRepository, saveDiscoveryConfiguration,
  type DiscoveryBatch as Batch, type DiscoverySearch as Search } from "../../repositories/meetups/meetup-discovery.repository.js";
import { discoveryFingerprint, discoveryPreferenceKey } from "../../services/meetups/meetup-discovery-fingerprint.js";
import { MeetupSpatialRepository } from "../../repositories/meetups/meetup-spatial.repository.js";
import { canViewSharedArea, eligibleLocationParticipants, MeetupGeographicSearchService, geographicCalculationStatus,
  type MeetupSearchOutcome } from "../../services/meetups/meetup-geographic-search.service.js";
import { MeetupResultPrivacySerializer } from "../../services/meetups/meetup-result-privacy.serializer.js";
import { MeetupRoadNetworkService, selectVisibleRoadOrigins } from "../../services/meetups/meetup-road-network.service.js";
import { SmartMeetupRealtimeService } from "../../services/meetups/smart-meetup-realtime.service.js";
import { discoveryStages, type DiscoveryStage } from "../../types/meetups/meetup-discovery.js";
import { defaultMeetupPreferences, type MeetupPreferences } from "../../types/meetups/meetup-preferences.js";
import { meetupCatalogExplanations, meetupOptimizationPolicyVersion } from "../../types/meetups/meetup-result.js";
import type { MeetupLocationParticipant, MeetupSession } from "../../types/meetups/meetup-session.js";
import { AppError, ConflictError, ForbiddenError, NotFoundError } from "../../utils/errors.js";
import { UpdateMeetupPreferencesUseCase } from "./meetup-preferences.usecases.js";
import type { GetMeetupResultsUseCase } from "./meetup-result.usecases.js";

const leaseMs = 120_000;
type Scope = { uid: string; sessionId: string };
type Snapshot = Awaited<ReturnType<MeetupDiscoveryUseCases["resolve"]>>;
type DiscoverySnapshot = { search: Search; latest: Batch; inputVersion: number; resultCount: number };
const stale = () => new ConflictError("The Smart Meetup search changed. Recover current search status.", "stale_meetup_search");

function batchView(batch: Batch, inputVersion: number) {
  const status = batch.stage === "search_exhausted" ? "EXHAUSTED" : batch.stage === "search_limit_reached" ? "LIMIT_REACHED" :
    batch.status.toUpperCase();
  return {
    batchId: batch.id, sequence: batch.sequence, inputVersion, status,
    stage: batch.stage, candidateCount: batch.candidate_count, rankedCount: batch.routed_count,
    placeIds: batch.place_ids, createdAt: batch.created_at, finishedAt: batch.finished_at,
    failureCode: batch.failureCode ?? (batch.stage === "search_deadline_reached" ? "DEADLINE_EXCEEDED" :
      batch.status === "failed" ? "CALCULATION_FAILED" : null),
  };
}

function view(uid: string, { search, latest, inputVersion, resultCount }: DiscoverySnapshot, batch = latest) {
  const { preferences, areaIds, requesterPreferences } = discoveryConfiguration(search);
  const redacted = search.status === "superseded" || search.status === "expired";
  const canManage = search.requester_id === uid;
  return {
    searchId: search.id, sessionId: search.meetup_session_id, status: search.status.toUpperCase(), resultCount,
    inputVersion, canManage,
    preferences: canManage || !requesterPreferences ? preferences : null,
    areaIds: canManage ? areaIds : [],
    createdAt: search.created_at, expiresAt: search.expires_at,
    batchSize: meetupRecommendationLimit, maxResults: meetupDiscoveryLimit,
    batch: batchView(redacted ? { ...batch, place_ids: [] } : batch, search.input_version), latestBatchId: latest.id,
  };
}

export class MeetupDiscoveryUseCases {
  private readonly workers = new Map<string, AbortController>();
  private readonly preferenceUpdates: UpdateMeetupPreferencesUseCase;

  constructor(private readonly results: GetMeetupResultsUseCase,
    private readonly repo = new MeetupDiscoveryRepository(),
    private readonly geographic = new MeetupGeographicSearchService(),
    private readonly spatial = new MeetupSpatialRepository(),
    private readonly serializer = new MeetupResultPrivacySerializer(),
    private readonly realtime = new SmartMeetupRealtimeService(),
    private readonly roadNetworks = new MeetupRoadNetworkService()) {
    this.preferenceUpdates = new UpdateMeetupPreferencesUseCase(results.flow);
  }

  async start(scope: Scope, key: string, restart = false, preferences?: MeetupPreferences, areaIds: string[] = [],
    searchPreferences?: Pick<MeetupPreferences, "categoryIds" | "budgetLevels" | "minimumRating" | "optimization">) {
    const selectedAreas = [...areaIds].sort();
    const graph = await currentRankingGraph();
    const overrides = searchPreferences && { ...defaultMeetupPreferences(), ...searchPreferences,
      optimization: searchPreferences.optimization ?? "BALANCED" as const };
    const commandParts = [restart, preferences ? discoveryPreferenceKey(preferences) : null, selectedAreas];
    if (overrides) commandParts.push(discoveryPreferenceKey(overrides));
    const command = createHash("sha256").update(JSON.stringify(commandParts)).digest("hex");
    const action = await this.locked(scope, async (tx, session) => {
      const old = await tx.meetup_discovery_searches.findUnique({ where: { meetup_session_id_requester_id_request_key: {
        meetup_session_id: session.id, requester_id: scope.uid, request_key: key,
      } } });
      if (old && discoveryConfiguration(old).command !== command) throw this.keyConflict();
      if (!old && session.status !== "active") throw stale();
      const previous = old ? null : await this.repo.current(tx, session.id, scope.uid);
      const interrupted = previous?.status === "running" ? await this.repo.latest(tx, previous.id) : null;
      if (!old && preferences) {
        this.results.flow.policy.requireManager(session, scope.uid);
        await this.preferenceUpdates.replaceInSession(tx, session, scope.uid, () => preferences, true);
        session = await this.results.flow.repository.get(tx, session.id);
      }
      const snapshot = await this.resolve(tx, session, scope.uid);
      if (old) {
        const current = await this.reconcile(tx, old, snapshot);
        const first = (await this.repo.batches(tx, { search_id: old.id, sequence: 1 }))[0];
        if (!first) throw new NotFoundError("Meetup discovery batch");
        const batch = first.batch;
        return { response: view(scope.uid, current, batch) };
      }

      const active = preferences ? await this.repo.current(tx, session.id, scope.uid) : previous;
      if (active) {
        const current = await this.reconcile(tx, active, snapshot);
        if (!restart && !["superseded", "expired"].includes(current.search.status)) {
          throw new ConflictError("A current search already exists. Retrieve its status or restart it.", "meetup_search_exists");
        }
        await this.supersede(tx, current);
      }
      const configuration = { ...(overrides ?? snapshot.preferences), areaIds: selectedAreas };
      const { countryId } = await this.results.flow.preferences.validateGeography(tx, configuration);
      if (overrides) configuration.countryId = countryId;
      await this.results.flow.preferences.validateCategories(tx, configuration.categoryIds);
      const identity = await sharedSearchKey(tx, snapshot.session, configuration, graph);
      // The session row lock serializes equivalent starts, including across blue/green.
      // Explicit restarts and manager preference writes retain their existing semantics.
      if (identity && !restart && !preferences) {
        const shared = await tx.meetup_discovery_searches.findFirst({ where: {
          meetup_session_id: session.id, input_version: snapshot.session.input_version,
          configuration_fingerprint: discoveryFingerprint(configuration),
          configuration_snapshot: { path: ["identity"], equals: identity },
          status: { in: ["running", "completed", "partial", "exhausted", "limit_reached"] },
          expires_at: { gt: new Date() },
          created_at: { gte: new Date(Date.now() - leaseMs) },
        }, orderBy: { created_at: "desc" } });
        if (shared) {
          const current = await this.reconcile(tx, shared, snapshot);
          if (current.latest.sequence === 1 && current.latest.status !== "failed" &&
              current.latest.status !== "cancelled" && current.search.status !== "superseded" &&
              current.search.status !== "expired" && (current.latest.status === "running" ||
              shared.created_at.getTime() > Date.now() - 30000)) {
            increment("meetup_shared_total", { state: current.latest.status });
            return { response: view(scope.uid, current) };
          }
        }
      }
      // Force repeatable-read contenders with older snapshots to retry and observe this reservation.
      await tx.$executeRaw`UPDATE meetup_sessions SET input_version=input_version WHERE id=${session.id}::uuid`;
      const search = await tx.meetup_discovery_searches.create({ data: {
        meetup_session_id: session.id, requester_id: scope.uid, request_key: key, input_version: snapshot.session.input_version,
        configuration_fingerprint: discoveryFingerprint(configuration),
        configuration_snapshot: { ...saveDiscoveryConfiguration(command, configuration, Boolean(overrides)), identity },
        random_seed: randomUUID(),
        status: "running", expires_at: session.expires_at,
      } });
      const batch = await this.reserve(tx, search, key);
      return { response: view(scope.uid, { search, latest: batch, inputVersion: search.input_version, resultCount: 0 }),
        job: { search, batch }, interruptedBatchId: interrupted?.id };
    });
    if (action.interruptedBatchId) {
      this.workers.get(action.interruptedBatchId)?.abort();
    }
    if (action.job) this.launch(scope, action.job.search, action.job.batch);
    if (!action.response.canManage && action.response.status === "RUNNING") {
      this.realtime.follow(action.response.batch.batchId, scope.uid);
    }
    return action.response;
  }

  async more(scope: Scope, id: string, key: string, after: string) {
    const action = await this.locked(scope, async (tx, session) => {
      const current = await this.load(tx, session, scope.uid, id);
      const { search, latest } = current;
      // Batch keys are search-scoped in storage. Keep independent callers from
      // consuming each other's keys and recognize pre-sharing owner retries.
      const batchKey = "$more$" + createHash("sha256").update(JSON.stringify([scope.uid, key])).digest("hex");
      const replay = (await this.repo.batches(tx, { search_id: id, request_key: { in: search.requester_id === scope.uid
        ? [batchKey, key] : [batchKey] } }))[0]?.batch;
      if (replay) {
        if (replay.previous_batch_id !== after) throw this.keyConflict();
        return { response: view(scope.uid, current, replay) };
      }
      if (search.status === "superseded" || search.status === "expired") return { response: view(scope.uid, current) };
      if (latest.id !== after || latest.status === "running") throw stale();
      if (search.status === "exhausted" || search.status === "limit_reached") return { response: view(scope.uid, current) };
      const batch = await this.reserve(tx, search, batchKey, latest);
      const updated = await tx.meetup_discovery_searches.update({ where: { id }, data: { status: "running" } });
      return { response: view(scope.uid, { ...current, search: updated, latest: batch }),
        job: { search: updated, batch } };
    });
    if (action.job) this.launch(scope, action.job.search, action.job.batch);
    return action.response;
  }

  status(scope: Scope, id?: string) {
    return this.locked(scope, async (tx, session) => view(scope.uid, await this.load(tx, session, scope.uid, id)));
  }

  async roadNetwork(scope: Scope, searchId: string | undefined, signal: AbortSignal) {
    const input = await this.locked(scope, async (tx, session) => {
      const snapshot = await this.resolve(tx, session, scope.uid);
      const selfParticipant = snapshot.participants.find(person => person.id === scope.uid && person.locationAuthorized);
      const origins = selectVisibleRoadOrigins(
        snapshot.readiness?.participants ?? [],
        selfParticipant?.origin ?? null,
      );
      let preferredTarget: { latitude: number; longitude: number } | null = null;
      if (searchId) {
        const current = await this.load(tx, session, scope.uid, searchId, snapshot).catch(() => null);
        if (current && !["superseded", "expired"].includes(current.search.status)) {
          const calcId = current.latest.calculation_id;
          if (calcId) {
            const topRows = await this.results.recommendations.listBatches(tx, [calcId]);
            const top = topRows.sort((a, b) => a.recommendation.rank - b.recommendation.rank)[0];
            const point = (top?.recommendation.ranking_details as { publishedPoint?: { latitude?: number; longitude?: number } } | null)?.publishedPoint;
            if (typeof point?.latitude === "number" && typeof point?.longitude === "number") {
              preferredTarget = { latitude: point.latitude, longitude: point.longitude };
            }
          }
        }
      }
      return { inputVersion: snapshot.session.input_version, origins, preferredTarget };
    });
    return this.roadNetworks.compute({ ...input, signal });
  }

  async cancel(scope: Scope, id: string, batchId: string) {
    const outcome = await this.locked(scope, async (tx, session) => {
      const current = await this.load(tx, session, scope.uid, id);
      if (current.search.requester_id !== scope.uid) throw new ForbiddenError("Only the search initiator can cancel it");
      if (current.latest.id !== batchId) {
        const previous = (await this.repo.batches(tx, { id: batchId, search_id: id }))[0]?.batch;
        if (!previous) throw new NotFoundError("Meetup discovery batch");
        return { response: view(scope.uid, current, previous) };
      }
      if (current.latest.status !== "running") return { response: view(scope.uid, current) };
      const cancelled = await this.finish(tx, current, "cancelled", "search_cancelled");
      return { response: view(scope.uid, cancelled), cancelled };
    });
    if (outcome.cancelled) {
      this.workers.get(batchId)?.abort();
      await this.emit(scope, outcome.cancelled.search, outcome.cancelled.latest, "search_cancelled");
    }
    return outcome.response;
  }

  async accumulated(scope: Scope, id: string, batchId?: string) {
    return this.locked(scope, async (tx, session) => {
      const snapshot = await this.resolve(tx, session, scope.uid);
      const current = await this.load(tx, session, scope.uid, id, snapshot);
      const base = view(scope.uid, current);
      if (["superseded", "expired"].includes(current.search.status)) {
        return { ...base, locationParticipantCount: 0, excludedParticipantCount: 0, sharedGeometry: null, recommendations: [] };
      }
      const preferences = discoverySearchPreferences(current.search, snapshot.preferences);
      const batches = await this.repo.batches(tx, {
        search_id: id, ...(batchId ? { id: batchId } : { calculation_id: { not: null } }),
      });
      if (batchId && !batches.length) throw new NotFoundError("Meetup discovery batch");
      const selected = batchId ? batches[0]!.batch : current.latest;
      const participants = eligibleLocationParticipants(snapshot.participants);
      const sharedVisible = await monitor("privacy_filter", () => canViewSharedArea(scope.uid, snapshot.participants));
      const now = new Date();
      const calculations = new Map<string, number>();
      for (const { batch, calculation } of batches) {
        if (!calculation || !batch.place_ids.length || !calculation.completed_at ||
            calculation.optimization_policy_version !== meetupOptimizationPolicyVersion ||
            calculation.input_fingerprint !== snapshot.session.input_fingerprint ||
            (!["ready", "partial"].includes(calculation.status) && !(calculation.status === "stale" && calculation.expires_at <= now))) continue;
        calculations.set(calculation.id, batch.sequence);
      }
      const rows = await this.results.recommendations.listBatches(tx, [...calculations.keys()]);
      rows.sort((a, b) => calculations.get(a.recommendation.calculation_id)! -
        calculations.get(b.recommendation.calculation_id)! || a.recommendation.rank - b.recommendation.rank);
      const eligible = await this.results.filters.findPersistedCandidates(tx, rows.map(row => row.recommendation.place_id),
        [...calculations.keys()], preferences, current.search.created_at, true);
      const byCalculationAndPlace = new Map(eligible.map(({ calculationId, candidate }) =>
        [`${calculationId}:${candidate.placeId}`, candidate]));
      const recommendations = rows.flatMap(row => {
        const { calculation_id: id, place_id: placeId } = row.recommendation;
        const place = byCalculationAndPlace.get(`${id}:${placeId}`);
        if (!place) return [];
        return [this.serializer.recommendation(row, place)];
      });
      const recent = selected.calculation_id ?? (batchId ? null : [...calculations.keys()].at(-1));
      return { ...view(scope.uid, current, selected), recommendations,
        locationParticipantCount: participants.length,
        excludedParticipantCount: Math.max(0, (snapshot.readiness?.intended ?? 0) - participants.length),
        sharedGeometry: sharedVisible && recent ? await this.results.calculations.sharedGeometry(tx, recent) : null,
      };
    });
  }

  private launch(scope: Scope, search: Search, batch: Batch) {
    const worker = new AbortController();
    this.workers.set(batch.id, worker);
    const deadline = AbortSignal.timeout(meetupSearchPolicy.deadlineMs);
    const signal = AbortSignal.any([worker.signal, deadline]);
    void monitor("discovery", () => this.run(scope, search, batch, signal), 0, signal)
      .catch(async (error: unknown) => {
        if (worker.signal.aborted) return;
        logger.warn({ searchId: search.id, batchId: batch.id, code: errorCode(error) }, "Meetup discovery worker stopped");
        const timedOut = deadline.aborted || (error instanceof AppError && error.code === "DEADLINE_EXCEEDED");
        const stage = timedOut ? "search_deadline_reached" : "search_failed";
        try {
          const failed = await this.locked(scope, async (tx, session) => {
            const current = await this.load(tx, session, scope.uid, search.id);
            if (current.latest.id !== batch.id || current.latest.status !== "running") return null;
            return this.finish(tx, current, "failed", stage);
          });
          if (failed) await this.emit(scope, failed.search, failed.latest, stage);
        } catch {
          logger.warn({ searchId: search.id, batchId: batch.id }, "Meetup discovery failure will recover when its lease expires");
        }
      })
      .finally(() => this.workers.delete(batch.id));
  }

  private async run(scope: Scope, search: Search, batch: Batch, signal: AbortSignal) {
    await this.emit(scope, search, batch, "search_started");
    const input = await this.locked(scope, async (tx, session) => {
      const snapshot = await this.resolve(tx, session, scope.uid);
      const current = await this.load(tx, session, scope.uid, search.id, snapshot);
      if (!this.owns(current, batch)) return null;
      const seen = await tx.meetup_discovery_results.findMany({
        where: { search_id: search.id }, select: { place_id: true },
      });
      const preferences = discoverySearchPreferences(search, snapshot.preferences);
      await this.results.flow.preferences.validateGeography(tx, preferences);
      return { ...snapshot, preferences, seen: seen.map(row => row.place_id) };
    });
    if (!input) return;

    const limit = Math.min(meetupRecommendationLimit, meetupDiscoveryLimit - input.seen.length);
    const result = await this.geographic.search({
      participants: input.participants, preferences: input.preferences, limit, signal,
      io: {
        routingParticipants: () => this.results.flow.routingParticipants(scope.uid, scope.sessionId,
          input.session.input_version, input.session.input_fingerprint),
        stage: async (stage, counts) => {
          if (!await this.stage(scope, search, batch, stage, signal, counts)) throw stale();
        },
        coveringRadius: (origins, shared) => this.results.flow.repository.spatialSearch(shared, tx => this.spatial.coveringRadius(tx, origins)),
        candidates: (geometry, count) => this.results.flow.repository.spatialSearch(signal, tx =>
          this.results.filters.withinSharedArea(tx, input.preferences, geometry, input.seen, count, search.created_at)),
      },
    });
    signal.throwIfAborted();
    const outcome = await this.locked(scope, async (tx, session) => {
      signal.throwIfAborted();
      const snapshot = await this.resolve(tx, session, scope.uid);
      const current = await this.load(tx, session, scope.uid, search.id, snapshot);
      if (!this.owns(current, batch)) return null;
      const placeIds = result.ranked.map(row => row.candidate.placeId);
      await this.results.recommendations.lockCatalogPlaces(tx, placeIds);
      const eligible = await this.results.filters.findCatalogCandidates(tx, placeIds, input.preferences,
        search.created_at);
      const points = new Map(eligible.map(place => [place.placeId, place.point]));
      if (result.ranked.some(({ candidate }) => points.get(candidate.placeId)?.latitude !== candidate.point.latitude ||
          points.get(candidate.placeId)?.longitude !== candidate.point.longitude)) throw stale();

      const count = current.resultCount + placeIds.length;
      if (count > meetupDiscoveryLimit) throw stale();
      const status = count >= meetupDiscoveryLimit ? "limit_reached" : result.exhausted ? "exhausted" :
        !placeIds.length ? "failed" : placeIds.length < limit ? "partial" : "completed";
      const stage = status === "limit_reached" ? "search_limit_reached" : status === "exhausted" ? "search_exhausted" :
        status === "failed" ? "search_failed" : "search_completed";
      const recommendations = await monitor("result_publication", () => this.publish(tx, { ...snapshot, preferences: input.preferences }, batch, result));
      await this.repo.discover(tx, search.id, batch.id, current.resultCount, recommendations);
      signal.throwIfAborted();
      return this.finish(tx, { ...current, resultCount: count }, status, stage, {}, {
        candidate_count: result.candidateCount, routed_count: placeIds.length,
      });
    });
    if (!outcome) return;
    if (outcome.latest.place_ids.length) await this.emit(scope, outcome.search, outcome.latest, "batch_results_ready");
    const finalStage = discoveryStages.find(stage => stage === outcome.latest.stage);
    if (finalStage) await this.emit(scope, outcome.search, outcome.latest, finalStage);
  }

  private async publish(tx: Prisma.TransactionClient, snapshot: Snapshot, batch: Batch, result: MeetupSearchOutcome) {
    const { session, preferences, readiness } = snapshot;
    if (!readiness || !session.input_fingerprint) throw stale();
    const attempt = await this.results.calculations.nextAttempt(tx, session.id, session.input_version);
    const expires = new Date(Math.min(session.expires_at.getTime(), Date.now() + 30 * 60 * 1000));
    const usable = result.participantCount;
    const record = await this.results.calculations.create(tx, session.id, session.input_version, session.input_fingerprint,
      attempt, { intended: readiness.intended, usable, requiring_setup: readiness.intended - usable, status: readiness.status }, expires, batch.id);
    const explanationCodes = meetupCatalogExplanations(preferences);
    const recommendations = await this.results.recommendations.create(tx, record,
      result.ranked.map(({ candidate, metrics }) => ({
        placeId: candidate.placeId, publishedPoint: candidate.point, explanationCodes, metrics,
      })));
    if (result.geometry) await this.results.calculations.saveSharedGeometry(tx, record.id, result.geometry);
    await tx.meetup_calculations.update({ where: { id: record.id }, data: {
      status: geographicCalculationStatus(result, readiness.intended), completed_at: new Date(),
      candidate_count: result.candidateCount, expansion_iterations: result.iterations,
      failure_code: result.failureCode,
    } });
    await tx.meetup_discovery_batches.update({ where: { id: batch.id }, data: { calculation_id: record.id } });
    return recommendations;
  }

  private async stage(scope: Scope, search: Search, batch: Batch, stage: DiscoveryStage, signal: AbortSignal,
    details: { candidate_count?: number; routed_count?: number } = {}) {
    signal.throwIfAborted();
    const updated = await this.locked(scope, async (tx, session) => {
      if (session.status !== "active" || session.input_version !== search.input_version) return null;
      const latest = await this.repo.latest(tx, search.id);
      if (!latest || !this.owns({ latest }, batch)) return null;
      return { ...await tx.meetup_discovery_batches.update({ where: { id: batch.id }, data: { stage, ...details } }),
        place_ids: latest.place_ids };
    });
    if (updated) await this.emit(scope, search, updated, stage);
    return Boolean(updated);
  }

  private async emit(scope: Scope, search: Search, batch: Batch, stage: DiscoveryStage) {
    const io = getChatIo();
    if (!io) return;
    try {
      await this.realtime.deliverDiscovery(io, search.requester_id, {
        sessionId: scope.sessionId, searchId: search.id, batchId: batch.id, stage,
        inputVersion: search.input_version, candidateCount: batch.candidate_count, rankedCount: batch.routed_count,
      }, scope.uid);
    } catch {
      logger.warn({ searchId: search.id, batchId: batch.id }, "Meetup discovery realtime event was unavailable");
    }
  }

  private locked<T>(scope: Scope, fn: (tx: Prisma.TransactionClient, session: MeetupSession) => Promise<T>) {
    return this.results.flow.withSession(scope.uid, scope.sessionId, async (tx, session) => {
      await tx.$queryRaw`SELECT id FROM meetup_sessions WHERE id = ${session.id}::uuid FOR UPDATE`;
      return fn(tx, await monitor("repository.session", () => this.results.flow.repository.get(tx, session.id)));
    });
  }

  private async resolve(tx: Prisma.TransactionClient, session: MeetupSession, uid: string) {
    let participants: MeetupLocationParticipant[] = [];
    const { preferences, readiness } = await monitor("participant_authorization", () => this.results.flow.resolve(tx, session, uid, undefined,
      rows => { participants = rows; }));
    return { uid, preferences, readiness, participants, session: await this.results.flow.repository.get(tx, session.id) };
  }

  private async load(tx: Prisma.TransactionClient, session: MeetupSession, uid: string, id?: string, snapshot?: Snapshot) {
    if (id) {
      const search = await tx.meetup_discovery_searches.findFirst({ where: { id, meetup_session_id: session.id } });
      if (!search) throw new NotFoundError("Meetup discovery search");
      return this.reconcile(tx, search, snapshot ?? await this.resolve(tx, session, uid));
    }
    snapshot ??= await this.resolve(tx, session, uid);
    const search = await this.repo.currentForMember(tx, session.id, uid, snapshot.session.input_version);
    if (!search) throw new NotFoundError("Meetup discovery search");
    return this.reconcile(tx, search, snapshot);
  }

  private async reconcile(tx: Prisma.TransactionClient, search: Search, snapshot: Snapshot): Promise<DiscoverySnapshot> {
    const latest = await this.repo.latest(tx, search.id);
    if (!latest) throw new NotFoundError("Meetup discovery batch");
    const current = { search, latest, inputVersion: snapshot.session.input_version, resultCount: await this.repo.count(tx, search.id) };
    if (search.status === "superseded" || search.status === "expired") {
      const batch = latest.status === "running" || latest.status === "queued"
        ? await this.repo.finish(tx, latest, "cancelled", "search_cancelled") : latest;
      return { ...current, latest: batch };
    }
    if (snapshot.session.status !== "active" || search.expires_at <= new Date()) {
      return this.closeSearch(tx, current, "expired");
    }
    if (search.input_version !== snapshot.session.input_version ||
        search.configuration_fingerprint !== discoveryFingerprint(discoverySearchPreferences(search, snapshot.preferences))) return this.supersede(tx, current);
    if (latest.status === "running") {
      if (!latest.lease_expires_at || latest.lease_expires_at <= new Date()) return this.finish(tx, current, "failed", "search_failed");
    }
    return current;
  }

  private async closeSearch(tx: Prisma.TransactionClient, current: DiscoverySnapshot, status: "superseded" | "expired") {
    const { search, latest } = current;
    const batch = latest.status === "running" || latest.status === "queued"
      ? await this.repo.finish(tx, latest, "cancelled", "search_cancelled") : latest;
    const updated = await tx.meetup_discovery_searches.update({ where: { id: search.id }, data: {
      status,
    } });
    return { ...current, search: updated, latest: batch };
  }

  private supersede(tx: Prisma.TransactionClient, current: DiscoverySnapshot) {
    return current.search.status === "superseded" ? current : this.closeSearch(tx, current, "superseded");
  }

  private async reserve(tx: Prisma.TransactionClient, search: Search, key: string, previous?: Batch): Promise<Batch> {
    if (this.workers.size >= meetupSearchPolicy.maxConcurrentSearches * 5) {
      throw new AppError(503, "Smart Meetup is busy. Retry shortly.", "meetup_search_busy");
    }
    const row = await tx.meetup_discovery_batches.create({ data: {
      search_id: search.id, request_key: key, sequence: (previous?.sequence ?? 0) + 1,
      previous_batch_id: previous?.id, status: "running",
      stage: "search_started", lease_token: randomUUID(), lease_expires_at: new Date(Date.now() + leaseMs),
    } });
    return { ...row, place_ids: [] };
  }

  private async finish(tx: Prisma.TransactionClient, current: DiscoverySnapshot,
    status: "completed" | "partial" | "exhausted" | "limit_reached" | "cancelled" | "failed",
    stage: DiscoveryStage, searchData: Prisma.meetup_discovery_searchesUpdateInput = {},
    batchData: Prisma.meetup_discovery_batchesUncheckedUpdateInput = {}) {
    const batchStatus = status === "exhausted" || status === "limit_reached" ? "completed" : status;
    const batch = await this.repo.finish(tx, current.latest, batchStatus, stage, batchData);
    const search = await tx.meetup_discovery_searches.update({
      where: { id: current.search.id }, data: { ...searchData, status },
    });
    return { ...current, search, latest: batch };
  }

  private owns({ latest }: Pick<DiscoverySnapshot, "latest">, expected: Batch) {
    return latest.id === expected.id && latest.status === "running" && latest.lease_token === expected.lease_token &&
      (latest.lease_expires_at?.getTime() ?? 0) > Date.now();
  }

  private keyConflict() {
    return new ConflictError("This idempotency key was used with different inputs", "meetup_search_key_conflict");
  }
}
