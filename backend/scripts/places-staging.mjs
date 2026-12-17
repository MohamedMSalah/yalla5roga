// Local-only. The public fixture must be a restored, disposable V2 copy.
import { createReadStream } from "node:fs";
import { readFile } from "node:fs/promises";
import { createInterface } from "node:readline";
import { resolve } from "node:path";
import { parseArgs } from "node:util";
import { createHash } from "node:crypto";
import { parseReviewedGeography, reviewGeography } from "../src/services/places/reviewed-geography.js";
import { normalizeSource } from "../src/services/places/import-normalization.ts";
import { commitObservation, validatedObservation, providerPolicyIssue } from "../src/services/places/import-store.js";
import { readSourceArtifact, sha256 } from "../src/services/places/source-artifact.js";
import { egyptGovernorates, governorateForAlias } from "../src/config/egypt-governorates.js";

const {values} = parseArgs({options:{
  osm:{type:"string"}, overture:{type:"string"}, leads:{type:"string"}, "batch-size":{type:"string",default:"500"},
  "check-conflicts":{type:"boolean"}, "reviewed":{type:"string"}, "expected-review":{type:"string"},
  "apply-local":{type:"boolean"}, "dry-run":{type:"boolean"},
}});
const batchSize = Number(values["batch-size"]);
if (!Number.isInteger(batchSize) || batchSize < 1 || batchSize > 2000) throw Error("Invalid batch size");
const apply = Boolean(values["apply-local"] && !values["dry-run"]);
const url = new URL(process.env.YALLA_TEST_DATABASE_URL ?? "");
if (url.protocol !== "postgresql:" || url.hostname !== "127.0.0.1" || !url.port ||
    !(url.pathname === "/yalla_test_pilot" || (url.pathname === "/yalla_test_compact" && url.port === "15469" && (values.reviewed || values["check-conflicts"]))) || url.search !== "?sslmode=disable" || url.hash) {
  throw Error("Only the isolated pilot and its compact loopback clone are permitted");
}
for (const key of ["DATABASE_URL","DIRECT_URL"]) process.env[key] = url.href;
process.env.NODE_ENV = "test";
const {prisma} = await import("../src/config/database.js");
const codes = egyptGovernorates.map(g=>g.code).sort();
if(values["check-conflicts"]) {
  try {await checkConflicts();} finally {await prisma.$disconnect();}
} else if (values.reviewed) {
  try { await reviewedImport(); } finally { await prisma.$disconnect(); }
} else {
const artifacts = {};
const start = performance.now();
for (const provider of ["osm","overture"]) {
  const path = resolve(values[provider]);
  artifacts[provider] = (await readSourceArtifact(path,provider,codes)).manifest;
}
const boundary = artifacts.osm.boundary_path;
const sha = artifacts.osm.boundary_sha256;
if (artifacts.overture.boundary_sha256 !== sha) throw Error("Geography releases differ");
const bundle = {schema_version:1,country:"EG",governorates:codes,boundaries:{path:boundary,sha256:sha},areas:[]};
const geo = {...parseReviewedGeography(bundle, JSON.parse(await readFile(resolve(values.osm,"..",boundary),"utf8"))),
  bundle_sha256:createHash("sha256").update(JSON.stringify(bundle)).digest("hex")};
const digest = await sha256(values.leads);
const rolledBack = new Error("dry run");
try {
  await prisma.$transaction(async tx=>{
    const [db] = await tx.$queryRaw`SELECT current_database() db,host(inet_server_addr()) host,
      pg_try_advisory_xact_lock(hashtext('places-pilot')) locked`;
    if (!db.locked || db.db !== "yalla_test_pilot" || db.host !== "127.0.0.1") throw Error("Pilot unavailable");
    const review = await reviewGeography(tx,geo,true);
    if (!review.applied) throw Error(JSON.stringify(review.governorates.filter(r=>r.reason)));
    const policy = await tx.place_eligibility_policies.findFirstOrThrow({where:{is_active:true,countries_ref:{iso2:"EG"}}});
    const holds = [];
    let cursor;
    for (;;) {
      const rows = await tx.place_sources.findMany({where:{source_id:{in:["osm","overture"]}},
        orderBy:[{source_id:"asc"},{object_type:"asc"},{external_id:"asc"}],take:batchSize,
        ...(cursor?{cursor:{source_id_object_type_external_id:cursor},skip:1}:{})});
      if (!rows.length) break;
      for (const row of rows) {
        const reason = providerPolicyIssue(row.source_id,row.source_payload,policy.rules.prohibited ?? []);
        if (reason) holds.push({country_id:policy.country_id,place_id:row.place_id,reason,policy_version:policy.version,
          evidence:{scope:"pilot_only",source:row.source_id}});
      }
      const {source_id,object_type,external_id}=rows.at(-1);
      cursor={source_id,object_type,external_id};
    }
    if (holds.length) await tx.place_suppressions.createMany({data:holds,skipDuplicates:true});
    await tx.$executeRaw`CREATE SCHEMA IF NOT EXISTS pilot`;
    await tx.$executeRaw`CREATE TABLE IF NOT EXISTS pilot.evidence(
      digest text,provider text,kind text,external_id text,region text,point geometry(Point,4326) NOT NULL,
      evidence jsonb NOT NULL,PRIMARY KEY(digest,provider,kind,external_id))`;
    const batch=[];
    let total=0;
    async function flush(){
      if(!batch.length) return;
      await tx.$executeRaw`INSERT INTO pilot.evidence
        SELECT ${digest},j->>'source',j->>'type',j->>'id',j->>'region',
          ST_SetSRID(ST_MakePoint((j#>>'{candidate,longitude}')::float8,(j#>>'{candidate,latitude}')::float8),4326),j
        FROM jsonb_array_elements(${JSON.stringify(batch)}::jsonb) j ON CONFLICT DO NOTHING`;
      batch.length=0;
    }
    for await (const line of createInterface({input:createReadStream(values.leads),crlfDelay:Infinity})) {
      const row=JSON.parse(line);
      if (!Object.hasOwn(artifacts,row.source) || row.sha256!==artifacts[row.source].sha256 ||
          row.boundary_sha256!==sha || !row.candidate?.license || !row.candidate.name?.trim() ||
          !row.candidate.category_id || !Number.isFinite(row.candidate.latitude) || !Number.isFinite(row.candidate.longitude) ||
          row.candidate.source_id!==String(row.id) || !codes.includes(row.region)) throw Error("Invalid lead");
      batch.push(row);
      total++;
      if(batch.length>=batchSize) await flush();
    }
    await flush();
    if (!total || digest!==await sha256(values.leads)) throw Error("Missing or changed leads");
    await tx.$executeRaw`CREATE INDEX IF NOT EXISTS pilot_points ON pilot.evidence USING gist(point)`;
    await tx.$executeRaw`ANALYZE pilot.evidence`;
    const [result]=await tx.$queryRaw`SELECT count(*)::int AS records,
      count(*) FILTER(WHERE g.id IS NULL OR NOT ST_Covers(g.boundary,e.point) OR
        (c.boundary IS NOT NULL AND NOT ST_Covers(c.boundary,e.point)))::int AS invalid,
      count(DISTINCT region)::int AS governorates,
      count(*) FILTER(WHERE evidence->>'decision'='unverified_or_ambiguous_area')::int unresolved,
      count(*) FILTER(WHERE evidence->>'decision'='unverified_or_ambiguous_area' AND evidence->>'adm2_status'='unique')::int single_district,
      (SELECT count(*)::int FROM discoverable_places) visible
      FROM pilot.evidence e LEFT JOIN governorates g ON g.administrative_code=e.region AND g.status='verified'
      LEFT JOIN countries c ON c.id=g.country_id AND c.iso2='EG' WHERE digest=${digest}`;
    if (result.records!==total || result.invalid || result.governorates!==27) throw Error(JSON.stringify(result));
    console.log(JSON.stringify({digest,...result,holds:holds.length,apply,duration_ms:Math.round(performance.now()-start)}));
    if(!apply) throw rolledBack;
  },{timeout:300000});
} catch(error) {if(error!==rolledBack) throw error;}
finally {await prisma.$disconnect();}
}

