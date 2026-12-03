import { createHash } from "node:crypto";
import { createReadStream } from "node:fs";
import { open, readFile, stat } from "node:fs/promises";
import { dirname, resolve } from "node:path";
import { createInterface } from "node:readline";
import { z } from "zod";
import { isEgyptGovernorateCode } from "../../config/egypt-governorates.js";
import { insideBoundary } from "./import-normalization.js";
import type { PrimarySource } from "../../cli/places-sync-options.js";
import { egyptGovernorates } from "../../config/egypt-governorates.js";

const checksum = z.string().regex(/^[0-9a-f]{64}$/);
const region = z.string().refine(isEgyptGovernorateCode, "Unknown Egyptian governorate code");
const reviewableLicenses = ["ODbL-1.0", "CDLA-Permissive-2.0", "CC0-1.0", "Apache-2.0"] as const;
const timestamp = z.iso.datetime({ offset: true });
const position = z.tuple([z.number().min(-180).max(180), z.number().min(-90).max(90)]);
const ring = z.array(position).min(4).refine(points => points[0]![0] === points.at(-1)![0] &&
  points[0]![1] === points.at(-1)![1], "Polygon rings must be closed");
const polygon = z.array(ring).min(1);
export const geometry = z.discriminatedUnion("type", [
  z.object({ type: z.literal("Polygon"), coordinates: polygon }),
  z.object({ type: z.literal("MultiPolygon"), coordinates: z.array(polygon).min(1) }),
]);
export const boundariesSchema = z.object({
  type: z.literal("FeatureCollection"), crs: z.never().optional(),
  country: z.literal("EG").optional(), governorates: z.array(region).optional(), extract_sha256: checksum.optional(),
  snapshot_at: timestamp.optional(),
  features: z.array(z.object({ type: z.literal("Feature"), properties: z.object({ region,
    osm_relation_id: z.number().int().positive().optional(), osm_version: z.number().int().positive().optional(),
  }), geometry })),
});
export type SourceBoundary = z.infer<typeof boundariesSchema>;

export const placeManifestSchema = z.object({
  schema_version: z.literal(3), format: z.literal("ndjson"), source: z.enum(["osm", "overture"]),
  complete: z.literal(true), country: z.literal("EG"), upstream_scope: z.enum(["egypt", "global"]),
  governorates: z.array(region).min(1), records: z.record(region, z.number().int().nonnegative()),
  path: z.string().trim().min(1), boundary_path: z.string().trim().min(1),
  sha256: checksum, boundary_sha256: checksum, upstream_sha256: checksum.optional(),
  boundary_version: checksum, release: z.string().trim().min(1).max(160), snapshot_at: timestamp.optional(),
  release_date: z.iso.date().optional(),
  fetched_at: timestamp, generated_at: timestamp, url: z.url({ protocol: /^https$/ }),
  dataset: z.string().trim().min(1), extraction_parameters: z.record(z.string(), z.json()),
  license: z.array(z.enum(reviewableLicenses)).min(1), attribution: z.string().trim().min(1),
  producer_version: z.string().trim().min(1),
}).superRefine((manifest, context) => {
  const problem = (field: string, message: string) => context.addIssue({ code: "custom", path: [field], message });
  if (new Set(manifest.governorates).size !== manifest.governorates.length ||
    Object.keys(manifest.records).length !== manifest.governorates.length ||
    manifest.governorates.some(code => !Object.hasOwn(manifest.records, code))) {
    problem("records", "Record counts must cover exactly the declared governorates");
  }
  if (Date.parse(manifest.generated_at) < Date.parse(manifest.fetched_at) ||
    (manifest.snapshot_at && Date.parse(manifest.snapshot_at) > Date.parse(manifest.generated_at))) {
    problem("generated_at", "Artifact dates are inconsistent");
  }
  if (Object.keys(manifest.extraction_parameters).length === 0) problem("extraction_parameters", "Extraction parameters are required");
  const url = URL.parse(manifest.url);
  if (!url) return;
  if (url.username || url.password) problem("url", "Upstream URLs must not carry credentials");
  if (manifest.source === "osm") {
    if (!manifest.snapshot_at || manifest.release !== manifest.snapshot_at || !manifest.upstream_sha256 ||
      manifest.boundary_version !== manifest.upstream_sha256 || manifest.upstream_scope !== "egypt" ||
      manifest.license.length !== 1 || manifest.license[0] !== "ODbL-1.0") {
      problem("release", "OSM requires a checksum-linked Egypt snapshot and the ODbL license");
    }
  } else if (!/^\d{4}-\d{2}-\d{2}\.\d+$/.test(manifest.release) || !url.pathname.split("/").includes(manifest.release) ||
    manifest.upstream_scope !== "global" || (manifest.release_date && manifest.release_date !== manifest.release.split(".")[0])) {
    problem("release", "Overture upstream path must contain the declared stable release");
  }
});
export type PlaceManifest = z.infer<typeof placeManifestSchema>;

export async function sha256(path: string) {
  const hash = createHash("sha256");
  for await (const chunk of createReadStream(path)) hash.update(chunk);
  return hash.digest("hex");
}

const envelopeSchema = z.object({ region, record: z.record(z.string(), z.unknown()) });
export type ArtifactEnvelope = z.infer<typeof envelopeSchema>;

