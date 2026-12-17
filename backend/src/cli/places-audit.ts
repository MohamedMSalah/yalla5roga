import { mkdir, mkdtemp, open, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { egyptGovernorates } from "../config/egypt-governorates.js";
import { readSourceArtifact, sha256 } from "../services/places/source-artifact.js";
import { normalizeSource, RecordRejected } from "../services/places/import-normalization.js";
import { providerPolicyIssue, validatedObservation } from "../services/places/import-store.js";

// Offline evidence only. No database credentials, enrichment calls or publication.
const codes = egyptGovernorates.map(g => g.code).sort();
const root = ".places-data";
const count = (map: Record<string, number>, key: string) => map[key] = (map[key] ?? 0) + 1;
async function audit(directory: string, source: "overture" | "osm", path: string) {
  const start = performance.now();
  const artifact = await readSourceArtifact(path, source, codes);
  const { manifest, boundary } = artifact;
  console.log(JSON.stringify({ source, event: "checking_scope", release: manifest.release }));
  await artifact.verifyRecords();
  const totals: Record<string, number> = Object.create(null);
  const reasons: Record<string, number> = Object.create(null);
  const categories: Record<string, number> = Object.create(null);
  const regions = Object.fromEntries(codes.map(code => [code, 0]));
  const file = await open(join(directory, source + ".ndjson"), "wx");
  let batch = "";
  try {
    for await (const { line, envelope } of artifact.records()) {
      const { region, record } = envelope;
      const issue = providerPolicyIssue(source, record, []);
      let status = "NEEDS_REVIEW";
      let reason: string = issue ?? "pending_area_and_identity";
      let candidate;
      if (issue && issue !== "mixed_or_ambiguous") status = "REJECTED";
      if (!issue) {
        try {
          const { place, license } = validatedObservation(normalizeSource(source, envelope, boundary, .7));
          if (place.status !== "active") {
            status = place.status === "permanently_closed" ? "CLOSED" : "NEEDS_REVIEW";
            reason = place.status;
          } else {
            const { source_tags, ...fields } = place;
            candidate = { ...fields, license };
            count(regions, region);
            count(categories, place.category_id);
          }
        } catch (error) {
          if (!(error instanceof RecordRejected)) throw error;
          reason = error.code;
          status = reason.startsWith("invalid_") && reason !== "invalid_or_unmapped_osm" ? "INVALID" :
            reason === "unreviewed_source_license" ? "NEEDS_REVIEW" : "REJECTED";
        }
      }
      count(totals, status);
      count(reasons, reason);
      batch += JSON.stringify({ line, region, type: record.type ?? "place", id: record.id, status, reason, candidate }) + "\n";
      if (batch.length > 262144) { await file.writeFile(batch); batch = ""; }
      if (line % 50000 === 0) console.log(JSON.stringify({ source, line, totals }));
    }
    if (batch) await file.writeFile(batch);
  } finally { await file.close(); }
  return { evidence_sha256: await sha256(join(directory, source + ".ndjson")), source, release: manifest.release, sha256: manifest.sha256, boundary: manifest.boundary_sha256,
    raw: manifest.records, totals, reasons, regions, categories, elapsed_ms: Math.round(performance.now() - start) };
}
async function main() {
  const [osm, overture, ...extra] = process.argv.slice(2);
  if (!osm || !overture || extra.length) throw Error("Supply national OSM and Overture V3 manifests in that order");
  await mkdir(root, { recursive: true });
  const directory = await mkdtemp(join(root,"audit-eg-"));
  console.log(JSON.stringify({ directory }));
  const reports = [await audit(directory,"osm",osm), await audit(directory,"overture",overture)];
  await writeFile(join(directory,"report.json"),JSON.stringify(reports,null,2));
  console.log(JSON.stringify({ directory, completed: true }));
}
main().catch(error => { console.error(error); process.exitCode = 1; });
