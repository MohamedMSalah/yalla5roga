import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { once } from "node:events";
import { createServer } from "node:http";
import { test } from "node:test";
import type { Request, Response } from "express";
import { mkdir, mkdtemp, readdir, readFile, rmdir, unlink } from "node:fs/promises";
import { tmpdir } from "node:os";
import { basename, join } from "node:path";
import { gunzipSync } from "node:zlib";
import { CatalogController } from "../src/controllers/places/catalog.controller.js";
import { CatalogUseCase } from "../src/usecases/places/catalog.usecase.js";
import { buildCatalogSnapshot, publishCatalogSnapshot } from "../src/services/places/catalog-snapshot.js";
import { catalogPublisherSettings } from "../src/jobs/catalog-publisher.job.js";
import { inspectCatalogRetention, pruneCatalogRetention } from "../src/services/places/catalog-retention.js";

test("automatic catalog publication requires opt-in, isolated and reviewed targets", () => {
  const profile = {
    PLACES_CATALOG_SNAPSHOTS_ENABLED: "true", CATALOG_AUTO_PUBLISH_ENABLED: "true",
    R2_ACCOUNT_ID: "fixture", R2_ACCESS_KEY_ID: "fixture", R2_SECRET_ACCESS_KEY: "fixture",
    R2_BUCKET_NAME: "private-fixture", R2_PUBLIC_BUCKET_NAME: "public-fixture",
    R2_PUBLIC_BASE_URL: "https://public.r2.dev", EXPECTED_R2_ACCOUNT_ID: "fixture",
    EXPECTED_R2_PRIVATE_BUCKET: "private-fixture", EXPECTED_R2_PUBLIC_BUCKET: "public-fixture",
  };
  assert.equal(catalogPublisherSettings({ ...profile, SHARED_PRODUCTION_SERVICES: "true" }), null);
  assert.equal(catalogPublisherSettings({ ...profile, CATALOG_AUTO_PUBLISH_ENABLED: "" }), null);
  assert.equal(catalogPublisherSettings(profile)?.interval, 300_000);
  assert.equal(catalogPublisherSettings({ ...profile, R2_BUCKET_NAME: "", EXPECTED_R2_PRIVATE_BUCKET: "" })?.storage.bucket,
    "public-fixture");
  assert.throws(() => catalogPublisherSettings({ ...profile, CATALOG_PUBLISH_INTERVAL_MS: "0" }), /CATALOG_PUBLISH_INTERVAL_MS/);
  assert.throws(() => catalogPublisherSettings({ ...profile, EXPECTED_R2_PUBLIC_BUCKET: "" }), /EXPECTED_R2_PUBLIC_BUCKET/);
  assert.throws(() => catalogPublisherSettings({ ...profile, NODE_ENV: "production" }), /R2_PUBLIC_BASE_URL/);
});
import { verifyCatalogCdnManifest, verifyCatalogCdnPack } from "../src/services/places/catalog-cdn-verification.js";
import { R2StorageAdapter } from "../src/services/media/r2-storage.adapter.js";
import type { CompactCatalogChange } from "../src/datasources/places/catalog-compact.datasource.js";

test("Places opts in to compact changes without changing the legacy request", async t => {
  const catalog = new CatalogUseCase();
  const calls = t.mock.method(catalog, "changes", async () => ({
    changes: [], cursor: "checkpoint", has_more: false,
    generation: "11111111-1111-1111-1111-111111111111", reset_required: false,
  }));
  const controller = new CatalogController(catalog);
  async function call(query: Record<string, string>) {
    let body: { data?: { cursor: string } } | undefined;
    let status = 200;
    const response = {
      setHeader: () => response, set: () => response, vary: () => response,
      status: (value: number) => { status = value; return response; },
      json: (value: typeof body) => { body = value; return response; },
    };
    await controller.changes({ query, acceptsEncodings: () => "identity" } as unknown as Request,
      response as unknown as Response, error => {
      throw error;
    });
    return { status, body };
  }
  for (const query of [{ limit: "1" }, { limit: "1", format: "compact" }]) {
    const result = await call(query as Record<string, string>);
    assert.equal(result.status, 200);
    assert.equal(result.body?.data?.cursor, "checkpoint");
  }
  assert.equal((await call({ format: "unknown" })).status, 400);
  assert.equal((await call({ cursor: "bad!", format: "compact" })).status, 200);
  assert.equal((await call({ cursor: "bad!" })).status, 400);
  assert.deepEqual(calls.mock.calls.map(call => call.arguments), [
    [null, 1, false], [null, 1, true], ["legacy", 250, true],
  ]);
});

