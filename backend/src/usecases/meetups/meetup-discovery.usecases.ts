import { createHash, randomUUID } from "node:crypto";
import { isDeepStrictEqual } from "node:util";
import type { Prisma } from "@prisma/client";
import { meetupDiscoveryLimit, meetupRecommendationLimit, meetupSearchPolicy } from "../../config/meetup-discovery.js";
import { getChatIo } from "../../realtime/chat-emitter.js";
import { errorCode, logger } from "../../monitoring/logger.js";
import { discoveryConfiguration, MeetupDiscoveryRepository, saveDiscoveryConfiguration,
  type DiscoveryBatch as Batch, type DiscoverySearch as Search } from "../../repositories/meetups/meetup-discovery.repository.js";
import { discoveryFingerprint, discoveryPreferenceKey } from "../../services/meetups/meetup-discovery-fingerprint.js";
import { MeetupSpatialRepository } from "../../repositories/meetups/meetup-spatial.repository.js";
import { canViewSharedReachability, eligibleRoutingParticipants, MeetupNetworkSearchService, networkCalculationStatus,
  type MeetupContour, type MeetupSearchOutcome } from "../../services/meetups/meetup-network-search.service.js";
import { MeetupResultPrivacySerializer } from "../../services/meetups/meetup-result-privacy.serializer.js";
import { SmartMeetupRealtimeService } from "../../services/meetups/smart-meetup-realtime.service.js";
import { getRoadNetworkExpansionService, visualizationOrigins } from "../../services/routing/road-network-expansion.service.js";
import { discoveryStages, type DiscoveryStage } from "../../types/meetups/meetup-discovery.js";
import type { MeetupPreferences } from "../../types/meetups/meetup-preferences.js";
import { meetupCatalogExplanations } from "../../types/meetups/meetup-result.js";
import type { MeetupSession } from "../../types/meetups/meetup-session.js";
import type { RoutingParticipant } from "../../types/routing/routing-provider.js";
import { AppError, ConflictError, NotFoundError } from "../../utils/errors.js";
import { UpdateMeetupPreferencesUseCase } from "./meetup-preferences.usecases.js";
import type { GetMeetupResultsUseCase } from "./meetup-result.usecases.js";

const leaseMs = 120_000;
const contourTtlMs = 5 * 60_000;
const maxContourBytes = 12 * 1024 * 1024;
type Scope = { uid: string; sessionId: string };
type Snapshot = Awaited<ReturnType<MeetupDiscoveryUseCases["resolve"]>>;
type DiscoverySnapshot = { search: Search; latest: Batch; inputVersion: number; resultCount: number };
const stale = () => new ConflictError("The Smart Meetup search changed. Recover current search status.", "stale_meetup_search");

function batchView(batch: Batch, inputVersion: number) {
  const status = batch.stage === "search_exhausted" ? "EXHAUSTED" : batch.stage === "search_limit_reached" ? "LIMIT_REACHED" :
    batch.status.toUpperCase();
  return {
    batchId: batch.id, sequence: batch.sequence, inputVersion, status,
    stage: batch.stage, candidateCount: batch.candidate_count, routedCount: batch.routed_count,
    placeIds: batch.place_ids, createdAt: batch.created_at, finishedAt: batch.finished_at,
    failureCode: batch.failureCode ?? (batch.stage === "search_deadline_reached" ? "DEADLINE_EXCEEDED" :
      batch.status === "failed" ? "CALCULATION_FAILED" : null),
  };
}

function view({ search, latest, inputVersion, resultCount }: DiscoverySnapshot, batch = latest) {
  const { preferences, areaIds } = discoveryConfiguration(search);
  const redacted = search.status === "superseded" || search.status === "expired";
  return {
    searchId: search.id, sessionId: search.meetup_session_id, status: search.status.toUpperCase(), resultCount,
    inputVersion,
    preferences, areaIds,
    createdAt: search.created_at, expiresAt: search.expires_at,
    batchSize: meetupRecommendationLimit, maxResults: meetupDiscoveryLimit,
    batch: batchView(redacted ? { ...batch, place_ids: [] } : batch, search.input_version), latestBatchId: latest.id,
  };
}