function coordinates(source: PrimarySource, record: ArtifactEnvelope["record"]) {
  return position.safeParse(source === "osm" ? [record.lon, record.lat] : [record.longitude, record.latitude]);
}

export async function readSourceArtifact(manifestPath: string, source: PrimarySource, requested: readonly string[]) {
  const manifest = placeManifestSchema.parse(JSON.parse(await readFile(manifestPath, "utf8")));
  if (manifest.source !== source || manifest.governorates.length !== requested.length ||
    !requested.every(code => manifest.governorates.includes(code))) {
    throw new Error("Source manifest does not match the exact requested source and governorates");
  }
  const path = resolve(dirname(manifestPath), manifest.path);
  const boundaryPath = resolve(dirname(manifestPath), manifest.boundary_path);
  const [boundaryBytes, contentSha, attributes] = await Promise.all([readFile(boundaryPath), sha256(path), stat(path)]);
  const boundarySha = createHash("sha256").update(boundaryBytes).digest("hex");
  if (contentSha !== manifest.sha256 || boundarySha !== manifest.boundary_sha256) throw new Error("Source artifact checksum mismatch");
  const boundary = boundariesSchema.parse(JSON.parse(boundaryBytes.toString("utf8")));
  const boundaryCodes = new Set(boundary.features.map(feature => feature.properties.region));
  if (boundary.features.length !== requested.length || !requested.every(code => boundaryCodes.has(code))) {
    throw new Error("Boundary artifact must contain each requested governorate exactly once");
  }
  if ((boundary.extract_sha256 && boundary.extract_sha256 !== manifest.boundary_version) ||
      (boundary.snapshot_at && manifest.source === "osm" && boundary.snapshot_at !== manifest.snapshot_at) ||
      (boundary.governorates && (boundary.governorates.length !== requested.length ||
        !requested.every(code => boundary.governorates?.includes(code)))) ||
      boundary.features.some(({ properties }) => properties.osm_relation_id &&
        !egyptGovernorates.some(entry => entry.code === properties.region && entry.osmRelationId === properties.osm_relation_id))) {
    throw new Error("Boundary artifact provenance does not match the manifest and governorate registry");
  }
  const geographicReport = z.object({ geographic_report: z.string().min(1), geographic_report_sha256: checksum })
    .partial().parse(manifest.extraction_parameters);
  if (Boolean(geographicReport.geographic_report) !== Boolean(geographicReport.geographic_report_sha256)) {
    throw new Error("Geographic report path and checksum must be supplied together");
  }
  if (geographicReport.geographic_report &&
    await sha256(resolve(dirname(manifestPath), geographicReport.geographic_report)) !== geographicReport.geographic_report_sha256) {
    throw new Error("Geographic report checksum mismatch");
  }
  const byRegion = new Map(boundary.features.map(feature => {
    const { geometry } = feature;
    let west = Infinity, east = -Infinity, south = Infinity, north = -Infinity;
    const polygons = geometry.type === "Polygon" ? [geometry.coordinates] : geometry.coordinates;
    for (const rings of polygons) for (const [lng, lat] of rings[0]!) {
      west = Math.min(west, lng); east = Math.max(east, lng);
      south = Math.min(south, lat); north = Math.max(north, lat);
    }
    return [feature.properties.region, (lng: number, lat: number) => lng >= west && lng <= east && lat >= south && lat <= north &&
      insideBoundary(lng, lat, geometry)] as const;
  }));
  async function* records(signal?: AbortSignal) {
    const file = await open(path);
    const current = await file.stat();
    if (attributes.ino !== current.ino || attributes.size !== current.size || attributes.mtimeMs !== current.mtimeMs) {
      await file.close();
      throw new Error("Source artifact changed after verification");
    }
    const lines = createInterface({ input: file.createReadStream({ autoClose: false }), crlfDelay: Infinity });
    let line = 0;
    try {
      for await (const text of lines) {
        signal?.throwIfAborted();
        line++;
        let envelope: ArtifactEnvelope;
        try { envelope = envelopeSchema.parse(JSON.parse(text)); }
        catch { throw new Error(`Invalid source artifact record at line ${line}`); }
        yield { line, envelope };
      }
    } finally {
      lines.close();
      await file.close();
    }
  }

  async function verifyRecords(signal?: AbortSignal) {
    const actual = new Map(requested.map(code => [code, 0]));
    for await (const { line, envelope } of records(signal)) {
      const covers = byRegion.get(envelope.region);
      const point = coordinates(source, envelope.record);
      if (!covers || !point.success || !covers(...point.data)) {
        throw new Error(`Source record outside its declared governorate or invalid coordinates at line ${line}`);
      }
      for (const [other, coversOther] of byRegion) if (other !== envelope.region && coversOther(...point.data)) {
        throw new Error(`Source record has ambiguous governorate ownership at line ${line}`);
      }
      actual.set(envelope.region, actual.get(envelope.region)! + 1);
    }
    if (requested.some(code => manifest.records[code] !== actual.get(code))) throw new Error("Manifest record count mismatch");
  }
  return { manifest, boundary, path, bytes: attributes.size + boundaryBytes.byteLength, records, verifyRecords };
}