test("snapshot packs verify ordered coverage, byte size and atomic manifest publication", async () => {
  const directory = await mkdtemp(join(tmpdir(), "compact-catalog-test-"));
  const origin = "https://catalog.example.test";
  const header = { schema_version: 1, generation: "11111111-1111-4111-8111-111111111111", revision: "100",
    cursor: "checkpoint", rating_prior: { weight: 20, sum: 3, count: 1 } };
  async function* rows(): AsyncIterable<CompactCatalogChange> {
    yield { kind: "area", id: "a", record: { id: "a", governorate_id: "g1" } };
    yield { kind: "country", id: "c", record: { id: "c" } };
    yield { kind: "governorate", id: "g1", record: { id: "g1", country_id: "c" } };
    yield { kind: "governorate", id: "g2", record: { id: "g2", country_id: "c" } };
    yield { kind: "place", id: "p1", record: { id: "p1", governorate_id: "g1" } };
    yield { kind: "place", id: "p2", record: { id: "p2", governorate_id: "g2" } };
  }
  try {
    const snapshot = await buildCatalogSnapshot(directory, header, rows(), origin);
    const { manifest } = snapshot;
    const second = manifest.governorates[1]!;
    assert.deepEqual(manifest.full.governorate_ids, ["g1", "g2"]);
    assert.equal(manifest.full.place_count, 2);
    assert.equal(manifest.full.record_count, 6);
    assert.equal(second.place_count, 1);
    const compressed = await readFile(join(directory, basename(second.url)));
    assert.equal(compressed.length, second.byte_count);
    const [first, ...records] = gunzipSync(compressed).toString().trimEnd().split("\n").map(line => JSON.parse(line));
    assert.deepEqual(first, header);
    assert.deepEqual(records.map(row => row.id), ["c", "g2", "p2"]);

    let corrupt = true;
    const objects = new Map<string, { bytes: Buffer; etag: string }>();
    const published: string[] = [];
    const storage: Parameters<typeof publishCatalogSnapshot>[1] = {
      read: async key => corrupt && key.endsWith(".gz") ? Buffer.from("wrong bytes") : objects.get(key)?.bytes ?? null,
      stat: async key => {
        const object = objects.get(key);
        return object ? { key, etag: object.etag, size: object.bytes.length, contentType: null, lastModified: null } : null;
      },
      writeConditional: async (key, bytes, _mimeType, _cacheControl, expected) => {
        if ((objects.get(key)?.etag ?? null) !== expected) return false;
        published.push(key);
        objects.set(key, { bytes, etag: String(published.length) });
        return true;
      },
    };
    await assert.rejects(() => publishCatalogSnapshot(snapshot, storage), /R2 catalog pack verification failed/);
    assert.ok(published.every(key => key.endsWith(".gz")));
    corrupt = false;
    assert.equal(await publishCatalogSnapshot(snapshot, storage), true);
    const manifestKey = published.at(-1)!;
    assert.ok(manifestKey.endsWith("/manifest.json"));
    const successfulWrites = published.length;
    assert.equal(await publishCatalogSnapshot(snapshot, storage), true);
    assert.equal(published.length, successfulWrites);
    const conflicting = { ...manifest, cursor: "different-checkpoint" };
    const conflictingBytes = Buffer.from(JSON.stringify(conflicting));
    objects.set(manifestKey, { bytes: conflictingBytes, etag: "conflicting" });
    assert.equal(await publishCatalogSnapshot(snapshot, storage), false);
    assert.deepEqual(objects.get(manifestKey)?.bytes, conflictingBytes);
    assert.equal(published.length, successfulWrites);
    const newerUrl = (pack: typeof manifest.full) => ({ ...pack, url: pack.url.replace("/100/", "/101/") });
    const newer = { ...manifest, revision: "101", full: newerUrl(manifest.full), governorates: manifest.governorates.map(newerUrl) };
    objects.set(manifestKey, { bytes: Buffer.from(JSON.stringify(newer)), etag: "newer" });
    assert.equal(await publishCatalogSnapshot(snapshot, storage), false);
    assert.equal(published.length, successfulWrites);
  } finally {
    await Promise.all((await readdir(directory)).map(file => unlink(join(directory, file))));
    await rmdir(directory);
  }
});

