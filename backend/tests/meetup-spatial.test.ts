import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import type { Prisma } from "@prisma/client";
import { prisma } from "../src/config/database.js";
import { MeetupSpatialRepository, type ReachableGeometry } from "../src/repositories/meetups/meetup-spatial.repository.js";
import { MeetupCandidateFilterService } from "../src/services/meetups/meetup-candidate-filter.service.js";
import { defaultMeetupPreferences } from "../src/types/meetups/meetup-preferences.js";
import { isolatedDatabase } from "./support/isolated-database.js";
import { createFixturePlaces } from "./support/meetups-v2-fixtures.js";

function ring(west: number, south: number, east: number, north: number): [number, number][] {
  return [[west, south], [east, south], [east, north], [west, north], [west, south]];
}

function rectangle(west: number, south: number, east: number, north: number): ReachableGeometry {
  return { type: "Polygon", coordinates: [ring(west, south, east, north)] };
}

test("invalid Valhalla contour inputs fail safely before a PostGIS query", async () => {
  const repository = new MeetupSpatialRepository();
  const tx = { $queryRaw: () => assert.fail("invalid coordinates must never reach PostGIS") } as unknown as Prisma.TransactionClient;
  assert.equal(await repository.intersect(tx, []), null);
  for (const input of [[], [{ type: "LineString", coordinates: [[31, 30], [32, 30]] }],
    [rectangle(31, 30, 32, 91)], [{ type: "Polygon", coordinates: [[[31, 30], [32, 30], [32, 31], [31, 31]]] }]]) {
    await assert.rejects(repository.intersect(tx, [input]), { code: "MEETUP_INVALID_REACHABLE_GEOMETRY" });
  }
});

test("PostGIS intersects six independent contours, keeping holes and detached components", { skip: !isolatedDatabase }, async () => {
  const repository = new MeetupSpatialRepository();
  const west = { type: "Polygon", coordinates: [ring(30, 29, 31, 31), ring(30.2, 29.4, 30.4, 29.8)] };
  const east = rectangle(31.5, 29, 32.5, 31);
  const wide = rectangle(29, 28, 33, 32);
  const { shared: geometry, regions } = await repository.resolve(prisma, [[west, east], [wide], [wide], [wide], [wide], [wide]]);
  assert.equal(regions.length, 6);
  assert.equal(regions[0]?.type, "MultiPolygon");
  assert.ok(geometry);
  assert.equal(geometry.type, "MultiPolygon");
  const [result] = await prisma.$queryRaw<Array<{ valid: boolean; pieces: number; hole: boolean; gap: boolean; edge: boolean }>>`
    WITH shared AS (SELECT ST_GeomFromGeoJSON(${JSON.stringify(geometry)}) AS g)
    SELECT ST_IsValid(g) AS valid, ST_NumGeometries(g) AS pieces,
      NOT ST_Covers(g, ST_SetSRID(ST_MakePoint(30.3,29.6),4326)) AS hole,
      NOT ST_Covers(g, ST_SetSRID(ST_MakePoint(31.25,30),4326)) AS gap,
      ST_Covers(g, ST_SetSRID(ST_MakePoint(31,30),4326)) AS edge FROM shared
  `;
  assert.deepEqual(result, { valid: true, pieces: 2, hole: true, gap: true, edge: true });
  assert.equal(await repository.intersect(prisma, [[west], [east]]), null);
  assert.equal(await repository.intersect(prisma, [[east], [rectangle(32.5, 29, 33, 31)]]), null);
  const bowTie = { type: "Polygon", coordinates: [[[31, 29], [32, 30], [31, 30], [32, 29], [31, 29]]] };
  assert.equal((await repository.intersect(prisma, [[bowTie]]))?.type, "MultiPolygon");
  const collapsed = { type: "Polygon", coordinates: [[[31, 30], [32, 30], [33, 30], [31, 30]]] };
  await assert.rejects(repository.intersect(prisma, [[collapsed]]), { code: "MEETUP_INVALID_REACHABLE_GEOMETRY" });
});