export class MeetupDiscoveryUseCases {
  private readonly workers = new Map<string, AbortController>();
  private readonly contourHistory = new Map<string, { contours: MeetupContour[]; bytes: number; timer: NodeJS.Timeout }>();
  private contourBytes = 0;
  private readonly preferenceUpdates: UpdateMeetupPreferencesUseCase;

  constructor(private readonly results: GetMeetupResultsUseCase,
    private readonly repo = new MeetupDiscoveryRepository(),
    private readonly network = new MeetupNetworkSearchService(),
    private readonly spatial = new MeetupSpatialRepository(),
    private readonly serializer = new MeetupResultPrivacySerializer(),
    private readonly realtime = new SmartMeetupRealtimeService()) {
    this.preferenceUpdates = new UpdateMeetupPreferencesUseCase(results.flow);
  }

  async start(scope: Scope, key: string, restart = false, preferences?: MeetupPreferences, areaIds: string[] = []) {
    const selectedAreas = [...areaIds].sort();
    const command = createHash("sha256").update(JSON.stringify([
      restart, preferences ? discoveryPreferenceKey(preferences) : null, selectedAreas,
    ])).digest("hex");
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
        return { response: view(current, batch) };
      }

      const active = preferences ? await this.repo.current(tx, session.id, scope.uid) : previous;
      if (active) {
        const current = await this.reconcile(tx, active, snapshot);
        if (!restart && !["superseded", "expired"].includes(current.search.status)) {
          throw new ConflictError("A current search already exists. Retrieve its status or restart it.", "meetup_search_exists");
        }
        await this.supersede(tx, current);
      }
      const configuration = { ...snapshot.preferences, areaIds: selectedAreas };
      await this.results.flow.preferences.validateGeography(tx, configuration);
      await this.results.flow.preferences.validateCategories(tx, snapshot.preferences.categoryIds);
      const search = await tx.meetup_discovery_searches.create({ data: {
        meetup_session_id: session.id, requester_id: scope.uid, request_key: key, input_version: snapshot.session.input_version,
        configuration_fingerprint: discoveryFingerprint(configuration),
        configuration_snapshot: saveDiscoveryConfiguration(command, configuration), random_seed: randomUUID(),
        status: "running", expires_at: session.expires_at,
      } });
      const batch = await this.reserve(tx, search, key);
      return { response: view({ search, latest: batch, inputVersion: search.input_version, resultCount: 0 }),
        job: { search, batch }, interruptedBatchId: interrupted?.id };
    });
    if (action.interruptedBatchId) {
      this.workers.get(action.interruptedBatchId)?.abort();
      this.removeContours(action.interruptedBatchId);
    }
    if (action.job) this.launch(scope, action.job.search, action.job.batch);
    return action.response;
  }

  async more(scope: Scope, id: string, key: string, after: string) {
    const action = await this.locked(scope, async (tx, session) => {
      const current = await this.load(tx, session, scope.uid, id);
      const { search, latest } = current;
      const replay = (await this.repo.batches(tx, { search_id: id, request_key: key }))[0]?.batch;
      if (replay) {
        if (replay.previous_batch_id !== after) throw this.keyConflict();
        return { response: view(current, replay) };
      }
      if (search.status === "superseded" || search.status === "expired") return { response: view(current) };
      if (latest.id !== after || latest.status === "running") throw stale();
      if (search.status === "exhausted" || search.status === "limit_reached") return { response: view(current) };
      const batch = await this.reserve(tx, search, key, latest);
      const updated = await tx.meetup_discovery_searches.update({ where: { id }, data: { status: "running" } });
      return { response: view({ ...current, search: updated, latest: batch }),
        job: { search: updated, batch } };
    });
    if (action.job) this.launch(scope, action.job.search, action.job.batch);
    return action.response;
  }

  status(scope: Scope, id?: string) {
    return this.locked(scope, async (tx, session) => view(await this.load(tx, session, scope.uid, id)));
  }

  async expansion(scope: Scope, id: string, batchId: string, disconnect: AbortSignal, includeNetworks = false) {
    const read = () => this.locked(scope, async (tx, session) => {
      disconnect.throwIfAborted();
      const snapshot = await this.resolve(tx, session, scope.uid);
      const current = await this.load(tx, session, scope.uid, id, snapshot);
      const { batch } = (await this.repo.batches(tx, { id: batchId, search_id: id }))[0] ?? {};
      if (!batch) throw new NotFoundError("Meetup discovery batch");
      const inputVersion = current.inputVersion;
      if (["superseded", "expired"].includes(current.search.status) || ["cancelled", "failed"].includes(batch.status)) {
        return { inputVersion, contours: [], origins: [] };
      }
      const history = this.contourHistory.get(batchId)?.contours ?? [];
      const participants = eligibleRoutingParticipants(snapshot.participants);
      const standalone = session.session_type === "standalone";
      const sharedVisible = canViewSharedReachability(scope.uid, standalone, participants);
      const visibleParticipants = new Set(participants
        .filter(person => standalone || person.id === scope.uid).map(person => person.id));
      // Re-check current participation and input version on every read. Memory holds only
      // the subset this search requester could see when the request was calculated.
      disconnect.throwIfAborted();
      const origins = includeNetworks && batchId === current.latest.id
        ? visualizationOrigins(snapshot.participants, scope.uid, standalone) : [];
      return { inputVersion, origins, contours: history.map(contour => ({
        ...contour, sharedGeometry: sharedVisible ? contour.sharedGeometry : null,
        participantRegions: contour.participantRegions.filter(region => visibleParticipants.has(region.participantId)),
      })) };
    });

    const snapshot = await read();
    if (!snapshot.origins.length) return { networks: [], contours: snapshot.contours };
    const service = getRoadNetworkExpansionService();
    if (!service.enabled) return { networks: [], contours: snapshot.contours };
    // The optional routing call must not hold a database transaction or a session lock.
    const key = JSON.stringify([scope.uid, scope.sessionId, id, snapshot.inputVersion]);
    const { networks } = await service.expand(key, snapshot.origins, disconnect);
    const current = await read();
    disconnect.throwIfAborted();
    // Re-resolve membership, scope and routing authorization before publishing graph edges.
    const stillCurrent = current.inputVersion === snapshot.inputVersion && isDeepStrictEqual(current.origins, snapshot.origins);
    return { networks: stillCurrent ? networks : [], contours: current.contours };
  }

  async cancel(scope: Scope, id: string, batchId: string) {
    const outcome = await this.locked(scope, async (tx, session) => {
      const current = await this.load(tx, session, scope.uid, id);
      if (current.latest.id !== batchId) {
        const previous = (await this.repo.batches(tx, { id: batchId, search_id: id }))[0]?.batch;
        if (!previous) throw new NotFoundError("Meetup discovery batch");
        return { response: view(current, previous) };
      }
      if (current.latest.status !== "running") return { response: view(current) };
      const cancelled = await this.finish(tx, current, "cancelled", "search_cancelled");
      return { response: view(cancelled), cancelled };
    });
    if (outcome.cancelled) {
      this.workers.get(batchId)?.abort();
      this.removeContours(batchId);
      await this.emit(scope, outcome.cancelled.search, outcome.cancelled.latest, "search_cancelled");
    }
    return outcome.response;
  }

  async accumulated(scope: Scope, id: string, batchId?: string) {
    return this.locked(scope, async (tx, session) => {
      const snapshot = await this.resolve(tx, session, scope.uid);
      const current = await this.load(tx, session, scope.uid, id, snapshot);
      const base = view(current);
      if (["superseded", "expired"].includes(current.search.status)) {
        return { ...base, routingParticipantCount: 0, excludedParticipantCount: 0, sharedGeometry: null, recommendations: [] };
      }
      const preferences = this.searchPreferences(current.search, snapshot.preferences);
      const batches = await this.repo.batches(tx, {
        search_id: id, ...(batchId ? { id: batchId } : { calculation_id: { not: null } }),
      });
      if (batchId && !batches.length) throw new NotFoundError("Meetup discovery batch");
      const selected = batchId ? batches[0]!.batch : current.latest;
      const participants = eligibleRoutingParticipants(snapshot.participants);
      const caller = snapshot.participants.find(person => person.id === scope.uid);
      const sharedVisible = canViewSharedReachability(scope.uid, session.session_type === "standalone", participants);
      const calculations = new Map<string, { sequence: number; estimatesAvailable: boolean }>();
      for (const { batch, calculation } of batches) {
        if (!calculation || !batch.place_ids.length ||
            (!["ready", "partial"].includes(calculation.status) && !(calculation.status === "stale" && calculation.expires_at <= new Date()))) continue;
        calculations.set(calculation.id, { sequence: batch.sequence,
          estimatesAvailable: await this.results.calculations.isAvailable(tx, calculation.id) });
      }
      const rows = await this.results.recommendations.listBatches(tx, [...calculations.keys()], scope.uid);
      rows.sort((a, b) => calculations.get(a.recommendation.calculation_id)!.sequence -
        calculations.get(b.recommendation.calculation_id)!.sequence || a.recommendation.rank - b.recommendation.rank);
      const eligible = await this.results.filters.findPersistedCandidates(tx, rows.map(row => row.recommendation.place_id),
        [...calculations.keys()], preferences, current.search.created_at, true);
      const byCalculationAndPlace = new Map(eligible.map(({ calculationId, candidate }) =>
        [`${calculationId}:${candidate.placeId}`, candidate]));
      const recommendations = rows.flatMap(row => {
        const { calculation_id: id, place_id: placeId } = row.recommendation;
        const place = byCalculationAndPlace.get(`${id}:${placeId}`);
        const calc = calculations.get(id)!;
        if (!place) return [];
        const entry = calc.estimatesAvailable ? row : { ...row, estimates: [] };
        return [this.serializer.recommendation(entry, place, scope.uid, caller, sharedVisible && calc.estimatesAvailable)];
      });
      const recent = selected.calculation_id ?? (batchId ? null : [...calculations.keys()].at(-1));
      return { ...view(current, selected), recommendations,
        routingParticipantCount: participants.length,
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
    void this.run(scope, search, batch, signal)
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
      const preferences = this.searchPreferences(search, snapshot.preferences);
      await this.results.flow.preferences.validateGeography(tx, preferences);
      return { ...snapshot, preferences, seen: seen.map(row => row.place_id) };
    });
    if (!input) return;

    const limit = Math.min(meetupRecommendationLimit, meetupDiscoveryLimit - input.seen.length);
    const standalone = input.session.session_type === "standalone";
    const sharedVisible = canViewSharedReachability(scope.uid, standalone, input.participants);
    const result = await this.network.search({
      participants: input.participants, preferences: input.preferences, limit, signal, captureContours: true,
      cacheScope: JSON.stringify([scope.uid, scope.sessionId, search.input_version]),
      io: {
        stage: async (stage, counts) => {
          if (!await this.stage(scope, search, batch, stage, signal, counts)) throw stale();
        },
        intersect: groups => this.results.flow.repository.spatialSearch(signal, tx => this.spatial.resolve(tx, groups)),
        candidates: (geometry, count) => this.results.flow.repository.spatialSearch(signal, tx =>
          this.results.filters.withinSharedArea(tx, input.preferences, geometry, input.seen, count, search.created_at)),
        contour: contour => this.recordContour(batch.id, {
          ...contour, sharedGeometry: sharedVisible ? contour.sharedGeometry : null,
          participantRegions: contour.participantRegions.filter(region => standalone || region.participantId === scope.uid),
        }),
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
        search.created_at, result.geometry ?? undefined);
      const points = new Map(eligible.map(place => [place.placeId, place.point]));
      if (result.ranked.some(({ candidate }) => points.get(candidate.placeId)?.latitude !== candidate.point.latitude ||
          points.get(candidate.placeId)?.longitude !== candidate.point.longitude)) throw stale();

      const count = current.resultCount + placeIds.length;
      if (count > meetupDiscoveryLimit) throw stale();
      const status = count >= meetupDiscoveryLimit ? "limit_reached" : result.exhausted ? "exhausted" :
        !placeIds.length ? "failed" : placeIds.length < limit ? "partial" : "completed";
      const stage = status === "limit_reached" ? "search_limit_reached" : status === "exhausted" ? "search_exhausted" :
        status === "failed" ? "search_failed" : "search_completed";
      const recommendations = await this.publish(tx, { ...snapshot, preferences: input.preferences }, batch, result);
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
    const usable = result.participants.length;
    const record = await this.results.calculations.create(tx, session.id, session.input_version, session.input_fingerprint,
      attempt, { intended: readiness.intended, usable, requiring_setup: readiness.intended - usable, status: readiness.status }, expires, batch.id);
    const explanationCodes = meetupCatalogExplanations(preferences);
    const { recommendations, allVenuesRouted, routingGraphVersion } = await this.results.recommendations.create(tx, record,
      result.ranked.map(({ candidate, estimates, metrics }) => ({
        placeId: candidate.placeId, publishedPoint: candidate.point, explanationCodes, estimates, metrics,
      })));
    if (result.ranked.length && !allVenuesRouted) throw stale();
    if (result.geometry) await this.results.calculations.saveSharedGeometry(tx, record.id, result.geometry);
    await tx.meetup_calculations.update({ where: { id: record.id }, data: {
      status: networkCalculationStatus(result, readiness.intended), completed_at: new Date(),
      candidate_count: result.candidateCount, expansion_iterations: result.iterations,
      failure_code: result.failureCode, routing_graph_version: routingGraphVersion,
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
      await this.realtime.deliverDiscovery(io, scope.uid, {
        sessionId: scope.sessionId, searchId: search.id, batchId: batch.id, stage,
        inputVersion: search.input_version, candidateCount: batch.candidate_count, routedCount: batch.routed_count,
      });
    } catch {
      logger.warn({ searchId: search.id, batchId: batch.id }, "Meetup discovery realtime event was unavailable");
    }
  }

  private searchPreferences(search: Search, preferences: MeetupPreferences): MeetupPreferences {
    return { ...preferences, areaIds: discoveryConfiguration(search).areaIds };
  }

  private recordContour(batchId: string, contour: MeetupContour) {
    if (!contour.sharedGeometry && !contour.participantRegions.length) return;
    const bytes = Buffer.byteLength(JSON.stringify(contour));
    if (bytes > maxContourBytes) return;
    const current = this.contourHistory.get(batchId);
    if (current) clearTimeout(current.timer);
    const entry = { contours: [...current?.contours ?? [], contour], bytes: (current?.bytes ?? 0) + bytes,
      timer: setTimeout(() => this.removeContours(batchId), contourTtlMs).unref() };
    this.contourHistory.set(batchId, entry);
    this.contourBytes += bytes;
    for (const key of this.contourHistory.keys()) {
      if (this.contourBytes <= maxContourBytes && this.contourHistory.size <= 64) break;
      this.removeContours(key);
    }
  }

  private removeContours(batchId: string) {
    const entry = this.contourHistory.get(batchId);
    if (!entry) return;
    clearTimeout(entry.timer);
    this.contourBytes -= entry.bytes;
    this.contourHistory.delete(batchId);
  }

  private locked<T>(scope: Scope, fn: (tx: Prisma.TransactionClient, session: MeetupSession) => Promise<T>) {
    return this.results.flow.withSession(scope.uid, scope.sessionId, async (tx, session) => {
      await tx.$queryRaw`SELECT id FROM meetup_sessions WHERE id = ${session.id}::uuid FOR UPDATE`;
      return fn(tx, await this.results.flow.repository.get(tx, session.id));
    });
  }

  private async resolve(tx: Prisma.TransactionClient, session: MeetupSession, uid: string) {
    let participants: RoutingParticipant[] = [];
    const { preferences, readiness } = await this.results.flow.resolve(tx, session, uid, undefined,
      rows => { participants = rows; });
    return { uid, preferences, readiness, participants, session: await this.results.flow.repository.get(tx, session.id) };
  }

  private async load(tx: Prisma.TransactionClient, session: MeetupSession, uid: string, id?: string, snapshot?: Snapshot) {
    const search = id ? await tx.meetup_discovery_searches.findFirst({
      where: { id, meetup_session_id: session.id, requester_id: uid },
    }) : await this.repo.current(tx, session.id, uid);
    if (!search) throw new NotFoundError("Meetup discovery search");
    return this.reconcile(tx, search, snapshot ?? await this.resolve(tx, session, uid));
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
        search.configuration_fingerprint !== discoveryFingerprint(this.searchPreferences(search, snapshot.preferences))) return this.supersede(tx, current);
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
    if (this.workers.size >= meetupSearchPolicy.maxConcurrentSearches) {
      throw new AppError(429, "Smart Meetup is busy. Retry shortly.", "meetup_search_busy");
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