const snapshotHeader = {
  schema_version: 1, generation: "11111111-1111-4111-8111-111111111111", revision: "100",
  cursor: "checkpoint-100", rating_prior: { weight: 20, sum: 3, count: 1 },
};
const origin = "https://catalog.example.test";

async function* publicRows(revision: string): AsyncIterable<CompactCatalogChange> {
  yield { kind: "country", id: "c", record: { id: "c" } };
  yield { kind: "governorate", id: "g", record: { id: "g", country_id: "c" } };
  for (let index = 0; index < 128; index++) {
    const id = `p${String(index).padStart(3, "0")}`;
    if (revision !== "100" && index === 1) continue;
    const name = revision === "101" && index === 0 ? "Updated branch" : `Public branch ${index}`;
    yield { kind: "place", id, record: { id, name, governorate_id: "g", revision } };
  }
  if (revision === "102") {
    yield { kind: "place", id: "p128", record: { id: "p128", name: "New branch", governorate_id: "g", revision } };
  }
}

test("a CDN delta carries changed rows and deletions across successive snapshots", async t => {
  const directory = await mkdtemp(join(tmpdir(), "catalog-delta-test-"));
  const dirs: string[] = [];
  t.after(async () => {
    for (const dir of dirs) {
      await Promise.all((await readdir(dir)).map(file => unlink(join(dir, file))));
      await rmdir(dir);
    }
    await rmdir(directory);
  });
  const revisionDir = async (revision: string) => {
    const path = join(directory, revision);
    await mkdir(path);
    dirs.push(path);
    return path;
  };
  const first = await buildCatalogSnapshot(await revisionDir("100"), snapshotHeader, publicRows("100"), origin);
  const to101 = { ...snapshotHeader, revision: "101", cursor: "checkpoint-101" };
  const second = await buildCatalogSnapshot(await revisionDir("101"), to101, publicRows("101"),
    origin, { manifest: first.manifest, readPack: pack => readFile(join(first.directory, basename(pack.url))) });
  const edge = second.manifest.deltas?.[0];
  assert.ok(edge);
  assert.equal(edge.from_revision, "100");
  assert.equal(edge.to_revision, "101");
  assert.equal(edge.record_count, 2);
  assert.equal(edge.place_count, 1);
  const data = await readFile(join(second.directory, basename(edge.url)));
  const [header, ...changes] = gunzipSync(data).toString("utf8").trimEnd().split("\n").map(line => JSON.parse(line));
  assert.deepEqual(header, { ...to101, from_revision: "100" });
  assert.deepEqual(changes, [
    { kind: "place", id: "p000", record: { id: "p000", name: "Updated branch", governorate_id: "g", revision: "101" } },
    { kind: "place", id: "p001", record: null },
  ]);

  const third = await buildCatalogSnapshot(await revisionDir("102"),
    { ...snapshotHeader, revision: "102", cursor: "checkpoint-102" }, publicRows("102"),
    origin, { manifest: second.manifest, readPack: pack => readFile(join(second.directory, basename(pack.url))) });
  assert.deepEqual(third.manifest.deltas?.map(delta => [delta.from_revision, delta.to_revision]),
    [["100", "101"], ["101", "102"]]);
});

