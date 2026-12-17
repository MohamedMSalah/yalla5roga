import { spawn } from "node:child_process";
import { randomUUID } from "node:crypto";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { performance } from "node:perf_hooks";
import { setTimeout } from "node:timers/promises";
import { Prisma, type place_sync_runs } from "@prisma/client";
import { z } from "zod";
import { prisma } from "../../config/database.js";
import { ConflictError } from "../../utils/errors.js";
import { resolveEgyptScope, type EnrichmentSource, type ImportMode, type PrimarySource } from "../../cli/places-sync-options.js";
import { normalizeSource, RecordRejected } from "./import-normalization.js";
import { commitObservation, DryRunCatalog, emptyCounters, rejectedObservation, stageRejections, validatedObservation,
  type ObservationDecision, type SourceObservation } from "./import-store.js";
import { createPlaceEnrichment, supplementPlaceObservation, writePlaceEnrichment } from "./place-enrichment.js";
import { notifyCatalogChanged } from "./catalog-notifications.js";
import { readSourceArtifact, type ArtifactEnvelope } from "./source-artifact.js";
import { syncGeography, verifyArtifactGeometries } from "./sync-geography.js";

const ROOT = fileURLToPath(new URL("../../../", import.meta.url));
const LOCK_KEY = "catalog";
const runProgressSchema = z.object({
  last_line: z.number().int().nonnegative().default(0),
  duplicates: z.number().int().nonnegative().default(0),
});

export type SyncOptions = {
  source?: PrimarySource; city?: "cairo" | "giza" | "alexandria"; governorates?: readonly string[];
  dryRun?: boolean; limit?: number; manifest?: string; reuse?: boolean; resume?: string;
  batchSize?: number; signal?: AbortSignal; mode?: ImportMode; enrich?: readonly EnrichmentSource[]; photos?: boolean;
};
export type MultiSourceOptions = Omit<SyncOptions, "source" | "manifest"> & {
  sources: readonly PrimarySource[]; allSources?: boolean; manifests?: Partial<Record<PrimarySource, string>>;
};

export async function verifyPlacesTarget() {
  const [target] = await prisma.$queryRaw<Array<{
    database: string; role: string; schema: string; project: string | null; branch: string | null; v2: boolean; loopback: boolean;
  }>>`SELECT current_database() AS database,current_user AS role,current_schema() AS schema,
    current_setting('neon.project_id',true) AS project,current_setting('neon.branch_id',true) AS branch,
    to_regclass('public.catalog_state') IS NOT NULL AND to_regclass('public.place_sources') IS NOT NULL
      AND to_regclass('public.place_import_candidates') IS NOT NULL AS v2,
    coalesce(inet_server_addr() <<= inet '127.0.0.0/8' OR inet_server_addr()=inet '::1',false) AS loopback`;
  if (!target?.v2 || target.schema !== "public") throw new Error("The catalog target must have Database V2 public schema");
  const config = process.env.PLACES_EXPECTED_TARGET;
  if (target.loopback && /^yalla_test[a-z0-9_]*$/.test(target.database) && process.env.NODE_ENV === "test") return target;
  if (!config) throw new Error("Set PLACES_EXPECTED_TARGET to the reviewed Database V2 target");
  const expected = z.object({ project: z.string().nullable(), branch: z.string().nullable(), database: z.string(),
    schema: z.literal("public"), role: z.string().optional() }).parse(JSON.parse(config));
  if (expected.database !== target.database || expected.schema !== target.schema || expected.project !== target.project ||
       expected.branch !== target.branch || (expected.role && expected.role !== target.role) ||
       (!target.loopback && (!expected.project || !expected.branch))) {
    throw new Error("Catalog Database V2 target mismatch");
  }
  return target;
}

