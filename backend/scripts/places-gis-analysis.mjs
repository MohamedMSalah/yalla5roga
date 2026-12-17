// Internal offline helper for places_gis.py. Keep taxonomy and identity in the importer.
import { createReadStream } from "node:fs";
import { open } from "node:fs/promises";
import { createInterface } from "node:readline";
import { join } from "node:path";
import { cleanText, normalizedName, duplicateDecision } from "../src/services/places/import-normalization.ts";
import { normalizeOsm, TAG_KEYS } from "../src/services/places/osm.ts";
import { classifyOverture } from "../src/services/places/overture-taxonomy.ts";
import { providerPolicyIssue } from "../src/services/places/import-store.ts";

const lines = file => createInterface({ input: createReadStream(file), crlfDelay: Infinity });
const [source, raw, evidence, output] = process.argv.slice(2);
const supplement = source === "supplement";
const osm = source === "osm" || supplement;

// Analyze dimensions even when an earlier policy check stopped ingestion.
function analyze(r, region) {
  const tags = r.tags ?? {};
  const primary = cleanText(osm ? tags.name : r.names?.primary, 100);
  const ar = cleanText(osm ? tags["name:ar"] : r.names?.common?.ar, 100);
  const en = cleanText(osm ? tags["name:en"] : r.names?.common?.en, 100);
  const name = primary ?? ar ?? en;
  const lat = osm ? r.lat ?? r.center?.lat : r.latitude;
  const lon = osm ? r.lon ?? r.center?.lon : r.longitude;
  const coordinates = Number.isFinite(lon) && Number.isFinite(lat) && Math.abs(lat) <= 90 && Math.abs(lon) <= 180;
  const osmId = ["node", "way", "relation"].includes(r.type) && Number.isSafeInteger(r.id) && r.id > 0;
  const key = [...TAG_KEYS, "building", "highway", "place", "landuse", "office", "man_made"].find(k => tags[k]);
  // normalizeOsm validates identity, coordinates and name before mapping. Preserve
  // that precedence, including its handling of prefixed historical tags.
  const mapped = osm ? normalizeOsm(r, region)?.category_id ?? null : null;
  const taxonomy = osm ? null : classifyOverture(cleanText(r.basic_category), r.taxonomy ?? {});
  const category = mapped ?? taxonomy?.primary ?? null;
  const detail = osm ? (!osmId ? "invalid_id" : !name ? "missing_name" : !coordinates ? "invalid_point" :
    mapped ? "mapped" : TAG_KEYS.some(k => tags[k]) ? "unsupported_tag_value" : "no_primary_tag") :
    category ? "mapped" : taxonomy.secondary.length ? "alternate_only" :
    r.basic_category || r.taxonomy?.primary || r.taxonomy?.hierarchy?.length ? "unmapped" : "no_taxonomy";
  return {
    name, name_ar: ar, name_en: en, normalized_name: name ? normalizedName(name) : null,
    name_issue: !name ? "absent" : name.length < 2 || !normalizedName(name) ? "invalid" : null,
    fallback_name: !primary && !!name, latitude: lat, longitude: lon, coordinates,
    category, detail, token: osm ? key ? key + "=" + tags[key] : null : r.taxonomy?.primary ?? r.basic_category,
    brand: cleanText(osm ? tags.brand : r.brand?.names?.primary),
    brand_wikidata: osm ? tags["brand:wikidata"] : r.brand?.wikidata,
    confidence: r.confidence, operating_status: r.operating_status, address: osm ?
      tags["addr:full"] : r.addresses?.[0]?.freeform, locality: osm ? tags["addr:city"] : r.addresses?.[0]?.locality,
  };
}

async function stage() {
  const audit = supplement ? null : lines(evidence)[Symbol.asyncIterator]();
  const out = await open(join(output, source + ".diagnostics.ndjson"), "wx");
  let batch = "", line = 0;
  try {
    for await (const text of lines(raw)) {
      const { record: r, region } = JSON.parse(text);
      const id = String(r.id), type = r.type ?? "place";
      const entry = audit ? JSON.parse((await audit.next()).value) :
        {id,type,region,line:line+1,status:"NEEDS_REVIEW",
          reason:providerPolicyIssue("osm",r,[]) ?? "invalid_or_unmapped_osm"};
      if (entry.line !== ++line || entry.region !== region || entry.type !== type || String(entry.id) !== id)
        throw Error("Evidence identity mismatch at line " + line);
      const metrics = analyze(r, region);
      const c = entry.candidate;
      if (c && (c.source !== source || c.source_id !== id || c.source_type !== type || c.source_region !== region ||
          c.latitude !== metrics.latitude || c.longitude !== metrics.longitude || c.category_id !== metrics.category))
        throw Error("Candidate mismatch at line " + line);
      batch += JSON.stringify({ line, id, type, region, status: entry.status, reason: entry.reason, ...metrics }) + "\n";
      if (batch.length >= 262144) { await out.writeFile(batch); batch = ""; }
    }
    if (audit && !(await audit.next()).done) throw Error("Extra evidence");
    if (batch) await out.writeFile(batch);
  } finally { await out.close(); }
}

async function pairs() {
  const candidates = [];
  for await (const line of lines(raw)) candidates.push(JSON.parse(line).candidate);
  const out = await open(join(output, "matches.ndjson"), "wx");
  try {
    for await (const text of lines(evidence)) {
      const [i, j] = JSON.parse(text);
      const match = duplicateDecision(candidates[i], candidates[j]);
      if (match !== "distinct") await out.writeFile(JSON.stringify({ i, j, match }) + "\n");
    }
  } finally { await out.close(); }
}

if (source === "pairs") await pairs();
else if (osm || source === "overture") await stage();
else throw Error("Invalid provider");