// A separately reviewed, bounded list of provider IDs. Reconstruct each observation
// from the original archive and recheck all live policy, area and identity guards.
async function reviewedImport(){
  const digest = await sha256(values.reviewed);
  const review = JSON.parse(await readFile(values.reviewed,"utf8"));
  const provider = review.source;
  if (values.reviewed.endsWith(".ndjson.selection.json") && url.pathname!=="/yalla_test_compact")
    throw Error("Machine-selected cohorts require the compact clone");
  if (!["osm","overture"].includes(provider) || digest!==values["expected-review"] ||
      !Array.isArray(review.ids) || !review.ids.length || review.ids.length>batchSize ||
      digest!==await sha256(values.reviewed)) throw Error("Unverified selection");
  const artifact = await readSourceArtifact(resolve(values[provider]),provider,codes);
  const {manifest,boundary} = artifact;
  if (manifest.sha256!==review.sha256 || manifest.boundary_sha256!==review.boundary) throw Error("Different provider release");
  const selected = new Set(review.ids);
  const observations = [];
  for await (const {envelope} of artifact.records()) {
    const key=(envelope.record.type??"place")+":"+envelope.record.id;
    if (!selected.delete(key)) continue;
    const observation=validatedObservation(normalizeSource(provider,envelope,boundary,0.7, url.pathname === "/yalla_test_compact"));
    if (observation.place.status!=="active" || providerPolicyIssue(provider,envelope.record,[]))
      throw Error("Ineligible selection");
    observations.push(observation);
  }
  if(selected.size || observations.length!==review.ids.length) throw Error("Selection identity mismatch");
  const rolledBack = new Error("dry run");
  try {
    await prisma.$transaction(async tx=>{
      const [db]=await tx.$queryRaw`SELECT current_database() db,host(inet_server_addr()) host,
        pg_try_advisory_xact_lock(hashtext('places-branch-create')) locked`;
      if (!db.locked || db.db!==url.pathname.slice(1) || db.host!=="127.0.0.1") throw Error("Pilot unavailable");
      const existing = await tx.place_sync_runs.findFirst({where:{source_id:provider,status:"completed",
        coverage:{path:["selection"],equals:digest}}});
      if(existing){console.log(JSON.stringify({already_applied:true,inserted:0}));return;}
      const country=await tx.countries.findUniqueOrThrow({where:{iso2:"EG"}});
      const countryId=country.id;
      const regions = await tx.governorates.findMany({where:{country_id:countryId,status:"verified"},
        select:{id:true,administrative_code:true}});
      const result=await tx.place_sync_runs.create({data:{country_id:countryId,source_id:provider,
        source_release:manifest.release,started_at:new Date(),status:"running",coverage_complete:false,
        coverage:{selection:digest,source:manifest.sha256,boundary:manifest.boundary_sha256,scope:"local_review"}}});
      const run={id:result.id,countryId,source:provider,release:manifest.release};
      const counters={processed:0,inserted:0,updated:0,skipped:0,failed:0,duplicates:0,closed:0};
      const holds={};
      for(const observation of observations){
        const p=observation.place;
        const governorateId=regions.find(g=>g.administrative_code===p.source_region)?.id;
        if(!governorateId) throw Error("Unknown governorate");
        counters.processed++;
        // Conservative separation for a first staging cohort, including nearby aliases in another language.
        const [hit]=await tx.$queryRaw`SELECT EXISTS(SELECT 1 FROM place_sources WHERE source_id=${provider} AND object_type=${p.source_type} AND external_id=${p.source_id}) OR EXISTS(SELECT 1 FROM places WHERE
          ST_DWithin(location,ST_SetSRID(ST_MakePoint(${p.longitude},${p.latitude}),4326),0.001)
          AND (category_id=${p.category_id} OR ST_DWithin(location,
            ST_SetSRID(ST_MakePoint(${p.longitude},${p.latitude}),4326),0.00025))) AS nearby`;
        if(hit.nearby) {
          holds.nearby=(holds.nearby??0)+1;
          counters.skipped++;
          continue;
        }
        const decision=await commitObservation(tx,observation,{run,countryId,governorateId,maxDistance:60,counters});
        if(decision.outcome==="withheld") holds[decision.reason]=(holds[decision.reason]??0)+1;
        else if(decision.outcome!=="inserted" || !decision.published) throw Error("Would modify an existing identity");
      }
      await tx.place_sync_runs.update({where:{id:run.id},data:{status:"completed",completed_at:new Date(),
        processed_count:counters.processed,imported_count:counters.inserted,skipped_count:counters.skipped}});
      const [stats]=await tx.$queryRaw`SELECT count(*)::int visible FROM discoverable_places`;
      console.log(JSON.stringify({digest,provider,apply,counters,holds,...stats}));
      if(!apply) throw rolledBack;
    },{timeout:240000});
  }catch(e){if(e!==rolledBack) throw e;}
}

