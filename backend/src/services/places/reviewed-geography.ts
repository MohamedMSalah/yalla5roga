import { createHash } from "node:crypto";
import { readFile } from "node:fs/promises";
import { dirname, resolve } from "node:path";
import type { Prisma } from "@prisma/client";
import { z } from "zod";
import { egyptGovernorates, isEgyptGovernorateCode } from "../../config/egypt-governorates.js";
import { normalizedName } from "./import-normalization.js";
import { boundariesSchema, geometry } from "./source-artifact.js";

const checksum = z.string().regex(/^[0-9a-f]{64}$/);
const code = z.string().refine(isEgyptGovernorateCode);
const sourceFile = z.strictObject({ path: z.string().trim().min(1), sha256: checksum });
const sourceType = z.enum(["way", "relation"]);
const sourceId = z.number().int().positive().max(Number.MAX_SAFE_INTEGER);
const names = z.string().trim().min(1).max(150).refine(value => normalizedName(value).length > 0);
const areaReview = z.strictObject({
  governorate: code, object_type: sourceType, external_id: sourceId, name_en: names, name_ar: names,
  area_type: z.enum(["district", "neighborhood", "locality", "settlement", "other"]),
  review_note: z.string().trim().min(1).max(1000),
});
const approvedBundle = z.strictObject({
  schema_version: z.literal(1), country: z.literal("EG"), governorates: z.array(code).min(1),
  boundaries: sourceFile, area_report: sourceFile.optional(), areas: z.array(areaReview).default([]),
});
const evidenceBoundary = boundariesSchema.extend({
  country: z.literal("EG"), source: z.literal("osm"), extract_sha256: checksum,
  snapshot_at: z.iso.datetime(), governorates: z.array(code),
  license: z.tuple([z.literal("ODbL-1.0")]), attribution: z.literal("© OpenStreetMap contributors"),
  features: z.array(z.object({
    type: z.literal("Feature"), geometry,
    properties: z.object({ region: code, osm_relation_id: sourceId, osm_version: sourceId }),
  })),
});
const areaReport = z.object({
  country: z.literal("EG"), governorates: z.array(code), boundary_version: checksum,
  areas: z.array(z.object({
    object_type: z.enum(["way", "relation", "node"]), external_id: sourceId,
    version: sourceId, geometry: geometry.nullable(), governorates: z.array(code),
    reason: z.string().nullable(),
  })),
});
const byCode = new Map(egyptGovernorates.map(row => [row.code, row]));
const sameScope = (left: string[], right: string[]) => left.length === right.length &&
  new Set(left).size === left.length && left.every(region => right.includes(region));
const identity = (row: { object_type: string; external_id: number | string }) => row.object_type + "/" + row.external_id;

export function parseReviewedGeography(review: unknown, source: unknown, report?: unknown) {
  const bundle = approvedBundle.parse(review);
  const boundary = evidenceBoundary.parse(source);
  if (!sameScope(bundle.governorates, boundary.governorates) ||
      !sameScope(boundary.features.map(feature => feature.properties.region), bundle.governorates)) {
    throw new Error("Governorate boundary evidence does not match the exact review scope");
  }
  const governorates = boundary.features.map(feature => {
    const { region, osm_relation_id, osm_version } = feature.properties;
    const row = byCode.get(region)!;
    if (row.osmRelationId !== osm_relation_id) throw new Error("Governorate evidence does not use the registered OSM relation: " + region);
    return { code: region, name_en: row.nameEn, name_ar: row.nameAr, normalized_name: normalizedName(row.nameEn),
      aliases: row.aliases, object_type: "relation" as const, external_id: String(osm_relation_id),
      source_version: String(osm_version), geometry: feature.geometry };
  });
  const areas = [];
  const reviewedAreaIds = new Set<string>();
  const reviewedAreaNames = new Set<string>();
  if (bundle.areas.length) {
    const evidence = areaReport.parse(report);
    if (evidence.boundary_version !== boundary.extract_sha256 || !sameScope(evidence.governorates, bundle.governorates)) {
      throw new Error("Reviewed area report scope or version differs from governorate evidence");
    }
    const sourceAreas = new Map<string, (typeof evidence.areas)[number]>();
    for (const candidate of evidence.areas) {
      const key = identity(candidate);
      if (sourceAreas.has(key)) throw new Error("Duplicate area source identity in evidence: " + key);
      sourceAreas.set(key, candidate);
    }
    for (const area of bundle.areas) {
      const key = identity(area);
      const normalized_name = normalizedName(area.name_en);
      const nameKey = area.governorate + "/" + normalized_name;
      if (reviewedAreaIds.has(key) || reviewedAreaNames.has(nameKey)) throw new Error("Duplicate reviewed area: " + key);
      reviewedAreaIds.add(key);
      reviewedAreaNames.add(nameKey);
      if (!bundle.governorates.includes(area.governorate)) throw new Error("Area is outside the reviewed scope: " + key);
      const candidate = sourceAreas.get(key);
      if (!candidate?.geometry || candidate.reason !== null ||
          !sameScope(candidate.governorates, [area.governorate])) {
        throw new Error("Area evidence requires a unique verified parent and boundary: " + key);
      }
      areas.push({ ...area, external_id: String(area.external_id), normalized_name,
        source_version: String(candidate.version), geometry: candidate.geometry });
    }
  }
  return { governorates, areas, source: { boundary_version: boundary.extract_sha256,
    snapshot_at: boundary.snapshot_at, license: boundary.license[0], attribution: boundary.attribution } };
}

