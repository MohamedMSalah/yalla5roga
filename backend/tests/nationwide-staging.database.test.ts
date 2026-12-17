import assert from "node:assert/strict";
import { test } from "node:test";
import { isolatedDatabase } from "./support/isolated-database.js";
import { prisma } from "../src/config/database.js";
import { stageRejections } from "../src/services/places/import-store.js";

test("national staging batches reviews and suppressions without changing historical IDs", {
  skip: !isolatedDatabase || URL.parse(process.env.YALLA_TEST_DATABASE_URL ?? "")?.pathname !== "/yalla_test_nationwide",
}, async t => {
  const rollback = new Error("rollback staging test");
  t.after(() => prisma.$disconnect());
  await assert.rejects(prisma.$transaction(async tx => {
    const receipt = await tx.place_sync_runs.findFirstOrThrow({ where: {source_id:"osm"} });
    const country = await tx.countries.findUniqueOrThrow({where:{iso2:"EG"}});
    const run = { id:receipt.id,source:"osm" as const,countryId:country.id,release:"rehearsal" };
    const rows = await tx.place_sources.findMany({ where:{ source_id:"osm" }, take:1000,
      orderBy:[{object_type:"asc"},{external_id:"asc"}] });
    assert.equal(rows.length,1000);
    const batch = rows.map(row => ({ record:{ object_type:row.object_type, external_id:row.external_id,
      raw:{ tags:{ amenity:"cafe",name:"Juice Bar" } }, region:null },reason:"invalid_or_unmapped_osm" }));
    const first = batch[0]!.record;
    const key = {run_id:run.id,source_id:"osm",object_type:first.object_type,external_id:first.external_id};
    const before = await tx.places.count();
    const start = performance.now();
    await stageRejections(tx,run,batch);
    t.diagnostic("1000 review upserts in " + Math.round(performance.now()-start) + " ms");
    assert.equal((await tx.place_import_candidates.findFirstOrThrow({where:key})).status,"review");
    const banned = {record:{...first,raw:{tags:{amenity:"pub"},version:999999}},reason:"invalid_or_unmapped_osm"};
    await stageRejections(tx,run,[batch[0]!,banned,banned]);
    const candidates = await tx.place_import_candidates.findMany({where:key});
    assert.equal(candidates.length,1);
    assert.equal(candidates[0]!.reason,"prohibited_primary_source");
    assert.equal(await tx.place_suppressions.count({where:{source_id:"osm",object_type:first.object_type,
      external_id:first.external_id,is_active:true}}),1);
    assert.equal(await tx.places.count(),before);
    throw rollback;
  }, {timeout:30000}), error => error === rollback);
});