// Check only the local reviewed cohort. A conflicting name/address is a hold,
// never permission to move the point. Missing address fields are allowed.
async function checkConflicts(){
  await prisma.$transaction(async tx=>{
    const [db]=await tx.$queryRaw`SELECT current_database() db,host(inet_server_addr()) host,
      pg_try_advisory_xact_lock(hashtext('places-branch-create')) locked`;
    if (!db.locked || db.db!==url.pathname.slice(1) || db.host!=="127.0.0.1") throw Error("Pilot unavailable");
    const rows=await tx.$queryRaw`SELECT p.id,p.name,p.address,a.name_en area,g.administrative_code region,
      g.country_id,e.version,EXISTS (SELECT 1 FROM places q WHERE q.id<>p.id
        AND p.normalized_name=q.normalized_name AND ST_DWithin(p.location,q.location,0.0024)
        AND ST_DWithin(p.location::geography,q.location::geography,250)) AS nearby
      FROM places p JOIN areas a ON a.id=p.area_id JOIN governorates g ON g.id=a.governorate_id
      JOIN place_eligibility_policies e ON e.country_id=g.country_id AND e.is_active
      JOIN place_import_candidates i ON i.matched_place_id=p.id JOIN place_sync_runs r ON i.run_id=r.id
      WHERE r.coverage->>'scope'='local_review'`;
    const data=[];
    const holds={};
    for(const row of rows) {
      const components=(row.address??"").split(/[,،]/).map(v=>v.trim().replace(/ +EG$/i,""));
      const conflict=components.some(v=>{
        const gov=governorateForAlias(v);
        return gov && gov.code!==row.region;
      });
      const reason=conflict?"governorate_conflict":
        components.some(v=>/^(maadi|المعادي)$/i.test(v)) && !/ma[' ]?adi/i.test(row.area)?"district_conflict":
        row.nearby?"same_name_within_250m":null;
      if(!reason) continue;
      holds[reason]=(holds[reason]??0)+1;
      data.push({country_id:row.country_id,place_id:row.id,reason,policy_version:row.version,
        evidence:{scope:"local_review",action:"verify_before_release"}});
    }
    if(apply && data.length) await tx.place_suppressions.createMany({data,skipDuplicates:true});
    const [stats]=await tx.$queryRaw`SELECT count(*)::int visible FROM discoverable_places`;
    console.log(JSON.stringify({apply,checked:rows.length,holds,...stats}));
  },{timeout:60000});
}