test("a publication can advance past an unavailable previous full archive or retained delta", async t => {
  const directory = await mkdtemp(join(tmpdir(), "catalog-delta-recovery-"));
  const dirs: string[] = [];
  t.after(async () => {
    for (const dir of dirs) {
      await Promise.all((await readdir(dir)).map(file => unlink(join(dir, file))));
      await rmdir(dir);
    }
    await rmdir(directory);
  });
  const build = async (name: string, revision: string, previous?: Parameters<typeof buildCatalogSnapshot>[4]) => {
    const path = join(directory, name);
    await mkdir(path);
    dirs.push(path);
    return buildCatalogSnapshot(path, { ...snapshotHeader, revision, cursor: `checkpoint-${revision}` },
      publicRows(revision), origin, previous);
  };
  const first = await build("first", "100");
  const previous = (snapshot: typeof first) => ({
    manifest: snapshot.manifest,
    readPack: (pack: typeof first.manifest.full) => readFile(join(snapshot.directory, basename(pack.url))),
  });
  const second = await build("second", "101", previous(first));
  assert.ok(second.manifest.deltas?.length);

  const missingDelta = await build("missing-delta", "102", {
    manifest: second.manifest,
    readPack: pack => pack === second.manifest.full
      ? previous(second).readPack(pack) : Promise.resolve(Buffer.from("wrong bytes")),
  });
  assert.deepEqual(missingDelta.manifest.deltas?.map(delta => delta.from_revision), ["101"]);

  await unlink(join(second.directory, basename(second.manifest.full.url)));
  const missingFull = await build("missing-full", "102", previous(second));
  assert.equal(missingFull.manifest.full.place_count, missingDelta.manifest.full.place_count);
  assert.equal(missingFull.manifest.deltas, undefined);

  await assert.rejects(build("unreachable", "102", {
    manifest: second.manifest,
    readPack: async () => { throw new Error("Transient storage timeout"); },
  }), /Transient storage timeout/);
});

test("public snapshot rejects unexpected private fields before publishing a manifest", async () => {
  const directory = await mkdtemp(join(tmpdir(), "catalog-privacy-test-"));
  async function* privateRows(): AsyncIterable<CompactCatalogChange> {
    yield { kind: "country", id: "c", record: { id: "c" } };
    yield { kind: "governorate", id: "g", record: { id: "g", country_id: "c" } };
    yield { kind: "place", id: "p", record: { id: "p", governorate_id: "g", owner_user_id: "private" } };
  }
  try {
    await assert.rejects(buildCatalogSnapshot(directory, snapshotHeader, privateRows(), origin), /Unexpected compact catalog field/);
    assert.ok(!(await readdir(directory)).includes("manifest.json"));
  } finally {
    await Promise.all((await readdir(directory)).map(file => unlink(join(directory, file))));
    await rmdir(directory);
  }
});