export async function readReviewedGeography(path: string, approvedSha?: string) {
  const bytes = await readFile(path);
  const bundleSha = createHash("sha256").update(bytes).digest("hex");
  if (approvedSha && checksum.parse(approvedSha) !== bundleSha) throw new Error("Reviewed geography bundle checksum mismatch");
  const bundle = approvedBundle.parse(JSON.parse(bytes.toString("utf8")));
  const verified = async (file: z.infer<typeof sourceFile>) => {
    const buffer = await readFile(resolve(dirname(path), file.path));
    if (createHash("sha256").update(buffer).digest("hex") !== file.sha256) {
      throw new Error("Reviewed geography evidence checksum mismatch");
    }
    return JSON.parse(buffer.toString("utf8")) as unknown;
  };
  const [boundary, report] = await Promise.all([
    verified(bundle.boundaries), bundle.area_report ? verified(bundle.area_report) : undefined,
  ]);
  return { ...parseReviewedGeography(bundle, boundary, report), bundle_sha256: bundleSha };
}

type Review = Awaited<ReturnType<typeof readReviewedGeography>>;
type NewArea = Review["areas"][number];
type Transaction = Prisma.TransactionClient;
type Item = { key: string; operation: "create" | "preserve" | "withhold"; reason?: string; id?: string };

async function newAreaIssue(tx: Transaction, area: NewArea, governorateId: string | undefined,
  reviewedParent: Review["governorates"][number], bundle: Review["areas"]) {
  const contenders = bundle.filter(candidate => candidate.governorate === area.governorate && candidate !== area);
  const [row] = await tx.$queryRaw<{ issue: string | null }[]>`
    WITH proposed AS (SELECT ST_GeomFromGeoJSON(${JSON.stringify(area.geometry)}::jsonb) AS geom),
    parent AS (SELECT coalesce(
      (SELECT boundary FROM governorates WHERE id=${governorateId ?? null}::uuid),
      ST_GeomFromGeoJSON(${JSON.stringify(reviewedParent.geometry)}::jsonb)) AS geom)
    SELECT CASE
      WHEN ST_SRID(proposed.geom) <> 4326 OR ST_IsEmpty(proposed.geom) OR NOT ST_IsValid(proposed.geom)
        THEN 'invalid_area_geometry'
      WHEN NOT ST_Covers(parent.geom, proposed.geom) THEN 'area_outside_governorate'
      WHEN EXISTS (SELECT FROM areas existing WHERE existing.governorate_id=${governorateId ?? null}::uuid
        AND existing.status='verified' AND existing.boundary && proposed.geom
        AND (ST_Equals(existing.boundary,proposed.geom) OR ST_Overlaps(existing.boundary,proposed.geom)))
        THEN 'existing_area_boundary_conflict'
      WHEN EXISTS (
        SELECT FROM jsonb_array_elements(${JSON.stringify(contenders.map(candidate => candidate.geometry))}::jsonb) AS peer(value),
        LATERAL (SELECT ST_GeomFromGeoJSON(peer.value) AS geom) AS other
        WHERE ST_IsValid(other.geom)
          AND (ST_Equals(other.geom,proposed.geom) OR ST_Overlaps(other.geom,proposed.geom)))
        THEN 'reviewed_area_boundary_conflict'
      ELSE NULL END AS issue FROM proposed CROSS JOIN parent`;
  return row?.issue;
}

