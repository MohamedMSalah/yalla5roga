import { logger } from "../../monitoring/logger.js";
import { randomUUID, createHash } from "node:crypto";
import { createReadStream, readFileSync } from "node:fs";
import { dirname, isAbsolute, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { createInterface } from "node:readline";
import { spawn } from "node:child_process";
import { z } from "zod";
import type { Prisma, place_sync_runs } from "@prisma/client";
import { prisma } from "../../config/database.js";
import { ConflictError } from "../../utils/errors.js";
import { normalizeSource, RecordRejected } from "./import-normalization.js";
import { commitObservation, emptyCounters, rejectedObservation, stageRejected, validatedObservation, type Counters } from "./import-store.js";
import { notifyCatalogChanged } from "./catalog-notifications.js";

const ROOT = fileURLToPath(new URL("../../../", import.meta.url));
const LOCK_KEY = "catalog";
const sourceSchema = z.enum(["overture","osm"]);
const scopeSchema = z.enum(["cairo","giza","all"]);
const regionSchema = z.enum(["EG-C","EG-GZ"]);
const manifestSchema = z.object({
  source: sourceSchema, city: scopeSchema, complete: z.literal(true),
  path: z.string(), boundary_path: z.string(), release: z.string().max(160), fetched_at: z.string(),
  sha256: z.string().regex(/^[0-9a-f]{64}$/), boundary_sha256: z.string().regex(/^[0-9a-f]{64}$/),
  records: z.partialRecord(regionSchema, z.number().int().nonnegative()),
});
const runProgressSchema = z.object({
  last_line: z.number().int().nonnegative().default(0),
  duplicates: z.number().int().nonnegative().default(0),
});
type Source = z.infer<typeof sourceSchema>;

export type SyncOptions = {
  source?: Source; city?: "cairo" | "giza"; dryRun?: boolean; limit?: number;
  manifest?: string; reuse?: boolean; resume?: string; batchSize?: number; signal?: AbortSignal;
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
  if (!config && target.loopback && /^yalla_test[a-z0-9_]*$/.test(target.database) && process.env.NODE_ENV === "test") return target;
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
  const status = row.dry_run ? "dry_run" :
    row.status === "completed" ? "success" :
    row.status === "cancelled" ? "interrupted" :
    row.status === "queued" ? "running" : row.status;
  return {
    id: row.id, source: row.source_id, status, dry_run: row.dry_run, complete: row.coverage_complete,
    started_at: row.started_at ?? row.created_at, completed_at: row.completed_at,
    imported_count: row.imported_count, updated_count: row.updated_count, skipped_count: row.skipped_count,
    closed_count: row.closed_count, failed_count: row.failed_count, processed_count: row.processed_count,
    coverage: row.coverage, progress: progress.success ? progress.data : {},
    error_details: error.success ? error.data.errors ?? [] : [],
  };
}

export async function syncStatus(source: Source = "overture") {
  const [lastSuccessful,lastRun,lease] = await Promise.all([
    prisma.place_sync_runs.findFirst({
      where: { source_id: source, status: "completed", coverage_complete: true, dry_run: false,
        coverage: { path: ["city"], equals: "all" } },
      orderBy: [{completed_at:"desc"},{id:"asc"}],
    }),
    prisma.place_sync_runs.findFirst({ where: { source_id: source }, orderBy: [{created_at:"desc"},{id:"asc"}] }),
    prisma.place_sync_locks.findUnique({ where: { lock_key: LOCK_KEY } }),
  ]);
  return { source, last_successful_sync_at: lastSuccessful?.completed_at ?? null, automatic_sync_enabled: false,
    running: Boolean(lease && lease.expires_at.getTime() > Date.now()), last_run: lastRun ? catalogSyncRun(lastRun) : null };
}

async function sha256(path: string) {
  const hash = createHash("sha256");
  for await (const chunk of createReadStream(path)) hash.update(chunk);
  return hash.digest("hex");
}

async function acquire(options: SyncOptions) {
  if (options.manifest) return resolve(options.manifest);
  const python = process.env.PLACES_PYTHON?.trim() ||
    resolve(ROOT, process.platform === "win32" ? ".places-data/venv/Scripts/python.exe" : ".places-data/venv/bin/python");
  const child = spawn(python, [resolve(ROOT, "scripts/places_sources.py"), "--source", options.source ?? "overture",
    "--city", options.city ?? "all", ...(options.reuse ? ["--reuse"] : [])],
    { cwd: ROOT, stdio: ["ignore", "pipe", "inherit"], signal: options.signal });
  let result = "";
  child.stdout.on("data", chunk => { result = (result + chunk).slice(-16000); });
  const code = await new Promise<number | null>((done,reject) => { child.once("error",reject); child.once("exit",done); });
  if (code !== 0) throw new Error(`Official source acquisition failed (${code})`);
  const path = result.trim().split(/\r?\n/).at(-1);
  if (!path) throw new Error("Source acquisition returned no manifest");
  return resolve(ROOT,path);
}

async function assertLease(tx: Prisma.TransactionClient, token: string) {
  const [lease] = await tx.$queryRaw<{ token: string; valid: boolean }[]>`
    SELECT token,expires_at>now() AS valid FROM place_sync_locks WHERE lock_key=${LOCK_KEY} FOR UPDATE`;
  if (!lease?.valid || lease.token !== token) throw new Error("Catalog import lease was lost");
}

async function markAbsences(tx: Prisma.TransactionClient, context: {
  runId: string; source: Source; countryId: string; release: string; regions: string[]; threshold: number;
}) {
  const run = await tx.place_sync_runs.findUniqueOrThrow({ where: { id: context.runId }, select: { started_at: true } });
  if (!run.started_at) return 0;
  const where = {
    source_id: context.source, last_seen_at: { lt: run.started_at }, source_status: { not: "retired" },
    OR: [{ last_absence_release: null },{ last_absence_release: { not: context.release } }],
    places_ref: { areas_ref: { governorates_ref: { id: { in: context.regions }, country_id: context.countryId } } },
  } satisfies Prisma.place_sourcesWhereInput;
  await tx.place_sources.updateMany({ where, data: { missing_count: { increment: 1 }, last_absence_release: context.release } });
  const missing = await tx.place_sources.findMany({
    where: { source_id: context.source, source_status: "active", last_absence_release: context.release,
      missing_count: { gte: context.threshold }, places_ref: where.places_ref },
    select: { source_id: true, external_id: true, object_type: true, place_id: true },
  });
  if (!missing.length) return 0;
  await tx.place_sources.updateMany({
    where: { OR: missing.map(({ place_id: _place, ...identity }) => identity) }, data: { source_status: "missing" },
  });
  const review = await tx.places.findMany({ where: { id: { in: missing.map(row => row.place_id) }, manually_managed: false,
    publication_status: "published", eligibility_status: "eligible",
    place_sources_via_place_id: { none: { source_status: "active" } },
  }, select: { id:true, eligibility_policy_version:true } });
  for (const { id, eligibility_policy_version } of review) {
    await tx.places.update({ where: { id }, data: { publication_status: "review", eligibility_status: "review_pending" } });
    if (eligibility_policy_version !== null) await tx.place_eligibility_history.create({ data: {
      place_id: id,country_id: context.countryId,policy_version: eligibility_policy_version,
      previous_status: "eligible",new_status: "review_pending",reason: "repeated_verified_source_absence",
      evidence: { release: context.release, threshold: context.threshold },
    } });
  }
  return review.length;
}

export async function synchronizePlaces(options: SyncOptions = {}) {
  const source = options.source ?? "overture";
  const batchSize = options.batchSize ?? Number(process.env.PLACES_BATCH_SIZE?.trim() || 200);
  const minConfidence = Number(process.env.PLACES_MIN_CONFIDENCE?.trim() || .7);
  const maxDistance = Number(process.env.PLACES_DUPLICATE_DISTANCE_METERS?.trim() || 60);
  const threshold = Number(process.env.PLACES_ABSENCE_THRESHOLD?.trim() || 3);
  const scope = options.city ?? "all";
  if (!Number.isInteger(batchSize) || batchSize < 1 || batchSize > 1000 ||
      (options.limit !== undefined && (!Number.isSafeInteger(options.limit) || options.limit < 1)) ||
      !Number.isFinite(minConfidence) || minConfidence < 0 || minConfidence > 1 ||
      !Number.isFinite(maxDistance) || maxDistance < 1 || maxDistance > 200 ||
      !Number.isInteger(threshold) || threshold < 2 || (options.dryRun && options.resume)) {
    throw new Error("Invalid catalog import configuration");
  }
  const target = await verifyPlacesTarget();
  const country = await prisma.countries.findUniqueOrThrow({ where: { iso2: "EG", is_active: true }, select: { id: true } });
  const configuredSource = await prisma.data_sources.findUnique({ where: { id: source, is_active: true } });
  if (!configuredSource) throw new Error("Import source is unavailable");
  const scopeRegions: Array<z.infer<typeof regionSchema>> =
    scope === "all" ? regionSchema.options : [scope === "cairo" ? "EG-C" : "EG-GZ"];
  const regions = await prisma.governorates.findMany({
    where: {country_id:country.id, administrative_code: { in: scopeRegions }, status:"verified"},
    select: {id:true,administrative_code:true},
  });
  const governorates = new Map(regions.flatMap(row => row.administrative_code ? [[row.administrative_code,row.id] as const] : []));
  if (governorates.size !== scopeRegions.length) throw new Error("The import scope requires verified V2 governorates");
  let counters = emptyCounters();
  let checkpoint = 0;
  const token = randomUUID();
  let activeRun: string | undefined;
  let heartbeat: ReturnType<typeof setInterval> | undefined;
  let held = false;
  let expired = false;
  const diagnostics: Record<string, number> = {};
  const verifiedRegionCounts = new Map<string,number>();
  const check = () => { options.signal?.throwIfAborted(); if (expired) throw new Error("Catalog import lease was lost"); };
  try {
    if (!options.dryRun) {
      const acquired = await prisma.$executeRaw`INSERT INTO place_sync_locks(lock_key,token,expires_at)
        VALUES (${LOCK_KEY},${token}::uuid,now()+interval '10 minutes')
        ON CONFLICT(lock_key) DO UPDATE SET token=EXCLUDED.token,expires_at=EXCLUDED.expires_at
        WHERE place_sync_locks.expires_at<now()`;
      if (!acquired) throw new ConflictError("A places synchronization is already running");
      held = true;
      heartbeat = setInterval(() => {
        void prisma.place_sync_locks.updateMany({ where: { lock_key: LOCK_KEY, token },
          data: { expires_at: new Date(Date.now() + 600000) } }).then(result => { if (!result.count) expired=true; })
          .catch(() => {expired=true;});
      },60000);
      heartbeat.unref();
    }

    const manifestPath = await acquire(options);
    const manifest = manifestSchema.parse(JSON.parse(readFileSync(manifestPath,"utf8")));
    const artifact = (name: string) => isAbsolute(name) ? name : resolve(dirname(manifestPath),name);
    if (manifest.source !== source || manifest.city !== scope ||
      Object.keys(manifest.records).length !== scopeRegions.length || !scopeRegions.every(region => region in manifest.records) ||
      await sha256(artifact(manifest.path)) !== manifest.sha256 ||
      await sha256(artifact(manifest.boundary_path)) !== manifest.boundary_sha256) {
      throw new Error("Source manifest scope or checksum validation failed");
    }
    const boundary: unknown = JSON.parse(readFileSync(artifact(manifest.boundary_path),"utf8"));
    const coverage = { source, city: scope, release: manifest.release, sha256: manifest.sha256, fetched_at: manifest.fetched_at,
      boundary_sha256: manifest.boundary_sha256, records: manifest.records, limit: options.limit ?? null, version: 2 };
    if (!options.dryRun) {
      if (options.resume) {
        const previous = await prisma.place_sync_runs.findUniqueOrThrow({ where: { id: options.resume } });
        const previousCoverage = z.object({ sha256: z.string(), boundary_sha256: z.string(),
          city: scopeSchema, release: z.string(), limit: z.number().nullable() }).safeParse(previous.coverage);
        if (!previousCoverage.success || previous.source_id !== source || previous.country_id !== country.id ||
          !["failed","cancelled","partial","running"].includes(previous.status) ||
          previousCoverage.data.sha256 !== coverage.sha256 || previousCoverage.data.boundary_sha256 !== coverage.boundary_sha256 ||
          previousCoverage.data.city !== scope || previousCoverage.data.release !== coverage.release ||
          previousCoverage.data.limit !== coverage.limit) {
          throw new Error("Resume requires the exact original V2 import artifact and scope");
        }
        const progress = runProgressSchema.parse(previous.error_summary);
        checkpoint = progress.last_line;
        counters = {processed:previous.processed_count,inserted:previous.imported_count,updated:previous.updated_count,
          skipped:previous.skipped_count,failed:previous.failed_count,duplicates:progress.duplicates,closed:previous.closed_count};
        activeRun = previous.id;
        const persistedRegions = await prisma.place_sync_regions.findMany({
          where: { run_id: previous.id }, select: { governorate_id: true, processed_count: true },
        });
        for (const row of persistedRegions) verifiedRegionCounts.set(row.governorate_id,row.processed_count);
        await prisma.place_sync_runs.update({ where: { id: previous.id },
          data: { status: "running", completed_at: null, coverage_complete: false } });
      } else {
        await prisma.place_sync_runs.updateMany({ where: {country_id:country.id,status:"running"},
          data: { status:"cancelled", completed_at: new Date(), coverage_complete:false } });
        const run = await prisma.place_sync_runs.create({ data: {
          source_id: source,country_id:country.id,source_release:manifest.release,
          status:"running",started_at:new Date(),coverage,
        } });
        activeRun = run.id;
        await prisma.place_sync_regions.createMany({ data: [...governorates.values()].map(governorate_id => ({
          run_id:run.id,governorate_id,status:"running",
        })) });
      }
    }

    const seen = new Set<string>();
    const run = activeRun ? { id:activeRun,countryId:country.id,source,release:manifest.release } : null;
    function logCode(code: string) { diagnostics[code]=(diagnostics[code] ?? 0)+1; }
    async function process(entries: Array<{text:string;line:number}>) {
      check();
      const next = { ...counters };
      const lastLine = entries.at(-1)?.line;
      if (!lastLine) return;
      const added = new Set<string>();
      const regionCounts = new Map<string,number>();
      async function write(tx: Prisma.TransactionClient) {
        if (run) await assertLease(tx,token);
        for (const entry of entries) {
          check();
          let envelope: unknown;
          try {
            envelope = JSON.parse(entry.text);
          } catch {
            next.processed++;
            next.skipped++;
            logCode("invalid_source_record");
            continue;
          }
          const region = z.object({ region:regionSchema }).safeParse(envelope);
          const governorateId = region.success ? governorates.get(region.data.region) : undefined;
          next.processed++;
          if (governorateId) regionCounts.set(governorateId, (regionCounts.get(governorateId) ?? 0)+1);
          let observation: ReturnType<typeof validatedObservation>;
          try {
            if (!governorateId) throw new RecordRejected("record_outside_run_scope");
            observation = validatedObservation(normalizeSource(source,envelope,boundary,minConfidence));
          } catch (error) {
            const code = error instanceof RecordRejected ? error.code : "invalid_source_record";
            next.skipped++;
            logCode(code);
            if (run) {
              const rejected = rejectedObservation(source,envelope);
              if (rejected && governorateId) await stageRejected(tx,run,rejected,code);
              await tx.place_sync_logs.create({ data: { run_id:run.id,level:"warning",code,
                external_id:rejected?.external_id,details:{ line:entry.line } } });
            }
            continue;
          }
          const identity = `${observation.place.source_type}:${observation.place.source_id}`;
          if (seen.has(identity) || added.has(identity)) { next.skipped++;next.duplicates++;continue; }
          added.add(identity);
          await commitObservation(tx,observation,{ run,countryId:country.id,governorateId:governorateId!,maxDistance,counters:next });
        }
        if (!run) return;
        for (const [governorate_id,count] of regionCounts) {
          await tx.place_sync_regions.update({ where: { run_id_governorate_id:{run_id:run.id,governorate_id} },
            data: { processed_count:{increment:count},status:"running" } });
        }
        await tx.place_sync_runs.update({ where: { id:run.id },data: {
          processed_count:next.processed,imported_count:next.inserted,updated_count:next.updated,
          skipped_count:next.skipped,failed_count:next.failed,closed_count:next.closed,
          error_summary:{last_line:lastLine,duplicates:next.duplicates},
        } });
        if (next.inserted !== counters.inserted || next.updated !== counters.updated) await notifyCatalogChanged(tx);
      }
      try {
        await prisma.$transaction(write,{timeout:120000,maxWait:10000});
      } catch (error) {
        if (options.signal?.aborted || expired || !run || !/P200[023]|P2010|constraint|too long/i.test(String(error))) throw error;
        if (entries.length > 1) {
          const middle=Math.ceil(entries.length/2);
          await process(entries.slice(0,middle));await process(entries.slice(middle));
          return;
        }
        await prisma.$transaction(async tx => {
          await assertLease(tx,token);
          await tx.place_sync_logs.create({ data: { run_id:run.id,level:"error",code:"record_write_failed",details:{line:lastLine} } });
          await tx.place_sync_runs.update({ where:{id:run.id},data:{ processed_count:{increment:1},failed_count:{increment:1},
            error_summary:{last_line:lastLine,duplicates:counters.duplicates} } });
        });
        counters.processed++;counters.failed++;logCode("record_write_failed");return;
      }
      for (const id of added) seen.add(id);
      for (const [region,count] of regionCounts) {
        verifiedRegionCounts.set(region,(verifiedRegionCounts.get(region) ?? 0)+count);
      }
      counters=next;
    }

    let pending: Array<{text:string;line:number}> = [];
    let line = 0;
    for await (const text of createInterface({input:createReadStream(artifact(manifest.path)),crlfDelay:Infinity})) {
      line++;
      if (line<=checkpoint) continue;
      if (options.limit && line>options.limit) break;
      pending.push({text,line});
      if (pending.length>=batchSize) { await process(pending);pending=[]; }
    }
    if (pending.length) await process(pending);
    check();
    const expectedRows = Object.values(manifest.records).reduce((sum,n) => sum+(n??0),0);
    if (!options.limit && counters.processed !== expectedRows) throw new Error("Manifest record count mismatch");
    const exactRegionCoverage = scopeRegions.every(code => {
      const governorateId = governorates.get(code);
      const declared = manifest.records[code];
      return Boolean(governorateId && declared && verifiedRegionCounts.get(governorateId) === declared);
    });
    const complete = !options.limit && counters.failed===0 && exactRegionCoverage;
    if (run) await prisma.$transaction(async tx => {
      await assertLease(tx,token);
      if (complete && await markAbsences(tx,{runId:run.id,source,countryId:country.id,release:manifest.release,
        regions:[...governorates.values()],threshold })) await notifyCatalogChanged(tx);
      await tx.place_sync_regions.updateMany({ where:{run_id:run.id},
        data:{status:complete?"completed":"partial",completed_at:new Date()} });
      await tx.place_sync_runs.update({ where:{id:run.id},
        data:{status:complete?"completed":"partial",coverage_complete:complete,completed_at:new Date()} });
    },{timeout:120000});
    logger.info({source,dryRun:options.dryRun===true,...counters},"Catalog import checked");
    return { run_id:activeRun,status:options.dryRun?"dry_run":complete?"success":"partial",source,
      complete,coverage,...counters,diagnostics };
  } catch (error) {
    if (activeRun) {
      const message = error instanceof Error ? error.message.slice(0,500) : "Import failed";
      await prisma.place_sync_runs.update({ where:{id:activeRun},
        data:{status:options.signal?.aborted?"cancelled":"failed",completed_at:new Date(),coverage_complete:false,
          error_summary:{ last_line:counters.processed, duplicates:counters.duplicates, errors:[message] } } }).catch(() => undefined);
    }
    throw error;
  } finally {
    if (heartbeat) clearInterval(heartbeat);
    if (held) await prisma.place_sync_locks.deleteMany({ where:{lock_key:LOCK_KEY,token} });
  }
}