test("public snapshots include eligible venue details and brand logos without exposing image source evidence", async t => {
  const directory = await mkdtemp(join(tmpdir(), "catalog-public-details-test-"));
  t.after(async () => {
    await Promise.all((await readdir(directory)).map(file => unlink(join(directory, file))));
    await rmdir(directory);
  });
  const details = {
    description: "Public venue description", phone: "01234567890", website: "https://venue.example.test",
    place_prices: [{ label: "Entry", amount: "120.00", currency: "EGP", pricing_unit: "person" }],
    place_hours: [{ day: "monday", opens_at: "10:00:00", closes_at: "20:00:00", is_closed: false, closes_next_day: false }],
    place_images: [{ image_url: "media://11111111-1111-4111-8111-111111111112", caption: "Entrance", credit: null }],
  };
  async function* rows(withEvidence = false): AsyncIterable<CompactCatalogChange> {
    yield { kind: "brand", id: "b", record: { id: "b", logo_url: "https://venue.example.test/logo.png" } };
    yield { kind: "country", id: "c", record: { id: "c" } };
    yield { kind: "governorate", id: "g", record: { id: "g", country_id: "c" } };
    yield { kind: "place", id: "p", record: { id: "p", governorate_id: "g", ...details,
      place_images: details.place_images.map(image => withEvidence ? { ...image, rights_evidence: { internal: true } } : image) } };
  }
  const snapshot = await buildCatalogSnapshot(directory, snapshotHeader, rows(), origin);
  const pack = await readFile(join(directory, basename(snapshot.manifest.full.url)));
  const records = gunzipSync(pack).toString("utf8").trimEnd().split("\n").map(line => JSON.parse(line));
  assert.equal(records[1].record.logo_url, "https://venue.example.test/logo.png");
  assert.deepEqual(records.at(-1).record, { id: "p", governorate_id: "g", ...details });
  const rejected = await mkdtemp(join(tmpdir(), "catalog-private-details-test-"));
  t.after(async () => {
    await Promise.all((await readdir(rejected)).map(file => unlink(join(rejected, file))));
    await rmdir(rejected);
  });
  await assert.rejects(buildCatalogSnapshot(rejected, snapshotHeader, rows(true), origin), /Invalid public catalog detail/);
});

test("staging leaves the live pointer intact and rollback requires its exact digest", async t => {
  const { rollbackCatalogSnapshot, stageCatalogSnapshot } = await import("../src/services/places/catalog-snapshot.js");
  const directory = await mkdtemp(join(tmpdir(), "catalog-rollback-test-"));
  const dirs: string[] = [];
  t.after(async () => {
    for (const dir of dirs) {
      await Promise.all((await readdir(dir)).map(file => unlink(join(dir, file))));
      await rmdir(dir);
    }
    await rmdir(directory);
  });
  const build = async (revision: string) => {
    const output = join(directory, revision);
    await mkdir(output);
    dirs.push(output);
    return buildCatalogSnapshot(output, { ...snapshotHeader, revision }, publicRows(revision), origin);
  };
  const first = await build("100");
  const second = await build("101");
  const objects = new Map<string, { bytes: Buffer; etag: string }>();
  let writes = 0;
  const storage: Parameters<typeof publishCatalogSnapshot>[1] = {
    read: async key => objects.get(key)?.bytes ?? null,
    stat: async key => {
      const object = objects.get(key);
      return object ? { key, etag: object.etag, size: object.bytes.length, contentType: null, lastModified: null } : null;
    },
    writeConditional: async (key, bytes, _mimeType, _cacheControl, expected) => {
      if ((objects.get(key)?.etag ?? null) !== expected) return false;
      objects.set(key, { bytes, etag: String(++writes) });
      return true;
    },
  };
  const verifiedArchives: string[] = [];
  const firstArchive = await stageCatalogSnapshot(first, storage, async pack => { verifiedArchives.push(pack.sha256); });
  assert.ok(verifiedArchives.includes(first.manifest.full.sha256));
  assert.ok(![...objects.keys()].some(key => key.endsWith("/manifest.json")));
  assert.equal(await publishCatalogSnapshot(first, storage), true);
  const secondArchive = await stageCatalogSnapshot(second, storage);
  assert.equal(await publishCatalogSnapshot(second, storage), true);
  const key = [...objects.keys()].find(key => key.endsWith("/manifest.json"))!;
  const current = objects.get(key)?.bytes;
  const rollback = { generation: snapshotHeader.generation, revision: "100", sha256: firstArchive };
  await assert.rejects(rollbackCatalogSnapshot({ ...rollback, expectedSha256: firstArchive }, storage), /Current catalog manifest changed/);
  assert.deepEqual(objects.get(key)?.bytes, current);
  const archiveKey = [...objects.keys()].find(value => value.includes(first.manifest.full.sha256))!;
  const archive = objects.get(archiveKey)!;
  objects.set(archiveKey, { ...archive, bytes: Buffer.from("corrupt") });
  await assert.rejects(rollbackCatalogSnapshot({ ...rollback, expectedSha256: secondArchive }, storage), /R2 catalog pack verification failed/);
  objects.set(archiveKey, archive);
  await rollbackCatalogSnapshot({ ...rollback, expectedSha256: secondArchive }, storage);
  assert.equal(JSON.parse(objects.get(key)!.bytes.toString()).revision, "100");
});

