import { isolatedDatabase } from "./support/isolated-database.js";
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import { prisma } from "../src/config/database.js";
import { locatePlaceArea } from "../src/services/places/branch-write.js";

test("strict PostGIS area selection resolves nesting and withholds ambiguous or missing coverage", {
  skip: !isolatedDatabase,
  timeout: 180_000,
}, async () => {
  const countryId = randomUUID();
  const west = randomUUID();
  const east = randomUUID();
  const parent = randomUUID();
  const nested = randomUUID();
  const overlapping = randomUUID();
  const eastArea = randomUUID();
  const rollback = new Error("Roll back all synthetic geographic records");

  await assert.rejects(prisma.$transaction(async tx => {
    await tx.$executeRaw`
      INSERT INTO countries (id,iso2,iso3,name_en,name_ar,calling_code,default_currency,
        default_language,supported_languages,default_timezone,supported_timezones,
        center_latitude,center_longitude,default_zoom,boundary,is_active)
      VALUES (${countryId}::uuid,'ZZ','ZZZ','Synthetic country','بلد اختبار','+0','EGP',
        'en',ARRAY['en'],'UTC',ARRAY['UTC'],5,10,5,ST_Multi(ST_MakeEnvelope(0,0,20,10,4326)),true)`;
    await tx.$executeRaw`
      INSERT INTO governorates (id,country_id,name_en,name_ar,normalized_name,status,boundary)
      VALUES
        (${west}::uuid,${countryId}::uuid,'West','غرب','west','verified',ST_Multi(ST_MakeEnvelope(0,0,10,10,4326))),
        (${east}::uuid,${countryId}::uuid,'East','شرق','east','verified',ST_Multi(ST_MakeEnvelope(10,0,20,10,4326)))`;
    await tx.$executeRaw`
      INSERT INTO areas (id,governorate_id,name_en,name_ar,normalized_name,area_type,status,boundary)
      VALUES
        (${parent}::uuid,${west}::uuid,'Parent','المنطقة الأم','parent','district','verified',
          ST_Multi(ST_MakeEnvelope(1,1,10,8,4326))),
        (${nested}::uuid,${west}::uuid,'Nested','منطقة فرعية','nested','district','verified',
          ST_Multi(ST_MakeEnvelope(2,2,4,4,4326))),
        (${overlapping}::uuid,${west}::uuid,'Overlap','منطقة متداخلة','overlap','district','verified',
          ST_Multi(ST_MakeEnvelope(3,2,6,4,4326))),
        (${eastArea}::uuid,${east}::uuid,'East district','حي شرق','east district','district','verified',
          ST_Multi(ST_MakeEnvelope(10,3,13,7,4326))),
        (${randomUUID()}::uuid,${west}::uuid,'Missing polygon','بلا حدود','missing polygon','district','verified',NULL)`;

    function lookup(governorateId: string, longitude: number, latitude: number, areaName?: string) {
      return locatePlaceArea(tx, { governorateId, longitude, latitude, areaName, requireBoundary: true, lock: false });
    }
    assert.deepEqual(await lookup(west,2.5,3), { id: nested, country_id: countryId, timezone: "UTC" });
    assert.equal((await lookup(west,2,3))?.id, nested, "an isolated boundary edge is covered");
    assert.equal((await lookup(west,7,6))?.id, parent, "parent covers the point beyond the child polygons");
    assert.equal(await lookup(west,3.5,3,"Nested"), null, "a name cannot break an overlapping-boundary tie");
    assert.equal(await lookup(west,9,9,"Missing polygon"), null, "a name cannot replace a polygon");
    assert.equal(await lookup(west,10,6), null, "shared governorate edge withheld in the west");
    assert.equal(await lookup(east,10,6), null, "shared governorate edge withheld in the east");
    assert.equal((await lookup(east,11,6))?.id, eastArea);
    assert.equal(await lookup(west,11,6), null, "other governorate remains out of scope");

    throw rollback;
  }, { timeout: 150_000 }), error => error === rollback);
  assert.equal(await prisma.countries.count({ where: { id: countryId } }), 0);
});
