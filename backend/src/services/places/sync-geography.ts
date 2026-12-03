import type { prisma } from "../../config/database.js";
import type { SourceBoundary } from "./source-artifact.js";

export async function verifyArtifactGeometries(db: typeof prisma, boundary: SourceBoundary) {
  const invalid = await db.$queryRaw<{ code: string; reason: string }[]>`
    WITH features AS (
      SELECT feature->'properties'->>'region' AS code, ST_GeomFromGeoJSON(feature->'geometry') AS geom
      FROM jsonb_array_elements(${JSON.stringify(boundary.features)}::jsonb) AS feature
    ) SELECT code, ST_IsValidReason(geom) AS reason FROM features
      WHERE ST_SRID(geom)<>4326 OR ST_IsEmpty(geom) OR NOT ST_IsValid(geom)`;
  if (invalid.length) throw new Error(`Invalid governorate artifact geometry: ${invalid.map(row => `${row.code} (${row.reason})`).join(", ")}`);
}

export async function syncGeography(db: typeof prisma, countryId: string, codes: string[]) {
  const [regions, areas, overlaps] = await Promise.all([
    db.$queryRaw<Array<{ id: string; code: string; verified: boolean; boundary: boolean }>>`
      SELECT id,administrative_code AS code,status='verified' AS verified,boundary IS NOT NULL AS boundary
      FROM governorates WHERE country_id=${countryId}::uuid AND administrative_code=ANY(${codes}::text[])`,
    db.$queryRaw<Array<{ governorate: string; id: string; name: string; status: string; boundary: boolean }>>`
      SELECT g.administrative_code AS governorate,a.id,a.name_en AS name,a.status::text,a.boundary IS NOT NULL AS boundary
      FROM areas a JOIN governorates g ON g.id=a.governorate_id
      WHERE g.country_id=${countryId}::uuid AND g.administrative_code=ANY(${codes}::text[])
      ORDER BY g.administrative_code,a.id`,
    db.$queryRaw<Array<{ governorate: string; left: string; right: string; relation: string }>>`
      SELECT g.administrative_code AS governorate,a.id AS "left",b.id AS "right",
        CASE WHEN ST_Equals(a.boundary,b.boundary) THEN 'duplicate'
             WHEN ST_Covers(a.boundary,b.boundary) OR ST_Covers(b.boundary,a.boundary) THEN 'nested'
             ELSE 'overlap' END AS relation
      FROM governorates g JOIN areas a ON a.governorate_id=g.id
      JOIN areas b ON b.governorate_id=g.id AND a.id<b.id AND a.boundary && b.boundary
      WHERE g.country_id=${countryId}::uuid AND g.administrative_code=ANY(${codes}::text[])
        AND a.status='verified' AND b.status='verified' AND ST_Intersects(a.boundary,b.boundary)
        AND NOT ST_Touches(a.boundary,b.boundary) ORDER BY g.administrative_code,a.id,b.id`,
  ]);
  const verified = new Map(regions.filter(row => row.verified && row.boundary).map(row => [row.code, row.id]));
  const report = {
    governorates: codes.map(code => {
      const row = regions.find(candidate => candidate.code === code);
      return { code, verified: verified.has(code), reason: !row ? "missing_governorate" :
        !row.verified ? "unverified_governorate" : !row.boundary ? "missing_governorate_boundary" : null };
    }),
    areas: areas.map(area => ({ ...area, reason: !area.boundary ? "missing_area_boundary" :
      area.status !== "verified" ? "unverified_area" : null })),
    overlaps,
  };
  return { verified, report };
}
