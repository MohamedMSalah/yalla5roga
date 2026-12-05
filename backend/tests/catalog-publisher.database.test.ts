import { isolatedDatabase } from "./support/isolated-database.js";
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { mkdtemp, readFile, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { basename, join } from "node:path";
import { test } from "node:test";
import { gunzipSync } from "node:zlib";
import { prisma } from "../src/config/database.js";
import { PlaceDatasource } from "../src/datasources/places/place.datasource.js";
import { withCatalogPublicationLock } from "../src/services/places/catalog-publication-state.js";
import { CatalogImportInProgressError, exportCatalogSnapshot } from "../src/services/places/catalog-snapshot.js";

const dedicatedDatabase = isolatedDatabase &&
  URL.parse(process.env.YALLA_TEST_DATABASE_URL ?? "")?.pathname === "/yalla_test_publisher";

test("isolated catalog publisher sees a direct SQL edit, defers active imports and emits a delta with a tombstone", {
  skip: !dedicatedDatabase,
  timeout: 60_000,
}, async t => {
  const origin = "https://catalog.example.test";
  const directory = await mkdtemp(join(tmpdir(), "yalla-publisher-rehearsal-"));
  t.after(() => rm(directory, { recursive: true, force: true }));
  t.after(() => prisma.$disconnect());
  const [target] = await prisma.$queryRaw<Array<{ db: string }>>`SELECT current_database() AS db`;
  assert.equal(target?.db, "yalla_test_publisher");

  assert.equal(await withCatalogPublicationLock(async verifyLock => {
    assert.equal(await withCatalogPublicationLock(async () => assert.fail("A second session acquired the publication lock")), false);
    await verifyLock();
  }), true);
  assert.equal(await withCatalogPublicationLock(async () => {}), true);

  const id = randomUUID();
  const fallbackGovernorate = randomUUID();
  const area = randomUUID();
  const country = await prisma.countries.findUniqueOrThrow({ where: { iso2: "EG" } });
  const cairo = await prisma.governorates.findFirst({ where: { country_id: country.id, administrative_code: "EG-C" } });
  const governorate = cairo?.id ?? fallbackGovernorate;
  const leaseToken = randomUUID();
  const logoId = randomUUID();
  const photoId = randomUUID();
  let brandId: string | null | undefined;
  let firstId: string | undefined;
  let secondId: string | undefined;
  let hiddenId: string | undefined;
  try {
    if (!cairo) await prisma.$executeRaw`
      INSERT INTO governorates (id,country_id,name_en,name_ar,normalized_name,administrative_code,timezone,status,boundary)
      VALUES (${governorate}::uuid,${country.id}::uuid,'Publisher Cairo','القاهرة','publisher cairo',
        'EG-C','Africa/Cairo','verified',ST_Multi(ST_MakeEnvelope(31.28,30.00,31.32,30.04,4326)))`;
    await prisma.$executeRaw`
      INSERT INTO areas (id,governorate_id,name_en,name_ar,normalized_name,area_type,status,boundary)
      VALUES (${area}::uuid,${governorate}::uuid,${`Publisher area ${id}`},'منطقة الاختبار',${`publisher ${id}`},
        'district','verified',ST_Multi(ST_MakeEnvelope(31.29,30.01,31.31,30.03,4326)))`;
    const places = new PlaceDatasource();
    firstId = (await places.create({ name: `Publisher cafe ${id}`, area_id: area,
      category_id: "cafes", latitude: 30.02, longitude: 31.3, brand: { name: `Publisher brand ${id}`, aliases: [] } })).id;
    secondId = (await places.create({ name: `Publisher restaurant ${id}`, area_id: area,
      category_id: "restaurants", latitude: 30.021, longitude: 31.301 })).id;
    hiddenId = (await places.create({ name: `Publisher hidden cafe ${id}`, area_id: area,
      category_id: "cafes", latitude: 30.022, longitude: 31.302 })).id;
    await prisma.$executeRaw`UPDATE places SET publication_status='archived' WHERE id=${hiddenId}::uuid`;
    await prisma.$executeRaw`
      INSERT INTO place_rating_statistics(place_id,rating_sum,rating_count,four_star_count,five_star_count)
      VALUES (${firstId}::uuid,4,1,1,0),(${hiddenId}::uuid,5,1,0,1)`;
    brandId = (await prisma.places.findUniqueOrThrow({ where: { id: firstId } })).brand_id;
    assert.ok(brandId);
    await prisma.media_assets.createMany({ data: [
      { id: logoId, storage_type: "external", purpose: "brand_logo", visibility: "public", status: "ready",
        external_url: "https://fixture.example.test/logo-old.png" },
      { id: photoId, storage_type: "external", purpose: "place_image", visibility: "public", status: "ready",
        external_url: "https://fixture.example.test/gallery.png" },
    ] });
    await prisma.media_provenance.createMany({ data: [logoId, photoId].map(media_asset_id => ({
      media_asset_id, provider: "catalog-publisher-fixture", provider_asset_id: media_asset_id,
      source_url: "https://fixture.example.test/source", rights_status: "approved", availability_status: "available",
      attribution: "Initial catalog fixture credit", license: "Fixture license",
    })) });
    await prisma.brand_assets.create({ data: { brand_id: brandId, media_asset_id: logoId, asset_type: "logo",
      identity_status: "verified", is_active: true } });
    await prisma.place_images.create({ data: { place_id: firstId, media_asset_id: photoId, image_role: "gallery",
      identity_status: "verified", publication_status: "published" } });

    await prisma.$executeRaw`INSERT INTO place_sync_locks(lock_key,token,expires_at)
      VALUES('catalog',${leaseToken}::uuid,clock_timestamp()+interval '1 minute')`;
    await assert.rejects(exportCatalogSnapshot(prisma, directory, origin, undefined, { deferWhileImporting: true }),
      CatalogImportInProgressError);
    await prisma.place_sync_locks.deleteMany({ where: { token: leaseToken } });

    const before = await exportCatalogSnapshot(prisma, directory, origin);
    const full = await readFile(join(before.directory, basename(before.manifest.full.url)));
    const [header] = gunzipSync(full).toString("utf8").split("\n");
    assert.deepEqual(JSON.parse(header!).rating_prior, { weight: 20, sum: 4, count: 1 });
    await assert.rejects(prisma.$transaction(async tx => {
      await tx.$executeRaw`UPDATE places SET description='rolled back' WHERE id=${firstId}::uuid`;
      throw new Error("roll back fixture");
    }), /roll back fixture/);
    assert.equal((await prisma.catalog_state.findUniqueOrThrow({ where: { catalog_key: "places" } })).revision.toString(),
      before.manifest.revision);

    await prisma.$transaction(async tx => {
      await tx.$executeRaw`UPDATE places SET description='SQL-edited public description' WHERE id=${firstId}::uuid`;
      await tx.$executeRaw`INSERT INTO place_opening_days(place_id,weekday,day_status,source)
        VALUES(${firstId}::uuid,'monday','closed','manual')`;
      await tx.$executeRaw`UPDATE media_assets SET external_url='https://fixture.example.test/logo-new.png'
        WHERE id=${logoId}::uuid`;
      await tx.$executeRaw`UPDATE media_provenance SET attribution='Updated fixture credit' WHERE media_asset_id=${photoId}::uuid`;
      await tx.$executeRaw`UPDATE places SET publication_status='archived' WHERE id=${secondId}::uuid`;
    });
    const tracked = await prisma.catalog_changes.findMany({ where: { generation_id: before.manifest.generation,
      revision: { gt: BigInt(before.manifest.revision) }, entity_type: "brand", entity_id: brandId } });
    assert.equal(tracked.length, 1);
    const after = await exportCatalogSnapshot(prisma, directory, origin, {
      manifest: before.manifest,
      readPack: pack => readFile(join(before.directory, basename(pack.url))),
    });
    assert.ok(BigInt(after.manifest.revision) > BigInt(before.manifest.revision));
    const edge = after.manifest.deltas?.[0];
    assert.ok(edge);
    assert.equal(edge.from_revision, before.manifest.revision);
    const compressed = await readFile(join(after.directory, basename(edge.url)));
    const [, ...changes] = gunzipSync(compressed).toString("utf8").trimEnd().split("\n").map(line => JSON.parse(line));
    const edited = changes.find(change => change.id === firstId);
    assert.equal(edited.record.description, "SQL-edited public description");
    assert.equal(edited.record.place_hours[0].is_closed, true);
    assert.equal(edited.record.place_images[0].credit.attribution, "Updated fixture credit");
    assert.equal(changes.find(change => change.kind === "brand" && change.id === brandId).record.logo_url,
      "https://fixture.example.test/logo-new.png");
    assert.deepEqual(changes.find(change => change.id === secondId), { kind: "place", id: secondId, record: null });
  } finally {
    await prisma.place_sync_locks.deleteMany({ where: { token: leaseToken } });
    await prisma.places.deleteMany({ where: { area_id: area } });
    if (brandId) await prisma.brands.deleteMany({ where: { id: brandId } });
    await prisma.media_assets.deleteMany({ where: { id: { in: [logoId, photoId] } } });
    await prisma.areas.deleteMany({ where: { id: area } });
    await prisma.governorates.deleteMany({ where: { id: fallbackGovernorate } });
  }
});
