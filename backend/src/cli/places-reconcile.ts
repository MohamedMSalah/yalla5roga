import { createReadStream } from "node:fs";
import { open, readFile, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { createInterface } from "node:readline";
import { Client } from "pg";
import { duplicateDecision, distanceMeters } from "../services/places/import-normalization.js";
import { providerPolicyIssue } from "../services/places/import-store.js";
import { sha256 } from "../services/places/source-artifact.js";

// Evidence only. This command never executes the import or modifies persistent tables.
async function main() {
  const directory = process.argv[2];
  const url = new URL(process.env.YALLA_TEST_DATABASE_URL ?? "");
  if (!directory || !["postgres:", "postgresql:"].includes(url.protocol) || url.hostname !== "127.0.0.1" ||
      !["/yalla_test_nationwide", "/yalla_test_pilot"].includes(url.pathname) ||
      url.search !== "?sslmode=disable") throw Error("Expected local nationwide rehearsal");
  const db = new Client({ connectionString: url.href });
  const start = performance.now();
  await db.connect();
  try {
    const identity = (await db.query("select current_database() db,inet_server_addr()::text host")).rows[0];
    if (identity.db !== url.pathname.slice(1) || identity.host !== "127.0.0.1/32" && identity.host !== "127.0.0.1")
      throw Error("Unexpected rehearsal target");
    await db.query("BEGIN ISOLATION LEVEL REPEATABLE READ");
    await db.query(`CREATE TEMP TABLE leads(
      seq serial primary key, src text, typ text, external text, region text, payload jsonb, point geometry(Point,4326),
      unique(src,typ,external)) ON COMMIT DROP`);
    const reports = JSON.parse(await readFile(join(directory,"report.json"),"utf8"));
    for (const source of ["osm","overture"]) {
      const report = reports.find((entry: {source: string}) => entry.source === source);
      const path = join(directory,source+".ndjson");
      if (await sha256(path) !== report.evidence_sha256) throw Error("Audit file changed");
      const batch: unknown[] = [];
      async function flush() {
        if (!batch.length) return;
        await db.query(`INSERT INTO leads(src,typ,external,region,payload,point)
          SELECT $1,j->>'type',j->>'id',j->>'region',c,
            ST_SetSRID(ST_MakePoint((c->>'longitude')::float8,(c->>'latitude')::float8),4326)
          FROM jsonb_array_elements($2::jsonb) j CROSS JOIN LATERAL (SELECT j->'candidate' c) fields`,
          [source,JSON.stringify(batch)]);
        batch.length = 0;
      }
      for await (const line of createInterface({ input: createReadStream(path), crlfDelay: Infinity })) {
        const entry = JSON.parse(line);
        if (entry.candidate) batch.push(entry);
        if (batch.length >= 1000) await flush();
      }
      await flush();
    }
    await db.query("CREATE INDEX ON leads USING gist(point); ANALYZE leads");
    const result = (await db.query(`SELECT l.seq,l.src,l.typ,l.external,l.region,l.payload,
        ps.place_id, p.latitude,p.longitude,a.matches
      FROM leads l LEFT JOIN place_sources ps ON (ps.source_id,ps.object_type,ps.external_id)=(l.src,l.typ,l.external)
      LEFT JOIN places p ON p.id=ps.place_id
      LEFT JOIN LATERAL (
        SELECT array_agg(a.id) matches FROM areas a JOIN governorates g ON g.id=a.governorate_id
        JOIN countries c ON c.id=g.country_id
        WHERE g.administrative_code=l.region AND c.iso2='EG' AND c.is_active AND g.status='verified'
          AND a.status='verified' AND ST_Covers(a.boundary,l.point) AND ST_Covers(g.boundary,l.point)
          AND (c.boundary IS NULL OR ST_Covers(c.boundary,l.point))
          AND NOT EXISTS (SELECT 1 FROM governorates peer WHERE peer.country_id=g.country_id
            AND peer.id<>g.id AND peer.status='verified' AND ST_Covers(peer.boundary,l.point))
          AND NOT EXISTS (SELECT 1 FROM areas peer WHERE peer.governorate_id=g.id AND peer.id<>a.id
            AND peer.status='verified' AND ST_Covers(peer.boundary,l.point)
            AND NOT (ST_Covers(peer.boundary,a.boundary) AND NOT ST_Equals(peer.boundary,a.boundary)))
      ) a ON true ORDER BY l.seq`)).rows;
    const flags = new Map<number,string>();
    const flag = (seq: number, reason: string) => {
      if (!flags.has(seq) || reason === "ambiguous_match") flags.set(seq,reason);
    };
    const pairs = (await db.query(`SELECT l.seq i,r.seq j FROM leads l JOIN leads r
      ON l.seq<r.seq AND ST_DWithin(l.point,r.point,0.0007)`)).rows;
    for (const {i,j} of pairs) {
      const left = result[i-1], right = result[j-1];
      const match = duplicateDecision(left.payload,right.payload);
      if (match === "confirmed") {
        if (!left.place_id) flag(i,"confirmed_match");
        if (!right.place_id) flag(j,"confirmed_match");
        if (left.place_id && right.place_id && left.place_id !== right.place_id) {
          flag(i,"ambiguous_match"); flag(j,"ambiguous_match");
        }
      }
      if (match === "ambiguous") { flag(i,"ambiguous_match"); flag(j,"ambiguous_match"); }
    }
    const neighbors = (await db.query(`SELECT l.seq,p.name,p.name_ar,p.name_en,p.category_id,p.latitude,p.longitude,
      p.phone,p.website,p.address,p.branch_name FROM leads l JOIN places p ON ST_DWithin(l.point,p.location,0.0007)`)).rows;
    for (const row of neighbors) {
      const lead = result[row.seq-1];
      if (lead.place_id) continue;
      const match = duplicateDecision(lead.payload,row);
      if (match !== "distinct") flag(row.seq,match + "_match");
    }
    const decisions: Record<string,number> = {};
    const regions: Record<string,number> = {};
    const queue = await open(join(directory,"reconciliation.ndjson"),"w");
    try {
      for (const row of result) {
        const reason = row.place_id && distanceMeters(row.payload,row) > 250 ? "relocation" :
          flags.get(row.seq) ?? (row.matches?.length !== 1 ? "unverified_or_ambiguous_area" :
          row.place_id ? "existing_source" : "new_candidate");
        decisions[reason] = (decisions[reason] ?? 0) + 1;
        if (reason === "new_candidate") regions[row.region] = (regions[row.region] ?? 0) + 1;
        await queue.writeFile(JSON.stringify({ source:row.src, type:row.typ, id:row.external, region:row.region,
          place_id:row.place_id, status:reason === "confirmed_match" ? "DUPLICATE" : "NEEDS_REVIEW",reason })+"\n");
      }
      const existing: Record<string,number> = {};
      const sources = (await db.query("SELECT place_id,source_id,source_payload FROM place_sources WHERE source_id IN ('osm','overture')")).rows;
      for (const row of sources) {
        const issue = providerPolicyIssue(row.source_id,row.source_payload,[]) ?? "no_policy_signal";
        existing[issue] = (existing[issue] ?? 0) + 1;
        if (issue !== "no_policy_signal") await queue.writeFile(JSON.stringify({ place_id:row.place_id,
          status:"NEEDS_REVIEW", reason:issue })+"\n");
      }
      const summary = { decisions, regions, existing, candidates:result.length, pairs:pairs.length, elapsed_ms:Math.round(performance.now()-start) };
      await writeFile(join(directory,"reconciliation.json"), JSON.stringify(summary,null,2));
      console.log(JSON.stringify(summary));
    } finally { await queue.close(); }
  } finally {
    try { await db.query("ROLLBACK"); } finally { await db.end(); }
  }
}
main().catch(error => { console.error(error.message); process.exitCode = 1; });