test("catalog retention preserves live and rollback packs and prunes only expired managed objects", async () => {
  const prefix = `catalog/places/v1/${snapshotHeader.generation}`;
  const now = new Date("2026-12-04T12:00:00Z");
  const old = new Date("2026-08-01T12:00:00Z");
  const objects = new Map<string, { bytes: Buffer; lastModified: Date }>();
  const archive = (revision: string, character: string) => {
    const sha256 = character.repeat(64);
    const key = `${prefix}/${revision}/full-${sha256}.ndjson.gz`;
    const manifest = Buffer.from(JSON.stringify({ ...snapshotHeader, rating_prior: undefined, revision,
      full: { url: `${origin}/${key}`, sha256, byte_count: 1, record_count: 0, place_count: 0,
        compression: "gzip", governorate_ids: [] }, governorates: [] }));
    return { key, manifest, archiveKey: `${prefix}/${revision}/manifest-${createHash("sha256").update(manifest).digest("hex")}.json` };
  };
  const active = archive("101", "a");
  const rollback = archive("100", "b");
  const expired = archive("99", "c");
  const orphan = archive("98", "d");
  const fresh = archive("102", "e");
  for (const object of [active, rollback, expired, orphan, fresh]) {
    objects.set(object.key, { bytes: Buffer.from("x"), lastModified: object === fresh ? now : old });
  }
  objects.set(`${prefix}/manifest.json`, { bytes: active.manifest, lastModified: now });
  objects.set(rollback.archiveKey, { bytes: rollback.manifest, lastModified: now });
  objects.set(expired.archiveKey, { bytes: expired.manifest, lastModified: old });
  const unrelated = `${prefix}/99/cover-advertisement-${"f".repeat(64)}.ndjson.gz`;
  objects.set(unrelated, { bytes: Buffer.from("x"), lastModified: old });
  const storage: Parameters<typeof inspectCatalogRetention>[0] = {
    list: async prefix => [...objects].filter(([key]) => key.startsWith(prefix))
      .map(([key, object]) => ({ key, size: object.bytes.length, lastModified: object.lastModified })),
    read: async key => objects.get(key)?.bytes ?? null,
    delete: async key => { objects.delete(key); },
    stat: async () => null,
    writeConditional: async () => false,
  };
  const inventory = await inspectCatalogRetention(storage, snapshotHeader.generation, now.getTime());
  assert.deepEqual(inventory.expiredManifests, [expired.archiveKey]);
  assert.deepEqual(inventory.unreferencedPacks, [expired.key, orphan.key]);
  assert.equal(await pruneCatalogRetention(storage, snapshotHeader.generation, inventory, async () => {}), 3);
  for (const key of [active.key, rollback.key, rollback.archiveKey, fresh.key, unrelated]) assert.ok(objects.has(key));
  for (const key of [expired.key, expired.archiveKey, orphan.key]) assert.ok(!objects.has(key));
});

