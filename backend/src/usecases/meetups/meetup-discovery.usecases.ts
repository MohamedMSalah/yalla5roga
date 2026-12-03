import { createHash, randomUUID } from "node:crypto";
import type { Prisma } from "@prisma/client";
import { prisma } from "../../config/database.js";
import { meetupDiscoveryLimit, meetupRecommendationLimit } from "../../config/meetup-discovery.js";
import { getChatIo } from "../../realtime/chat-emitter.js";
import { logger } from "../../monitoring/logger.js";
import { discoveryConfiguration, MeetupDiscoveryRepository, saveDiscoveryConfiguration,
  type DiscoveryBatch as Batch, type DiscoverySearch as Search } from "../../repositories/meetups/meetup-discovery.repository.js";
import { discoveryFingerprint, discoveryPreferenceKey } from "../../services/meetups/meetup-discovery-fingerprint.js";
import { meetupScanPivot, type MeetupScanCursor } from "../../services/meetups/meetup-candidate-filter.service.js";
import { MeetupCandidateRankingService } from "../../services/meetups/meetup-candidate-ranking.service.js";
import { MeetupResultPrivacySerializer } from "../../services/meetups/meetup-result-privacy.serializer.js";
import { SmartMeetupRealtimeService } from "../../services/meetups/smart-meetup-realtime.service.js";
import { getTravelMatrixService } from "../../services/routing/valhalla-route-preview.service.js";
import { getRoadNetworkExpansionService, visualizationOrigins } from "../../services/routing/road-network-expansion.service.js";
import { discoveryStages, type DiscoveryEvent, type DiscoveryStage } from "../../types/meetups/meetup-discovery.js";
import type { MeetupPreferences } from "../../types/meetups/meetup-preferences.js";
import { meetupCatalogExplanations } from "../../types/meetups/meetup-result.js";
import type { MeetupSession } from "../../types/meetups/meetup-session.js";
import type { RoutingParticipant, TravelEstimate } from "../../types/routing/routing-provider.js";
import { ConflictError, NotFoundError } from "../../utils/errors.js";
import { UpdateMeetupPreferencesUseCase } from "./meetup-preferences.usecases.js";
import type { GetMeetupResultsUseCase } from "./meetup-result.usecases.js";

const leaseMs = 120_000;
const processingMs = 90_000;
const replayGraceMs = 2000;
const commitStatuses = new Set<Batch["status"]>(["completed", "partial"]);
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
  };
}

function view({ search, latest, inputVersion, resultCount }: DiscoverySnapshot, batch = latest) {
  return {
    searchId: search.id, sessionId: search.meetup_session_id, status: search.status.toUpperCase(), resultCount,
    inputVersion,
    preferences: discoveryConfiguration(search).preferences, createdAt: search.created_at, expiresAt: search.expires_at,
    batchSize: meetupRecommendationLimit, maxResults: meetupDiscoveryLimit,
    batch: batchView(batch, search.input_version), latestBatchId: latest.id,
  };
}

export class MeetupDiscoveryUseCases {
  private readonly workers = new Map<string, AbortController>();
  private readonly preferenceUpdates: UpdateMeetupPreferencesUseCase;

  constructor(private readonly results: GetMeetupResultsUseCase,
    private readonly repo = new MeetupDiscoveryRepository(),
    private readonly matrix = getTravelMatrixService,
    private readonly ranking = new MeetupCandidateRankingService(),
    private readonly serializer = new MeetupResultPrivacySerializer(),
    private readonly realtime = new SmartMeetupRealtimeService()) {
    this.preferenceUpdates = new UpdateMeetupPreferencesUseCase(results.flow);
  }