test("spatial candidate discovery applies exact coverage and hierarchical filters across branches", { skip: !isolatedDatabase }, async () => {
  const catalog = new MeetupCandidateFilterService();
  const stamp = randomUUID();
  const id = () => randomUUID();
  const west = id(), boundary = id(), east = id(), outside = id(), hole = id();
  const inactive = id(), closed = id(), permanentlyClosed = id(), prohibited = id();
  const rollback = new Error("rollback isolated spatial fixtures");
  await assert.rejects(prisma.$transaction(async tx => {
    const country = await tx.countries.findUniqueOrThrow({ where: { iso2: "EG" } });
    const category = `bar-${stamp}`;
    await tx.place_categories.create({ data: { id: category, name_en: "Prohibited fixture", name_ar: "اختبار",
      category_group_id: "activities", icon_key: "test", map_pin_asset_key: "test" } });
    const giza = { search_region_id: "EG-TESTWEST", district: `${stamp}-Dokki` };
    const cairo = { search_region_id: "EG-TESTEAST", district: `${stamp}-Agouza` };
    await createFixturePlaces(tx, [
      { id: west, latitude: 30.02, longitude: 31.11, ...giza, price_level: "budget" },
      { id: boundary, latitude: 30.02, longitude: 31.2, ...giza, district: `${stamp}-Mohandessin` },
      { id: east, latitude: 30.02, longitude: 31.24, ...cairo, price_level: "moderate" },
      { id: outside, latitude: 30.04, longitude: 31.19, ...giza },
      { id: hole, latitude: 30.01, longitude: 31.16, ...giza },
      { id: inactive, latitude: 30.02, longitude: 31.15, ...giza, is_active: false },
      { id: closed, latitude: 30.02, longitude: 31.15, ...giza, status: "temporarily_closed" },
      { id: permanentlyClosed, latitude: 30.02, longitude: 31.15, ...giza, is_active: false },
      { id: prohibited, latitude: 30.02, longitude: 31.15, ...giza, category_id: category },
    ].map(row => ({ name: `${stamp}-${row.id}`, ...row })));
    await tx.places.update({ where: { id: permanentlyClosed }, data: { operational_status: "permanently_closed" } });
    const brand = await tx.brands.create({ data: { name: stamp, normalized_name: stamp,
      identity_key: `fixture:${stamp}`, verification_status: "verified" } });
    await tx.brand_markets.create({ data: { brand_id: brand.id, country_id: country.id } });
    await tx.places.updateMany({ where: { id: { in: [west, east] } }, data: { brand_id: brand.id } });
    await tx.place_rating_statistics.create({ data: { place_id: west, rating_sum: 47, rating_count: 10,
      four_star_count: 3, five_star_count: 7 } });
    const [westRegion, eastRegion] = await Promise.all([giza, cairo].map(region => tx.governorates.findFirstOrThrow({
      where: { country_id: country.id, administrative_code: region.search_region_id },
    })));
    const westPlace = await tx.places.findUniqueOrThrow({ where: { id: west } });
    await tx.$executeRaw`
      UPDATE areas SET boundary=ST_Multi(ST_MakeEnvelope(31,29.95,31.27,30.08,4326))
      WHERE id=${westPlace.area_id}::uuid
    `;
    const geometry: ReachableGeometry = { type: "MultiPolygon", coordinates: [
      [ring(31.1, 30, 31.2, 30.03), ring(31.15, 30.005, 31.17, 30.015)],
      [ring(31.23, 30, 31.25, 30.03)],
    ] };
    const now = new Date("2026-12-03T10:00:00Z");
    const defaults = { ...defaultMeetupPreferences(), countryId: country.id, governorateIds: [westRegion.id, eastRegion.id] };
    const lookup = (preferences = defaults, exclude: string[] = [], limit = 10) =>
      catalog.withinSharedArea(tx, preferences, geometry, exclude, limit, now);
    const { candidates, limited } = await lookup();
    assert.deepEqual(candidates.map(candidate => candidate.placeId), [west, boundary, east].sort());
    assert.equal(limited, false);
    assert.deepEqual(candidates.filter(candidate => candidate.brandId === brand.id).map(candidate => candidate.placeId), [west, east].sort());
    assert.deepEqual((await lookup({ ...defaults, areaIds: [westPlace.area_id] })).candidates.map(candidate => candidate.placeId), [west]);
    assert.deepEqual((await lookup({ ...defaults, categoryIds: ["cafes"], budgetLevels: ["AFFORDABLE"], minimumRating: 4.5 })).candidates
      .map(candidate => candidate.placeId), [west]);
    assert.deepEqual((await lookup(defaults, [west])).candidates.map(candidate => candidate.placeId), [boundary, east].sort());
    const capped = await lookup(defaults, [], 1);
    assert.equal(capped.candidates.length, 1);
    assert.equal(capped.limited, true);
    throw rollback;
  }), rollback);
});