test("R2 publication uses conditional HTTP writes and verifies anonymous CDN downloads", async t => {
  const directory = await mkdtemp(join(tmpdir(), "catalog-cdn-test-"));
  t.after(async () => {
    await Promise.all((await readdir(directory)).map(file => unlink(join(directory, file))));
    await rmdir(directory);
  });
  const snapshot = await buildCatalogSnapshot(directory, snapshotHeader, publicRows("100"), origin);
  const { full } = snapshot.manifest;
  const objects = new Map<string, { bytes: Buffer; etag: string; type: string; cache: string }>();
  const cached = new Set<string>();
  const server = createServer(async (request, response) => {
    const path = new URL(request.url!, origin).pathname;
    const privateApi = path.startsWith("/public-fixture/");
    const key = path.replace(/^\/public-fixture\//, "/");
    const existing = objects.get(key);
    if (request.method === "PUT" && privateApi && request.headers.authorization?.startsWith("AWS4-HMAC-SHA256 ")) {
      const expected = request.headers["if-match"];
      if (expected ? existing?.etag !== expected : request.headers["if-none-match"] !== "*" || existing) {
        response.writeHead(412).end();
        return;
      }
      const chunks: Buffer[] = [];
      for await (const item of request) chunks.push(item);
      const bytes = Buffer.concat(chunks);
      const etag = `"${createHash("md5").update(bytes).digest("hex")}"`;
      objects.set(key, { bytes, etag, type: request.headers["content-type"]!, cache: request.headers["cache-control"]! });
      response.writeHead(200, { ETag: etag }).end();
      return;
    }
    if (!existing || (!privateApi && request.headers.authorization)) {
      response.writeHead(404).end();
      return;
    }
    if (!privateApi && request.headers["if-none-match"] === existing.etag) {
      response.writeHead(304, { ETag: existing.etag }).end();
      return;
    }
    const range = /^bytes=0-(\d+)$/.exec(request.headers.range ?? "");
    const end = range ? Number(range[1]) : null;
    const bytes = end === null ? existing.bytes : existing.bytes.subarray(0, end + 1);
    response.writeHead(end === null ? 200 : 206, {
      "Content-Length": bytes.length, "Content-Type": existing.type, "Cache-Control": existing.cache, ETag: existing.etag,
      ...(!privateApi && { "CF-Cache-Status": cached.has(key) ? "HIT" : "MISS" }),
      ...(end !== null && { "Content-Range": `bytes 0-${end}/${existing.bytes.length}` }),
    });
    if (!privateApi) cached.add(key);
    response.end(request.method === "HEAD" ? undefined : bytes);
  });
  server.listen(0, "127.0.0.1");
  await once(server, "listening");
  t.after(() => server.close());
  const address = server.address();
  assert.ok(address && typeof address !== "string");
  const endpoint = `http://127.0.0.1:${address.port}`;
  const storage = new R2StorageAdapter({
    accountId: "fixture", accessKeyId: "fixture", secretAccessKey: "fixture", bucket: "public-fixture", endpoint,
  });
  const fetcher: typeof fetch = (url, options) => fetch(`${endpoint}${new URL(url.toString()).pathname}`, options);
  let firstCacheState: string | null | undefined;
  assert.equal(await publishCatalogSnapshot(snapshot, storage, async pack => {
    const result = await verifyCatalogCdnPack(pack, origin, { fetcher });
    if (pack.url === full.url) firstCacheState = result.cacheStatus;
  }), true);
  assert.equal(firstCacheState, "MISS");
  const warm = await verifyCatalogCdnPack(full, origin, { fetcher, sampleRange: true });
  assert.equal(warm.cacheStatus, "HIT");
  assert.equal(warm.bytes, full.byte_count);
  assert.equal(warm.conditionalStatus, 304);
  assert.match(warm.etag ?? "", /^"[a-f0-9]{32}"$/);
  const manifestUrl = new URL("../manifest.json", full.url).href;
  const manifestSha = createHash("sha256").update(JSON.stringify(snapshot.manifest)).digest("hex");
  await verifyCatalogCdnManifest(manifestUrl, origin, manifestSha, fetcher);
  await assert.rejects(verifyCatalogCdnPack({ ...full, sha256: "0".repeat(64) }, origin, { fetcher }), /checksum mismatch/);
});