export async function reviewGeography(tx: Transaction, review: Review, apply: boolean) {
  const country = await tx.countries.findUniqueOrThrow({ where: { iso2: "EG", is_active: true },
    select: { id: true, default_timezone: true } });
  const governorates: Item[] = [];
  const areas: Item[] = [];
  for (const candidate of review.governorates) {
    const neighbors = review.governorates.filter(row => row.code !== candidate.code).map(row => row.geometry);
    const relation = { provider: "osm", object_type: candidate.object_type, external_id: candidate.external_id };
    const source = await tx.governorate_sources.findUnique({ where: { provider_object_type_external_id: relation },
      select: { governorates_ref: { select: { id: true, country_id: true, administrative_code: true } } } });
    const [row] = await tx.$queryRaw<{ id: string | null; usable: boolean; issue: string | null }[]>`
      WITH incoming AS (SELECT ST_GeomFromGeoJSON(${JSON.stringify(candidate.geometry)}::jsonb) AS geom)
      SELECT g.id, coalesce(g.status='verified' AND g.boundary IS NOT NULL,false) AS usable,
        CASE
          WHEN ST_SRID(incoming.geom)<>4326 OR ST_IsEmpty(incoming.geom) OR NOT ST_IsValid(incoming.geom)
            THEN 'invalid_governorate_geometry'
          WHEN c.boundary IS NOT NULL AND NOT ST_Covers(c.boundary,incoming.geom)
            THEN 'governorate_outside_country'
          WHEN g.id IS NULL AND EXISTS (
            SELECT FROM jsonb_array_elements(${JSON.stringify(neighbors)}::jsonb) AS peer(value),
            LATERAL (SELECT ST_GeomFromGeoJSON(peer.value) AS geom) AS other
            WHERE ST_IsValid(other.geom) AND NOT ST_Touches(other.geom,incoming.geom)
              AND ST_Intersects(other.geom,incoming.geom)) THEN 'reviewed_governorate_boundary_conflict'
          WHEN g.id IS NULL AND EXISTS (SELECT FROM governorates d WHERE d.country_id=c.id
            AND d.normalized_name=${candidate.normalized_name}) THEN 'governorate_name_collision'
          WHEN g.id IS NULL AND EXISTS (SELECT FROM governorates d WHERE d.country_id=c.id AND d.status='verified'
            AND d.boundary && incoming.geom AND NOT ST_Touches(d.boundary,incoming.geom)
            AND ST_Intersects(d.boundary,incoming.geom)) THEN 'governorate_boundary_collision'
          ELSE NULL END AS issue
      FROM countries c CROSS JOIN incoming LEFT JOIN governorates g
        ON g.country_id=c.id AND g.administrative_code=${candidate.code}
      WHERE c.id=${country.id}::uuid`;
    const match = source?.governorates_ref;
    const sourceConflict = match && (match.country_id !== country.id || match.administrative_code !== candidate.code ||
      match.id !== row?.id);
    const reason = sourceConflict ? "governorate_source_identity_conflict" : row?.issue ||
      (row?.id && !row.usable ? "existing_governorate_requires_curator_review" : null);
    governorates.push({ key: candidate.code, id: row?.id ?? undefined,
      operation: reason ? "withhold" : row?.id ? "preserve" : "create", ...(reason ? { reason } : {}) });
  }

  for (const candidate of review.areas) {
    const key = identity(candidate);
    const parent = governorates.find(item => item.key === candidate.governorate)!;
    const proposedParent = review.governorates.find(item => item.code === candidate.governorate)!;
    const relation = { provider: "osm", object_type: candidate.object_type, external_id: candidate.external_id };
    const source = await tx.area_sources.findUnique({ where: { provider_object_type_external_id: relation },
      select: { areas_ref: { select: { id: true, governorate_id: true } } } });
    const existing = source?.areas_ref;
    const nameCollision = parent.id && !existing && await tx.areas.findUnique({
      where: { governorate_id_normalized_name: { governorate_id: parent.id, normalized_name: candidate.normalized_name } },
      select: { id: true },
    });
    const reason = parent.operation === "withhold" ? "parent_governorate_requires_curator_review" :
      existing && existing.governorate_id !== parent.id ? "area_source_identity_conflict" :
      nameCollision ? "area_name_collision_requires_identity_review" :
      existing ? null : await newAreaIssue(tx, candidate, parent.id, proposedParent, review.areas);
    areas.push({ key, id: existing?.id, operation: reason ? "withhold" : existing ? "preserve" : "create",
      ...(reason ? { reason } : {}) });
  }

  const result = { bundle_sha256: review.bundle_sha256, governorates, areas, applied: false };
  if (!apply || [...governorates, ...areas].some(item => item.operation === "withhold")) return result;
  const provenance = (candidate: { object_type: string; external_id: string; source_version: string; review_note?: string }) => ({
    provider: "osm", object_type: candidate.object_type, external_id: candidate.external_id,
    source_version: candidate.source_version, license: review.source.license, attribution: review.source.attribution,
    evidence: { snapshot_at: review.source.snapshot_at, boundary_version: review.source.boundary_version,
      bundle_sha256: review.bundle_sha256, uri: "https://www.openstreetmap.org/" + identity(candidate),
      ...(candidate.review_note ? { review_note: candidate.review_note } : {}) },
    last_synced_at: new Date(),
  });
  for (const item of governorates.filter(item => item.operation === "create")) {
    const candidate = review.governorates.find(row => row.code === item.key)!;
    const [inserted] = await tx.$queryRaw<{ id: string }[]>`
      WITH input AS (SELECT ST_Multi(ST_GeomFromGeoJSON(${JSON.stringify(candidate.geometry)}::jsonb)) AS geom)
      INSERT INTO governorates (country_id,name_en,name_ar,normalized_name,administrative_code,timezone,boundary,
        center_latitude,center_longitude,status)
      SELECT ${country.id}::uuid,${candidate.name_en},${candidate.name_ar},${candidate.normalized_name},${candidate.code},
        ${country.default_timezone},geom,ST_Y(ST_PointOnSurface(geom)),ST_X(ST_PointOnSurface(geom)),'verified'
      FROM input RETURNING id`;
    item.id = inserted!.id;
    await tx.governorate_sources.create({ data: { governorate_id: item.id, ...provenance(candidate) } });
    await tx.governorate_aliases.createMany({ skipDuplicates: true, data: [
      ...[candidate.name_en, ...candidate.aliases].map(name => ({ name, locale: "en" })),
      { name: candidate.name_ar, locale: "ar" },
    ].map(row => ({ ...row, normalized_name: normalizedName(row.name), governorate_id: inserted!.id })) });
  }
  for (const item of areas.filter(item => item.operation === "create")) {
    const candidate = review.areas.find(row => identity(row) === item.key)!;
    const parentId = governorates.find(governorate => governorate.key === candidate.governorate)!.id!;
    const [inserted] = await tx.$queryRaw<{ id: string }[]>`
      WITH input AS (SELECT ST_Multi(ST_GeomFromGeoJSON(${JSON.stringify(candidate.geometry)}::jsonb)) AS geom)
      INSERT INTO areas (governorate_id,name_en,name_ar,normalized_name,area_type,boundary,
        center_latitude,center_longitude,status)
      SELECT ${parentId}::uuid,${candidate.name_en},${candidate.name_ar},${candidate.normalized_name},
        ${candidate.area_type}::areas_area_type,geom,ST_Y(ST_PointOnSurface(geom)),ST_X(ST_PointOnSurface(geom)),'verified'
      FROM input RETURNING id`;
    item.id = inserted!.id;
    await tx.area_sources.create({ data: { area_id: item.id, ...provenance(candidate) } });
    await tx.area_aliases.createMany({ data: [
      { area_id: item.id, name: candidate.name_en, normalized_name: candidate.normalized_name, locale: "en" },
      { area_id: item.id, name: candidate.name_ar, normalized_name: normalizedName(candidate.name_ar), locale: "ar" },
    ] });
  }
  return { ...result, applied: true };
}