  async start(scope: Scope, key: string, restart = false, preferences?: MeetupPreferences) {
    const command = createHash("sha256").update(JSON.stringify([
      restart, preferences ? discoveryPreferenceKey(preferences) : null,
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
      await this.results.flow.preferences.validateCities(tx, snapshot.preferences.cityIds);
      await this.results.flow.preferences.validateCategories(tx, snapshot.preferences.categoryIds);
      const search = await tx.meetup_discovery_searches.create({ data: {
        meetup_session_id: session.id, requester_id: scope.uid, request_key: key, input_version: snapshot.session.input_version,
        configuration_fingerprint: discoveryFingerprint(snapshot.preferences),
        configuration_snapshot: saveDiscoveryConfiguration(command, snapshot.preferences), random_seed: randomUUID(),
        status: "running", expires_at: session.expires_at,
      } });
      const batch = await this.reserve(tx, search, key);
      return { response: view({ search, latest: batch, inputVersion: search.input_version, resultCount: 0 }),
        job: { search, batch }, interruptedBatchId: interrupted?.id };
    });
    if (action.interruptedBatchId) this.workers.get(action.interruptedBatchId)?.abort();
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

  async expansion(scope: Scope, id: string, batchId: string, disconnect: AbortSignal) {
    const service = getRoadNetworkExpansionService();
    const empty = { networks: [] };
    const worker = this.workers.get(batchId);
    const signal = worker ? AbortSignal.any([disconnect, worker.signal]) : disconnect;
    const read = <T>(fn: (tx: Prisma.TransactionClient, session: MeetupSession, batch: Batch) => T | Promise<T>) =>
      this.results.flow.withSession(scope.uid, scope.sessionId, async (tx, session) => {
        const search = await this.repo.current(tx, session.id, scope.uid);
        if (search?.id !== id) throw new NotFoundError("Meetup discovery search");
        const latest = await this.repo.latest(tx, id);
        if (!latest || latest.id !== batchId || search.input_version !== session.input_version ||
            session.status !== "active" || search.expires_at <= new Date()) return null;
        return fn(tx, session, latest);
      });
    const request = await read(async (tx, session, batch) => {
      const now = Date.now();
      const live = batch.status === "running" && (batch.lease_expires_at?.getTime() ?? 0) > now;
      const justCommitted = commitStatuses.has(batch.status) && batch.finished_at && now - batch.finished_at.getTime() < replayGraceMs;
      if (!service.enabled || signal.aborted || (!live && !justCommitted)) return null;
      const participants = await this.results.flow.readRoutingParticipants(tx, session, scope.uid);
      return { inputVersion: session.input_version, origins: visualizationOrigins(participants,
        scope.uid, session.session_type === "standalone") };
    });
    if (!request || signal.aborted) return empty;
    const result = await service.expand(JSON.stringify([scope.uid, scope.sessionId, request.inputVersion]),
      request.origins, signal);
    if (!result.networks.length || signal.aborted) return empty;
    const stillAuthorized = await read(async (tx, session, batch) => {
      if (signal.aborted || session.input_version !== request.inputVersion ||
          (batch.status !== "running" && !commitStatuses.has(batch.status))) return false;
      const participants = await this.results.flow.readRoutingParticipants(tx, session, scope.uid);
      const origins = visualizationOrigins(participants, scope.uid, session.session_type === "standalone");
      return JSON.stringify(origins) === JSON.stringify(request.origins);
    });
    return stillAuthorized && !signal.aborted ? result : empty;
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
      await this.emit(scope, outcome.cancelled.search, outcome.cancelled.latest, "search_cancelled");
    }
    return outcome.response;
  }

  async accumulated(scope: Scope, id: string, batchId?: string) {
    const data = await this.locked(scope, async (tx, session) => {
      const snapshot = await this.resolve(tx, session, scope.uid);
      const current = await this.load(tx, session, scope.uid, id, snapshot);
      if (current.search.status === "superseded" || current.search.status === "expired") {
        return { current, batch: current.latest, rows: [], eligible: [], refresh: [], snapshot };
      }
      const batches = await this.repo.batches(tx, {
        search_id: id, ...(batchId ? { id: batchId } : { calculation_id: { not: null } }),
      });
      if (batchId && !batches.length) throw new NotFoundError("Meetup discovery batch");
      const sequence = new Map<string, number>();
      const refresh: string[] = [];
      for (const { batch, calculation } of batches) {
        if (!calculation) continue;
        sequence.set(calculation.id, batch.sequence);
        if (!await this.results.calculations.isAvailable(tx, calculation.id)) refresh.push(...batch.place_ids);
      }
      const rows = await this.results.recommendations.listBatches(tx, [...sequence.keys()], scope.uid);
      rows.sort((a, b) => sequence.get(a.recommendation.calculation_id)! - sequence.get(b.recommendation.calculation_id)! ||
        a.recommendation.rank - b.recommendation.rank);
      const eligible = await this.results.filters.findCatalogCandidates(tx,
        rows.map(row => row.recommendation.place_id), snapshot.preferences, current.search.created_at);
      return { current, batch: batchId ? batches[0]?.batch : current.latest, rows, eligible, refresh, snapshot };
    });
    const eligible = new Map(data.eligible.map(place => [place.placeId, place]));
    const refresh = new Set(data.refresh);
    const caller = data.snapshot.participants.filter(person => person.id === scope.uid);
    let estimates: TravelEstimate[] = [];
    if (caller.length && refresh.size) {
      const destinations = data.eligible.filter(place => refresh.has(place.placeId))
        .map(place => ({ id: place.placeId, point: place.point }));
      try {
        estimates = await this.matrix().estimate(caller, destinations);
      } catch {
        logger.warn({ searchId: id }, "Meetup discovery estimates could not be refreshed");
      }
      await this.locked(scope, async (tx, session) => {
        const snapshot = await this.resolve(tx, session, scope.uid);
        const current = await this.load(tx, session, scope.uid, id, snapshot);
        if (current.search.status === "superseded" || current.search.status === "expired" ||
            snapshot.session.input_version !== data.snapshot.session.input_version) throw stale();
        const latest = await this.results.filters.findCatalogCandidates(tx,
          destinations.map(place => place.id), snapshot.preferences, current.search.created_at);
        const points = new Map(latest.map(place => [place.placeId, place.point]));
        if (destinations.some(({ id, point }) => points.get(id)?.latitude !== point.latitude ||
            points.get(id)?.longitude !== point.longitude)) throw stale();
      });
    }
    const byPlace = new Map(estimates.map(estimate => [estimate.place_id, estimate]));
    const recommendations = data.rows.flatMap(row => {
      const id = row.recommendation.place_id;
      const place = eligible.get(id);
      if (!place || !row.city) return [];
      const estimate = byPlace.get(id);
      return [this.serializer.recommendation(refresh.has(id) ? { ...row, estimates: estimate ? [estimate] : [] } : row,
        place, scope.uid, caller[0])];
    });
    return { ...view(data.current, data.batch), recommendations };
  }

  private launch(scope: Scope, search: Search, batch: Batch) {
    const worker = new AbortController();
    this.workers.set(batch.id, worker);
    const signal = AbortSignal.any([worker.signal, AbortSignal.timeout(processingMs)]);
    void this.run(scope, search, batch, signal)
      .catch(async () => {
        if (worker.signal.aborted) return;
        try {
          const failed = await this.locked(scope, async (tx, session) => {
            const current = await this.load(tx, session, scope.uid, search.id);
            if (current.latest.id !== batch.id || current.latest.status !== "running") return null;
            return this.finish(tx, current, "failed", "search_failed");
          });
          if (failed) await this.emit(scope, failed.search, failed.latest, "search_failed");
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
      return { ...snapshot, seen: seen.map(row => row.place_id) };
    });
    if (!input) return;

    const limit = Math.min(meetupRecommendationLimit, meetupDiscoveryLimit - input.seen.length);
    const pivot = meetupScanPivot(search.random_seed);
    // The pivot marks the start of the wrapped range. An actual page cursor is
    // strictly on either side of the pivot because each page contains multiple IDs.
    const cursor: MeetupScanCursor = {
      wrapped: search.scan_cursor !== null && search.scan_cursor <= pivot,
      after: search.scan_cursor === pivot ? undefined : search.scan_cursor ?? undefined,
    };
    // When opening hours use "now", keep a consistent evaluation time within the scan.
    const sample = (from: typeof cursor, needed: number, pages: number) =>
      this.results.flow.repository.transaction(tx => this.results.filters.scan(tx, input.preferences,
        input.seen, search.random_seed, from, needed, search.created_at, pages));
    let scan = await sample(cursor, limit, 1);
    const diversityTarget = input.preferences.categoryIds.length ? 0 : Math.min(3, limit);
    const categoryCount = new Set(scan.candidates.flatMap(place => place.categoryId ?? [])).size;
    if (!scan.scannedAll && (scan.candidates.length < limit || categoryCount < diversityTarget)) {
      if (!await this.stage(scope, search, batch, "expansion_started", signal)) return;
      const geometry = await prisma.$queryRaw<Array<{ cityId: string; boundary: unknown }>>`
        SELECT administrative_code AS "cityId", ST_AsGeoJSON(boundary)::jsonb AS boundary FROM governorates
        WHERE administrative_code=ANY(${input.preferences.cityIds}::text[]) AND status='verified' AND boundary IS NOT NULL
      `;
      if (geometry.length && !await this.stage(scope, search, batch, "expansion_geometry_ready", signal, {}, geometry)) return;
      const expanded = await sample({ wrapped: scan.cursor.wrapped, after: scan.cursor.after },
        Math.max(limit - scan.candidates.length, diversityTarget), 3);
      scan = { ...expanded, candidates: [...scan.candidates, ...expanded.candidates] };
    }

    const venues = this.ranking.sample(scan.candidates, input.preferences, limit);
    const destinations = venues.map(place => ({ id: place.placeId, point: place.point }));
    if (!await this.stage(scope, search, batch, "candidates_selected", signal, { candidate_count: venues.length })) return;
    let estimates: TravelEstimate[] = [];
    const participants = input.participants.filter(person => person.id === scope.uid);
    if (venues.length && participants.length) {
      const routing = participants.some(person => person.routingAuthorized && person.origin && person.profile);
      if (routing && !await this.stage(scope, search, batch, "routing_started", signal)) return;
      try {
        estimates = await this.matrix().estimate(participants, destinations, signal);
      } catch {
        signal.throwIfAborted();
        logger.warn({ searchId: search.id, batchId: batch.id }, "Meetup discovery routing was unavailable");
      }
      if (routing && !await this.stage(scope, search, batch, "routing_progress", signal, {
        routed_count: new Set(estimates.filter(row => ["REACHABLE", "UNREACHABLE", "TEMPORARILY_UNAVAILABLE",
          "ROUTING_ERROR"].includes(row.status)).map(row => row.place_id)).size,
      })) return;
    }
    signal.throwIfAborted();
    const outcome = await this.locked(scope, async (tx, session) => {
      const snapshot = await this.resolve(tx, session, scope.uid);
      const current = await this.load(tx, session, scope.uid, search.id, snapshot);
      if (!this.owns(current, batch)) return null;
      const placeIds = destinations.map(place => place.id);
      await this.results.recommendations.lockCatalogPlaces(tx, placeIds);
      const eligible = await this.results.filters.findCatalogCandidates(tx, placeIds, snapshot.preferences, search.created_at);
      const points = new Map(eligible.map(place => [place.placeId, place.point]));
      if (destinations.some(({ id, point }) => points.get(id)?.latitude !== point.latitude ||
          points.get(id)?.longitude !== point.longitude)) return this.finish(tx, current, "failed", "search_failed");

      const count = current.resultCount + placeIds.length;
      if (count > meetupDiscoveryLimit) throw stale();
      const exhausted = scan.scannedAll && scan.candidates.length <= limit;
      const status = count >= meetupDiscoveryLimit ? "limit_reached" : exhausted ? "exhausted" :
        placeIds.length < limit ? "partial" : "completed";
      const stage = status === "limit_reached" ? "search_limit_reached" :
        status === "exhausted" ? "search_exhausted" : "search_completed";
      if (placeIds.length) {
        const recommendations = await this.publish(tx, snapshot, batch, placeIds, estimates);
        await this.repo.discover(tx, search.id, batch.id, current.resultCount, recommendations);
      }
      // Keep the start cursor when the sample contains candidates with no slot yet.
      const next = scan.candidates.length <= limit ? scan.cursor : cursor;
      return this.finish(tx, { ...current, resultCount: count }, status, stage, {
        scan_cursor: next.after ?? (next.wrapped ? pivot : null),
      });
    });
    if (!outcome) return;
    if (outcome.latest.place_ids.length) await this.emit(scope, outcome.search, outcome.latest, "batch_results_ready");
    const finalStage = discoveryStages.find(stage => stage === outcome.latest.stage);
    if (finalStage) await this.emit(scope, outcome.search, outcome.latest, finalStage);
  }

  private async publish(tx: Prisma.TransactionClient, snapshot: Snapshot, batch: Batch,
    placeIds: string[], estimates: TravelEstimate[]) {
    const { session, preferences, readiness } = snapshot;
    if (!readiness || !session.input_fingerprint) throw stale();
    const attempt = await this.results.calculations.nextAttempt(tx, session.id, session.input_version);
    const expires = new Date(Math.min(session.expires_at.getTime(), Date.now() + 30 * 60 * 1000));
    const record = await this.results.calculations.create(tx, session.id, session.input_version, session.input_fingerprint,
      attempt, readiness, expires, batch.id);
    const explanationCodes = meetupCatalogExplanations(preferences);
    const { recommendations, allVenuesRouted, routingGraphVersion } = await this.results.recommendations.create(tx, record, placeIds.map(placeId => ({
      placeId, explanationCodes, estimates: estimates.filter(estimate => estimate.participant_id === snapshot.uid &&
        estimate.place_id === placeId),
    })));
    await tx.meetup_calculations.update({ where: { id: record.id }, data: {
      status: !allVenuesRouted ? "routing_unavailable" : readiness.status === "PARTIAL" ? "partial" : "ready",
      completed_at: new Date(), candidate_count: placeIds.length, routing_graph_version: routingGraphVersion,
    } });
    await tx.meetup_discovery_batches.update({ where: { id: batch.id }, data: { calculation_id: record.id } });
    return recommendations;
  }

  private async stage(scope: Scope, search: Search, batch: Batch, stage: DiscoveryStage, signal: AbortSignal,
    details: { candidate_count?: number; routed_count?: number } = {}, geometry?: DiscoveryEvent["geometry"]) {
    signal.throwIfAborted();
    const updated = await this.locked(scope, async (tx, session) => {
      const current = await this.load(tx, session, scope.uid, search.id);
      if (!this.owns(current, batch)) return null;
      const updated = await tx.meetup_discovery_batches.update({ where: { id: batch.id }, data: { stage, ...details } });
      return { ...updated, place_ids: current.latest.place_ids };
    });
    if (updated) await this.emit(scope, search, updated, stage, geometry);
    return Boolean(updated);
  }

  private async emit(scope: Scope, search: Search, batch: Batch, stage: DiscoveryStage, geometry?: DiscoveryEvent["geometry"]) {
    const io = getChatIo();
    if (!io) return;
    try {
      await this.realtime.deliverDiscovery(io, scope.uid, {
        sessionId: scope.sessionId, searchId: search.id, batchId: batch.id, stage,
        inputVersion: search.input_version, candidateCount: batch.candidate_count, routedCount: batch.routed_count,
        ...(geometry && { geometry }),
      });
    } catch {
      logger.warn({ searchId: search.id, batchId: batch.id }, "Meetup discovery realtime event was unavailable");
    }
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
        search.configuration_fingerprint !== discoveryFingerprint(snapshot.preferences)) return this.supersede(tx, current);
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
    const row = await tx.meetup_discovery_batches.create({ data: {
      search_id: search.id, request_key: key, sequence: (previous?.sequence ?? 0) + 1,
      previous_batch_id: previous?.id, status: "running",
      stage: "search_started", lease_token: randomUUID(), lease_expires_at: new Date(Date.now() + leaseMs),
    } });
    return { ...row, place_ids: [] };
  }

  private async finish(tx: Prisma.TransactionClient, current: DiscoverySnapshot,
    status: "completed" | "partial" | "exhausted" | "limit_reached" | "cancelled" | "failed",
    stage: DiscoveryStage, searchData: Prisma.meetup_discovery_searchesUpdateInput = {}) {
    const batchStatus = status === "exhausted" || status === "limit_reached" ? "completed" : status;
    const batch = await this.repo.finish(tx, current.latest, batchStatus, stage);
    const search = await tx.meetup_discovery_searches.update({
      where: { id: current.search.id }, data: { ...searchData, status },
    });
    return { ...current, search, latest: batch };
  }

  private owns({ latest }: DiscoverySnapshot, expected: Batch) {
    return latest.id === expected.id && latest.status === "running" && latest.lease_token === expected.lease_token &&
      (latest.lease_expires_at?.getTime() ?? 0) > Date.now();
  }

  private keyConflict() {
    return new ConflictError("This idempotency key was used with different inputs", "meetup_search_key_conflict");
  }
}