export function catalogSyncRun(row: place_sync_runs) {
  const progress = runProgressSchema.safeParse(row.error_summary);
  const error = z.object({ errors: z.array(z.string()).optional() }).safeParse(row.error_summary);
  const status = row.dry_run ? "dry_run" : row.status === "completed" ? "success" :
    row.status === "cancelled" ? "interrupted" : row.status === "queued" ? "running" : row.status;
  return {
    id: row.id, source: row.source_id, status, dry_run: row.dry_run, complete: row.coverage_complete,
    started_at: row.started_at ?? row.created_at, completed_at: row.completed_at,
    imported_count: row.imported_count, updated_count: row.updated_count, skipped_count: row.skipped_count,
    closed_count: row.closed_count, failed_count: row.failed_count, processed_count: row.processed_count,
    coverage: row.coverage, progress: progress.success ? progress.data : {},
    error_details: error.success ? error.data.errors ?? [] : [],
  };
}

export async function syncStatus(source: PrimarySource = "overture") {
  const [lastSuccessful, lastRun, lease] = await Promise.all([
    prisma.place_sync_runs.findFirst({ where: { source_id: source, status: "completed", coverage_complete: true, dry_run: false },
      orderBy: [{ completed_at: "desc" }, { id: "asc" }] }),
    prisma.place_sync_runs.findFirst({ where: { source_id: source }, orderBy: [{ created_at: "desc" }, { id: "asc" }] }),
    prisma.place_sync_locks.findUnique({ where: { lock_key: LOCK_KEY } }),
  ]);
  return { source, last_successful_sync_at: lastSuccessful?.completed_at ?? null,
    automatic_sync_enabled: process.env.PLACES_SCHEDULER_ENABLED === "true",
    running: Boolean(lease && lease.expires_at.getTime() > Date.now()), last_run: lastRun ? catalogSyncRun(lastRun) : null };
}

async function acquire(source: PrimarySource, codes: string[], options: MultiSourceOptions) {
  const manifest = options.manifests?.[source];
  if (manifest) return resolve(manifest);
  const python = process.env.PLACES_PYTHON?.trim() ||
    resolve(ROOT, process.platform === "win32" ? ".places-data/venv/Scripts/python.exe" : ".places-data/venv/bin/python");
  const child = spawn(python, [resolve(ROOT, "scripts/places_sources.py"), "--source", source,
    "--governorates", codes.join(","), ...(options.reuse ? ["--reuse"] : [])],
    { cwd: ROOT, stdio: ["ignore", "pipe", "inherit"], signal: options.signal });
  let result = "";
  child.stdout.on("data", chunk => { result = (result + chunk).slice(-16000); });
  const code = await new Promise<number | null>((done, reject) => { child.once("error", reject); child.once("close", done); });
  if (code !== 0) throw new Error(`Official ${source} acquisition failed (${code})`);
  const path = result.trim().split(/\r?\n/).at(-1);
  if (!path) throw new Error("Source acquisition returned no manifest");
  return resolve(ROOT, path);
}

async function assertLease(tx: Prisma.TransactionClient, token: string) {
  const [lease] = await tx.$queryRaw<{ token: string; valid: boolean }[]>`
    SELECT token,expires_at>clock_timestamp() AS valid FROM place_sync_locks WHERE lock_key=${LOCK_KEY} FOR UPDATE`;
  if (!lease?.valid || lease.token !== token) throw new Error("Catalog import lease was lost");
}

export async function withLease<T>(dryRun: boolean, signal: AbortSignal | undefined,
  work: (token: string, check: () => void) => Promise<T>) {
  const token = randomUUID();
  let lost = false;
  const check = () => { signal?.throwIfAborted(); if (lost) throw new Error("Catalog import lease was lost"); };
  check();
  if (dryRun) return work(token, check);
  const acquired = await prisma.$executeRaw`INSERT INTO place_sync_locks(lock_key,token,expires_at)
    VALUES (${LOCK_KEY},${token}::uuid,clock_timestamp()+interval '10 minutes')
    ON CONFLICT(lock_key) DO UPDATE SET token=EXCLUDED.token,expires_at=EXCLUDED.expires_at
    WHERE place_sync_locks.expires_at<clock_timestamp()`;
  if (!acquired) throw new ConflictError("A places synchronization is already running");
  const heartbeat = setInterval(() => {
    void prisma.$executeRaw`UPDATE place_sync_locks SET expires_at=clock_timestamp()+interval '10 minutes'
      WHERE lock_key=${LOCK_KEY} AND token=${token}::uuid AND expires_at>clock_timestamp()`
      .then(count => { if (!count) lost = true; }).catch(() => { lost = true; });
  }, 60000);
  heartbeat.unref();
  try { return await work(token, check); }
  finally {
    clearInterval(heartbeat);
    await prisma.place_sync_locks.deleteMany({ where: { lock_key: LOCK_KEY, token } });
  }
}

