import assert from "node:assert/strict";
import test from "node:test";
import { parseReviewedGeography, reviewGeography } from "../src/services/places/reviewed-geography.js";

const digest = "a".repeat(64);
const polygon = { type: "Polygon", coordinates: [[[29, 29], [31, 29], [31, 31], [29, 31], [29, 29]]] };
const boundaries = {
  type: "FeatureCollection", country: "EG", source: "osm", extract_sha256: digest,
  snapshot_at: "2026-11-13T21:22:20Z", license: ["ODbL-1.0"], attribution: "© OpenStreetMap contributors",
  governorates: ["EG-ALX"], features: [{ type: "Feature", properties: {
    region: "EG-ALX", osm_relation_id: 3061846, osm_version: 27,
  }, geometry: polygon }],
};
const area = {
  governorate: "EG-ALX", object_type: "relation", external_id: 123,
  name_en: "Reviewed area", name_ar: "منطقة مراجعة", area_type: "district",
  review_note: "Verified physical district against independent administrative evidence",
};
const bundle = {
  schema_version: 1, country: "EG", governorates: ["EG-ALX"],
  boundaries: { path: "boundary.geojson", sha256: digest },
  area_report: { path: "geography.json", sha256: digest },
  areas: [area],
};
const report = {
  country: "EG", governorates: ["EG-ALX"], boundary_version: digest,
  areas: [{ object_type: "relation", external_id: 123, version: 7, governorates: ["EG-ALX"],
    geometry: polygon, reason: null }],
};

test("reviewed geography reuses the canonical boundary identity and OSM area evidence", () => {
  const result = parseReviewedGeography(bundle, boundaries, report);
  assert.equal(result.governorates[0]?.code, "EG-ALX");
  assert.equal(result.governorates[0]?.name_en, "Alexandria");
  assert.equal(result.governorates[0]?.source_version, "27");
  assert.equal(result.areas[0]?.external_id, "123");
  assert.equal(result.areas[0]?.source_version, "7");
  assert.equal(result.areas[0]?.normalized_name, "reviewed area");
});

test("reviewed geography rejects unverified, version-mismatched or out-of-scope area evidence", () => {
  assert.throws(() => parseReviewedGeography(bundle, boundaries, { ...report, boundary_version: "b".repeat(64) }), /report scope or version/);
  assert.throws(() => parseReviewedGeography(bundle, boundaries, { ...report, areas: [
    { ...report.areas[0], reason: "parent_governorate_does_not_cover_area" },
  ] }), /unique verified parent/);
  assert.throws(() => parseReviewedGeography({ ...bundle, areas: [{ ...area, governorate: "EG-GZ" }] }, boundaries, report),
    /outside the reviewed scope/);
});

test("reviewed geography rejects mismatched governorate identity and duplicate area selections", () => {
  assert.throws(() => parseReviewedGeography(bundle, { ...boundaries, features: [
    { ...boundaries.features[0], properties: { ...boundaries.features[0]!.properties, osm_relation_id: 4103336 }},
  ] }, report), /registered OSM relation/);
  assert.throws(() => parseReviewedGeography({ ...bundle, areas: [area, area] }, boundaries, report),
    /Duplicate reviewed area/);
});

test("reviewed reference writes are atomic, preserve IDs and retain curator names", {
  skip: process.env.YALLA_RUN_GEOGRAPHY_DATABASE_TEST !== "1",
}, async () => {
  const target = new URL(process.env.DATABASE_URL ?? "");
  assert.equal(target.hostname, "127.0.0.1");
  assert.equal(target.pathname, "/yalla_test_geography");
  const { prisma } = await import("../src/config/database.js");
  const rollback = new Error("Rollback reviewed geography fixture");
  try {
    await assert.rejects(prisma.$transaction(async tx => {
      const review = { ...parseReviewedGeography(bundle, boundaries, report), bundle_sha256: digest };
      const [beforePlaces, beforeUsers] = await Promise.all([tx.places.count(), tx.users.count()]);
      const preview = await reviewGeography(tx, review, false);
      assert.equal(preview.governorates[0]?.operation, "create");
      assert.equal(preview.areas[0]?.operation, "create");
      assert.equal(await tx.governorates.count({ where: { administrative_code: "EG-ALX" } }), 0);
      const applied = await reviewGeography(tx, review, true);
      assert.equal(applied.applied, true);
      const governorateId = applied.governorates[0]!.id!;
      const areaId = applied.areas[0]!.id!;
      await tx.areas.update({ where: { id: areaId }, data: { name_en: "Curator name" } });
      const repeated = await reviewGeography(tx, review, true);
      assert.deepEqual(repeated.governorates, [{ key: "EG-ALX", id: governorateId, operation: "preserve" }]);
      assert.deepEqual(repeated.areas, [{ key: "relation/123", id: areaId, operation: "preserve" }]);
      assert.equal((await tx.areas.findUniqueOrThrow({ where: { id: areaId } })).name_en, "Curator name");
      assert.equal(await tx.places.count(), beforePlaces);
      assert.equal(await tx.users.count(), beforeUsers);
      throw rollback;
    }), rollback);
    assert.equal(await prisma.governorates.count({ where: { administrative_code: "EG-ALX" } }), 0);
  } finally {
    await prisma.$disconnect();
  }
});