type Enrichment = ReturnType<typeof createPlaceEnrichment>;
type EnrichedObservation = Awaited<ReturnType<Enrichment["prepare"]>>[number];

type Settings = {
  options: MultiSourceOptions; codes: string[]; countryId: string; batchSize: number;
  minConfidence: number; maxDistance: number; geography: Awaited<ReturnType<typeof syncGeography>>;
  catalog?: DryRunCatalog; enrichment?: Enrichment; token: string; check: () => void;
  canonical: Map<string, { governorate: string; area?: string; category?: string; brand?: string }>;
};

type Candidates = { line: number; envelope: ArtifactEnvelope; observation?: SourceObservation; issue?: string;
  enriched?: EnrichedObservation; governorateId?: string };

async function synchronizeSource(source: PrimarySource, settings: Settings) {
  const start = performance.now();
  const { options, codes, countryId, geography, token, check } = settings;
  const artifact = await readSourceArtifact(await acquire(source, codes, options), source, codes);
  const { manifest, boundary } = artifact;
  await verifyArtifactGeometries(prisma, boundary);
  await artifact.verifyRecords(options.signal);
  const validated = performance.now();
  check();
  const coverage = {
    source, country: "EG", governorates: [...codes].sort(), release: manifest.release, sha256: manifest.sha256,
    boundary_sha256: manifest.boundary_sha256, boundary_version: manifest.boundary_version, records: manifest.records,
    limit: options.limit ?? null, schema_version: manifest.schema_version, mode: options.mode ?? "incremental",
    dataset: manifest.dataset, fetched_at: manifest.fetched_at, generated_at: manifest.generated_at,
    license: manifest.license, attribution: manifest.attribution, producer_version: manifest.producer_version,
    photos: options.photos ?? false, enrich: [...(options.enrich ?? [])].sort(),
  } satisfies Prisma.InputJsonObject;
  const reportArtifact = { artifact_bytes: artifact.bytes, acquisition_and_validation_ms: Math.round(validated - start),
    extraction: manifest.extraction_parameters };
  if (!options.dryRun && !options.resume && !options.limit && !settings.enrichment && options.mode !== "full") {
    const processed = await prisma.place_sync_runs.findFirst({ where: { source_id: source, country_id: countryId,
      source_release: manifest.release, dry_run: false, status: "completed", coverage_complete: true,
      AND: [{ coverage: { path: ["sha256"], equals: manifest.sha256 } },
        { coverage: { path: ["boundary_sha256"], equals: manifest.boundary_sha256 } },
        { coverage: { path: ["governorates"], equals: coverage.governorates } }],
    }, orderBy: { completed_at: "desc" }, select: { id: true } });
    if (processed) return { run_id: processed.id, status: "success", source, complete: true, coverage,
      ...emptyCounters(), diagnostics: { identical_snapshot_reused: 1 }, outcomes: {}, dimensions: {}, canonical_candidates: 0,
      committed_places: 0, image_places: 0, committed_images: 0, ...reportArtifact,
      processing_ms: Math.round(performance.now() - validated), classification_ms: 0, enrichment_ms: 0, database_ms: 0,
      rss_bytes: processMemory().rss };
  }

  let run: { id: string; countryId: string; source: PrimarySource; release: string } | null = null;
  let counters = emptyCounters();
  let checkpoint = 0;
  if (!options.dryRun) {
    const opened = await prisma.$transaction(async tx => {
      await assertLease(tx, token);
      if (options.resume) {
        const previous = await tx.place_sync_runs.findUniqueOrThrow({ where: { id: options.resume } });
        const expected = previous.coverage;
        if (!expected || typeof expected !== "object" || Array.isArray(expected) ||
          previous.source_id !== source || previous.country_id !== countryId ||
          !["failed", "cancelled", "partial", "running"].includes(previous.status) ||
          !Object.entries(coverage).every(([key, value]) => {
            const old = expected[key];
            return key === "records" ? Object.entries(manifest.records).every(([code, count]) =>
              old && typeof old === "object" && !Array.isArray(old) && old[code] === count) :
              Array.isArray(value) ? Array.isArray(old) && value.length === old.length && value.every((item, i) => old[i] === item) : old === value;
          })) throw new Error("Resume requires the exact original artifact, scope and execution options");
        const progress = runProgressSchema.parse(previous.error_summary ?? {});
        checkpoint = progress.last_line;
        counters = { processed: previous.processed_count, inserted: previous.imported_count, updated: previous.updated_count,
          skipped: previous.skipped_count, failed: previous.failed_count, duplicates: progress.duplicates, closed: previous.closed_count };
        return tx.place_sync_runs.update({ where: { id: previous.id },
          data: { status: "running", completed_at: null, coverage_complete: false } });
      }
      await tx.place_sync_runs.updateMany({ where: { country_id: countryId, status: "running" },
        data: { status: "cancelled", completed_at: new Date(), coverage_complete: false } });
      const fresh = await tx.place_sync_runs.create({ data: { source_id: source, country_id: countryId,
        source_release: manifest.release, status: "running", started_at: new Date(), coverage } });
      await tx.place_sync_regions.createMany({ data: [...geography.verified.values()].map(governorate_id => ({
        run_id: fresh.id, governorate_id, status: "running",
      })) });
      return fresh;
    });
    run = { id: opened.id, countryId, source, release: manifest.release };
  }

  const seen = new Set<string>();
  const diagnostics: Record<string, number> = {};
  const dimensions = { governorate: {} as Record<string, Record<string, number>>, area: {} as Record<string, number>,
    category: {} as Record<string, number>, brand: {} as Record<string, number>, image_source: {} as Record<string, number>,
    image_license: {} as Record<string, number> };
  const outcomes: Record<string, number> = {};
  const sourceCanonical = new Set<string>();
  const imageCandidates = new Set<string>();
  let committedImages = 0;
  let classificationMs = 0, enrichmentMs = 0, databaseMs = 0;
  const increment = (record: Record<string, number>, name: string, count = 1) => { record[name] = (record[name] ?? 0) + count; };

  async function process(entries: Candidates[], retries = 0) {
    check();
    const transactionStart = performance.now();
    const next = { ...counters };
    const lastLine = entries.at(-1)!.line;
    const added = new Set<string>();
    const byRegion = new Map<string, number>();
    const simulation = settings.catalog?.beginBatch();
    const decisions: Array<{ entry: Candidates; decision?: ObservationDecision; code?: string; images?: number }> = [];
    try {
      await prisma.$transaction(async tx => {
        if (run) await assertLease(tx, token);
        else await tx.$executeRaw`SET TRANSACTION READ ONLY`;
        const rejectedRows: Parameters<typeof stageRejections>[2] = [];
        const warnings: Prisma.place_sync_logsCreateManyInput[] = [];
        for (const entry of entries) {
          check();
          next.processed++;
          const { observation, governorateId, envelope } = entry;
          if (governorateId) byRegion.set(governorateId, (byRegion.get(governorateId) ?? 0) + 1);
          if (!observation || !governorateId) {
            const code = entry.issue ?? "unverified_governorate_boundary";
            next.skipped++;
            decisions.push({ entry, code });
            if (run) {
              const rejected = rejectedObservation(source, envelope);
              if (rejected && governorateId) rejectedRows.push({ record: rejected, reason: code });
              warnings.push({ run_id: run.id, level: "warning", code,
                external_id: rejected?.external_id, details: { line: entry.line } });
            }
            continue;
          }
          const identity = `${observation.place.source_type}:${observation.place.source_id}`;
          if (seen.has(identity) || added.has(identity)) {
            next.skipped++;
            next.duplicates++;
            decisions.push({ entry, code: "duplicate_source_record" });
            continue;
          }
          added.add(identity);
          if (run && rejectedRows.length) await stageRejections(tx, run, rejectedRows.splice(0));
          const decision = await commitObservation(tx, observation, { run, countryId, governorateId,
            maxDistance: settings.maxDistance, counters: next, simulation });
          const images = run && decision?.published && decision.placeId && entry.enriched &&
            (entry.enriched.images.length || entry.enriched.withdrawals?.length) ?
            await writePlaceEnrichment(tx, decision.placeId, entry.enriched.images, entry.enriched.withdrawals) : 0;
          decisions.push({ entry, decision, images });
        }
        if (!run) return;
        await stageRejections(tx, run, rejectedRows);
        if (warnings.length) await tx.place_sync_logs.createMany({ data: warnings });
        for (const [governorate_id, count] of byRegion) {
          await tx.place_sync_regions.update({ where: { run_id_governorate_id: { run_id: run.id, governorate_id } },
            data: { processed_count: { increment: count }, status: "running" } });
        }
        await tx.place_sync_runs.update({ where: { id: run.id }, data: {
          processed_count: next.processed, imported_count: next.inserted, updated_count: next.updated,
          skipped_count: next.skipped, failed_count: next.failed, closed_count: next.closed,
          error_summary: { last_line: lastLine, duplicates: next.duplicates },
        } });
        if (next.inserted !== counters.inserted || next.updated !== counters.updated || decisions.some(row => row.images)) {
          await notifyCatalogChanged(tx);
        }
      }, { timeout: 120000, maxWait: 10000 });
    } catch (error) {
      if (error instanceof Prisma.PrismaClientKnownRequestError && ["P2024", "P2034"].includes(error.code) && retries < 2) {
        check();
        increment(diagnostics, "database_batch_retry");
        await setTimeout(250 * 2 ** retries, undefined, { signal: options.signal });
        await process(entries, retries + 1);
        return;
      }
      if (!run || options.signal?.aborted || !/P200[023]|P2010.*235[0-9]{2}/i.test(String(error))) throw error;
      if (entries.length > 1) {
        const middle = Math.ceil(entries.length / 2);
        await process(entries.slice(0, middle));
        await process(entries.slice(middle));
        return;
      }
      const id = run.id;
      await prisma.$transaction(async tx => {
        await assertLease(tx, token);
        await tx.place_sync_logs.create({ data: { run_id: id, level: "error", code: "record_write_failed", details: { line: lastLine } } });
        await tx.place_sync_runs.update({ where: { id }, data: { processed_count: { increment: 1 }, failed_count: { increment: 1 },
          error_summary: { last_line: lastLine, duplicates: counters.duplicates } } });
      });
      counters.processed++;
      counters.failed++;
      checkpoint = lastLine;
      increment(diagnostics, "record_write_failed");
      return;
    }
    databaseMs += performance.now() - transactionStart;
    simulation?.commit();
    for (const id of added) seen.add(id);
    for (const { entry, decision, code, images } of decisions) {
      const governorate = dimensions.governorate[entry.envelope.region] ??= {};
      increment(governorate, "processed");
      if (code || decision?.reason) increment(diagnostics, code ?? decision!.reason!);
      increment(outcomes, decision?.outcome ?? "withheld");
      increment(governorate, decision?.outcome ?? "withheld");
      if (decision?.match) increment(outcomes, decision.match);
      if (decision?.areaId) increment(dimensions.area, decision.areaId);
      if (decision?.brandId) increment(dimensions.brand, decision.brandId);
      if (entry.observation) increment(dimensions.category, entry.observation.place.category_id);
      if (decision?.published && decision.placeId) {
        sourceCanonical.add(decision.placeId);
        if (!settings.canonical.has(decision.placeId)) settings.canonical.set(decision.placeId, {
          governorate: entry.envelope.region, area: decision.areaId, category: entry.observation?.place.category_id, brand: decision.brandId,
        });
        if (entry.enriched?.images.length) imageCandidates.add(decision.placeId);
        committedImages += images ?? 0;
        for (const image of entry.enriched?.images ?? []) {
          increment(dimensions.image_source, image.provider);
          increment(dimensions.image_license, image.license);
        }
      }
      for (const [key, value] of Object.entries(entry.enriched?.diagnostics ?? {})) increment(diagnostics, key, value);
    }
    counters = next;
    checkpoint = lastLine;
  }

  async function prepare(entries: Candidates[]) {
    if (!settings.enrichment) return;
    const start = performance.now();
    const eligible = entries.filter((entry): entry is Candidates & { observation: SourceObservation } => Boolean(entry.observation));
    const enriched = await settings.enrichment.prepare(eligible.map(entry => entry.observation));
    for (const [index, result] of enriched.entries()) {
      const entry = eligible[index]!;
      entry.enriched = result;
      entry.observation = supplementPlaceObservation(entry.observation, result);
    }
    enrichmentMs += performance.now() - start;
  }

  try {
    let pending: Candidates[] = [];
    for await (const { line, envelope } of artifact.records(options.signal)) {
      if (options.limit && line > options.limit) break;
      if (line <= checkpoint) {
        if (geography.verified.has(envelope.region)) try {
          const previous = validatedObservation(normalizeSource(source, envelope, boundary, settings.minConfidence));
          seen.add(`${previous.place.source_type}:${previous.place.source_id}`);
        } catch { /* Untrusted observations are never used to skip a later valid identity. */ }
        continue;
      }
      const start = performance.now();
      const governorateId = geography.verified.get(envelope.region);
      const entry: Candidates = { line, envelope, governorateId };
      if (governorateId) try {
        entry.observation = validatedObservation(normalizeSource(source, envelope, boundary, settings.minConfidence));
        delete entry.observation.raw.enrichment;
      } catch (error) { entry.issue = error instanceof RecordRejected ? error.code : "invalid_source_record"; }
      classificationMs += performance.now() - start;
      pending.push(entry);
      if (pending.length >= settings.batchSize) { await prepare(pending); await process(pending); pending = []; }
    }
    if (pending.length) { await prepare(pending); await process(pending); }
    check();
    const complete = !options.limit && counters.failed === 0 && geography.verified.size === codes.length;
    if (run) {
      const id = run.id;
      await prisma.$transaction(async tx => {
        await assertLease(tx, token);
        await tx.place_sync_regions.updateMany({ where: { run_id: id },
          data: { status: complete ? "completed" : "partial", completed_at: new Date() } });
        await tx.place_sync_runs.update({ where: { id },
          data: { status: complete ? "completed" : "partial", coverage_complete: complete, completed_at: new Date() } });
      });
    }
    return { run_id: run?.id, status: options.dryRun ? "dry_run" : complete ? "success" : "partial", source,
      complete, coverage, ...counters, diagnostics, outcomes, dimensions, canonical_candidates: sourceCanonical.size,
      committed_places: options.dryRun ? 0 : counters.inserted,
      image_places: imageCandidates.size, committed_images: committedImages,
      ...reportArtifact,
      processing_ms: Math.round(performance.now() - validated), classification_ms: Math.round(classificationMs),
      enrichment_ms: Math.round(enrichmentMs), database_ms: Math.round(databaseMs), rss_bytes: processMemory().rss };
  } catch (error) {
    if (run) {
      const id = run.id;
      await prisma.$transaction(async tx => {
        await assertLease(tx, token);
        await tx.place_sync_runs.update({ where: { id }, data: { status: options.signal?.aborted ? "cancelled" : "failed",
          completed_at: new Date(), coverage_complete: false, error_summary: { last_line: checkpoint,
            duplicates: counters.duplicates, errors: [error instanceof Error ? error.message.slice(0, 500) : "Import failed"] } } });
      }).catch(() => undefined);
    }
    throw error;
  }
}

const processMemory = () => process.memoryUsage();

async function runSources(options: MultiSourceOptions, failFast: boolean) {
  const batchSize = options.batchSize ?? Number(process.env.PLACES_BATCH_SIZE?.trim() || 200);
  const minConfidence = Number(process.env.PLACES_MIN_CONFIDENCE?.trim() || .7);
  const maxDistance = Number(process.env.PLACES_DUPLICATE_DISTANCE_METERS?.trim() || 60);
  const sources = [...new Set(options.sources)];
  const codes = resolveEgyptScope(options.governorates ?? (options.city ? [options.city] : undefined));
  if (!sources.length || sources.some(source => source !== "overture" && source !== "osm") ||
    (options.city && options.governorates) || (options.mode && options.mode !== "incremental" && options.mode !== "full") ||
    !Number.isInteger(batchSize) || batchSize < 1 || batchSize > 1000 ||
    (options.limit !== undefined && (!Number.isSafeInteger(options.limit) || options.limit < 1)) ||
    !Number.isFinite(minConfidence) || minConfidence < 0 || minConfidence > 1 ||
    !Number.isFinite(maxDistance) || maxDistance < 1 || maxDistance > 200 ||
    (options.resume && (options.dryRun || sources.length !== 1))) throw new Error("Invalid catalog import configuration");
  await verifyPlacesTarget();
  const country = await prisma.countries.findUniqueOrThrow({ where: { iso2: "EG", is_active: true }, select: { id: true } });
  const active = new Set((await prisma.data_sources.findMany({ where: { id: { in: sources }, is_active: true },
    select: { id: true } })).map(row => row.id));
  const selected = options.allSources ? sources.filter(source => active.has(source)) : sources;
  if (!selected.length) throw new Error("No requested primary import sources are enabled");
  return withLease(options.dryRun ?? false, options.signal, async (token, check) => {
    const geography = await syncGeography(prisma, country.id, codes);
    const canonical: Settings["canonical"] = new Map();
    const settings: Settings = { options, codes, countryId: country.id, batchSize, minConfidence, maxDistance, geography, token, check,
      canonical, catalog: options.dryRun ? new DryRunCatalog() : undefined,
      enrichment: options.photos || options.enrich?.length ? createPlaceEnrichment({
        photos: options.photos ?? false, enrich: options.enrich ?? [], signal: options.signal,
      }) : undefined };
    const results = [];
    const failures: { source: PrimarySource; error: string }[] = [];
    for (const source of selected) {
      check();
      try {
        if (!active.has(source)) throw new Error(`Import source is unavailable: ${source}`);
        results.push(await synchronizeSource(source, settings));
      }
      catch (error) {
        check();
        if (failFast) throw error;
        failures.push({ source, error: error instanceof Error ? error.message : "Import failed" });
      }
    }
    const canonicalDimensions: Record<"governorate" | "area" | "category" | "brand", Record<string, number>> = {
      governorate: {}, area: {}, category: {}, brand: {},
    };
    for (const venue of canonical.values()) for (const key of ["governorate", "area", "category", "brand"] as const) {
      const value = venue[key];
      if (value) canonicalDimensions[key][value] = (canonicalDimensions[key][value] ?? 0) + 1;
    }
    return { country: "EG", governorates: codes, dry_run: options.dryRun ?? false, providers: selected,
      complete: failures.length === 0 && results.every(result => result.complete),
      geographic_coverage: geography.report, sources: results, failures, canonical_candidates: canonical.size,
      canonical_dimensions: canonicalDimensions,
      enrichment: settings.enrichment?.metrics() };
  });
}

export const synchronizePlaceSources = (options: MultiSourceOptions) => runSources(options, false);

export async function synchronizePlaces(options: SyncOptions = {}) {
  const source = options.source ?? "overture";
  const result = await runSources({ ...options, sources: [source], manifests: { [source]: options.manifest } }, true);
  return result.sources[0]!;
}
