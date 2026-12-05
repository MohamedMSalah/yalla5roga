import { Prisma, type PrismaClient } from "@prisma/client";
import { createHash } from "node:crypto";
import { createReadStream, createWriteStream } from "node:fs";
import { mkdtemp, readFile, rename, stat, unlink, writeFile } from "node:fs/promises";
import { basename, join } from "node:path";
import { createInterface } from "node:readline";
import { Readable } from "node:stream";
import { setTimeout as delay } from "node:timers/promises";
import { pipeline } from "node:stream/promises";
import { isDeepStrictEqual } from "node:util";
import { createGzip, createGunzip } from "node:zlib";
import { z } from "zod";
import {
  compactCatalogEntries, compactCatalogKinds, compactCatalogSchemaVersion, projectCompactCatalog, readCatalogRatingPrior,
  type CompactCatalogChange, type CompactCatalogPosition,
} from "../../datasources/places/catalog-compact.datasource.js";
import type { R2StorageAdapter } from "../media/r2-storage.adapter.js";
import { encodeChangeCursor } from "./catalog-cursor.js";
import { catalogManifestKey, catalogSnapshotPrefix } from "./catalog-snapshot-config.js";

const maxPackBytes = 48 * 1024 * 1024;
const maxManifestBytes = 1024 * 1024;
const maxPackRecords = 250_000;
const maxExpandedBytes = 256 * 1024 * 1024;
const maxRecordBytes = 128 * 1024;
const retainedDeltas = 5;
const maxDeltaRecords = 10_000;
const gzipBatchBytes = 64 * 1024;
const immutableCache = "public, max-age=31536000, immutable, no-transform";
const manifestCache = "no-cache, must-revalidate, no-transform";
const sha256 = (bytes: Buffer) => createHash("sha256").update(bytes).digest("hex");

type Header = {
  schema_version: number;
  generation: string;
  revision: string;
  cursor: string;
  rating_prior: Awaited<ReturnType<typeof readCatalogRatingPrior>>;
  from_revision?: string;
};

export type CatalogPack = {
  url: string;
  record_count: number;
  place_count: number;
  byte_count: number;
  compression: "gzip";
  sha256: string;
  governorate_ids: string[];
};

type Delta = CatalogPack & { from_revision: string; to_revision: string };

export type CatalogSnapshotManifest = Omit<Header, "rating_prior" | "from_revision"> & {
  full: CatalogPack;
  governorates: CatalogPack[];
  deltas?: Delta[];
};

export type CatalogSnapshot = {
  directory: string;
  manifest: CatalogSnapshotManifest;
};

type PreviousSnapshot = {
  manifest: CatalogSnapshotManifest;
  readPack(pack: CatalogPack): Promise<Buffer>;
};

class CatalogPackLimitError extends Error {}
class CatalogPackIntegrityError extends Error {}
export class CatalogImportInProgressError extends Error {}

const names = ["id", "name_en", "name_ar"];
const taxonomy = [...names, "icon", "sort_order"];
const publicFields = Object.fromEntries(Object.entries({
  area: [...names, "governorate_id", "aliases"],
  brand: [...names, "name", "aliases", "logo_url"],
  category: [...taxonomy, "group_id", "map_pin_asset_key"],
  category_group: taxonomy,
  country: [...names, "iso2", "aliases"],
  governorate: [...names, "country_id", "administrative_code", "aliases"],
  vibe: taxonomy,
  place: [...names, "name", "latitude", "longitude", "address", "updated_at", "featured",
    "publication_status", "operational_status", "area_id", "area", "governorate_id", "country_id",
    "category_id", "category_group_id", "category_icon", "map_pin_asset_key", "brand_id", "brand_name",
    "branch_name", "vibe", "status", "branch_id", "aliases", "cover_image_url", "price_level", "price_min",
    "price_max", "currency", "vibes", "rating_statistics", "revision", "description", "phone", "website", "timezone",
    "place_images", "place_hours", "place_prices"],
}).map(([kind, keys]) => [kind, new Set(keys)]));
const ratingFields = new Set(["averageRating", "ratingCount", "ratingSum", "writtenReviewCount", "updatedAt", "distribution"]);
const starFields = new Set(["1", "2", "3", "4", "5"]);
const isScalar = (value: unknown) => value == null || typeof value === "string" || typeof value === "number" ||
  typeof value === "boolean" || value instanceof Date;

function publicReference(value: unknown, allowMedia: boolean) {
  const url = typeof value === "string" ? URL.parse(value) : null;
  return Boolean(url && !url.username && !url.password &&
    ![...url.searchParams.keys()].some(key => /^x-amz-/i.test(key)) &&
    (url.protocol === "https:" || url.protocol === "http:" || (allowMedia && url.protocol === "media:")));
}

const imageUrl = z.string().refine(value => publicReference(value, true));
const creditUrl = z.string().refine(value => publicReference(value, false)).nullable();
const publicDetails = {
  place_images: z.array(z.strictObject({
    image_url: imageUrl, caption: z.string().nullable(), credit: z.strictObject({
      provider: z.string(), source_url: creditUrl, license: z.string().nullable(),
      license_url: creditUrl, attribution: z.string().nullable(),
    }).nullable(),
  })),
  place_hours: z.array(z.strictObject({
    day: z.string(), opens_at: z.string().nullable(), closes_at: z.string().nullable(),
    is_closed: z.boolean(), closes_next_day: z.boolean().nullable(),
  })),
  place_prices: z.array(z.strictObject({
    label: z.string(), amount: z.string(), currency: z.string(), pricing_unit: z.string(),
  })),
};

function validatePublicCatalogRecord(change: CompactCatalogChange) {
  const allowed = publicFields[change.kind];
  if (!Object.hasOwn(publicFields, change.kind) || !change.record || change.record.id !== change.id) {
    throw new Error("Catalog snapshot contains an invalid record");
  }
  if (change.kind === "place" && change.record.publication_status !== undefined &&
      change.record.publication_status !== "published") throw new Error("Invalid catalog publication status");
  for (const [field, value] of Object.entries(change.record)) {
    if (!allowed?.has(field)) throw new Error("Unexpected compact catalog field");
    if (field === "aliases" || field === "vibes") {
      if (!Array.isArray(value) || value.some(entry => typeof entry !== "string")) {
        throw new Error("Invalid compact catalog list");
      }
    } else if (field === "rating_statistics") {
      if (!value || typeof value !== "object" || Array.isArray(value)) throw new Error("Invalid compact catalog rating");
      for (const [stat, aggregate] of Object.entries(value)) {
        if (!ratingFields.has(stat)) throw new Error("Unexpected compact catalog field");
        if (stat === "distribution") {
          if (!aggregate || typeof aggregate !== "object" || Array.isArray(aggregate) ||
              Object.entries(aggregate).some(([star, count]) => !starFields.has(star) || typeof count !== "number")) {
            throw new Error("Invalid compact catalog rating histogram");
          }
        } else if (!isScalar(aggregate)) throw new Error("Invalid compact catalog rating");
      }
    } else if (field === "place_images" || field === "place_hours" || field === "place_prices") {
      if (!publicDetails[field].safeParse(value).success) throw new Error("Invalid public catalog detail");
    } else if ((field === "cover_image_url" || field === "logo_url") && value) {
      if (!publicReference(value, true)) throw new Error("Catalog contains a nonpublic image reference");
    } else if (!isScalar(value)) throw new Error("Invalid compact catalog field");
  }
}

class PackWriter {
  private readonly stream = createGzip({ level: 6 });
  private readonly finished: Promise<void>;
  private readonly pendingPath: string;
  private records = 0;
  private places = 0;
  private expandedBytes = 0;
  private pending: string[] = [];
  private pendingBytes = 0;

  constructor(private readonly directory: string, private readonly scope: string, header: Header) {
    this.pendingPath = join(directory, `${scope}.part`);
    this.finished = pipeline(this.stream, createWriteStream(this.pendingPath, { flags: "wx" }));
    void this.finished.catch(() => undefined);
    const line = `${JSON.stringify(header)}\n`;
    this.expandedBytes = Buffer.byteLength(line);
    this.pending.push(line);
    this.pendingBytes = this.expandedBytes;
  }

  async write(change: CompactCatalogChange) {
    const line = `${JSON.stringify(change)}\n`;
    const length = Buffer.byteLength(line);
    this.expandedBytes += length;
    if (length > maxRecordBytes || this.expandedBytes > maxExpandedBytes || this.records >= maxPackRecords) {
      throw new CatalogPackLimitError("Catalog pack exceeds the supported client import limits");
    }
    this.pending.push(line);
    this.pendingBytes += length;
    if (this.pendingBytes >= gzipBatchBytes) await this.flush();
    this.records++;
    if (change.kind === "place" && change.record) this.places++;
  }

  async abort() {
    this.stream.destroy();
    await this.finished.catch(() => undefined);
  }

  private async flush() {
    if (this.pending.length === 0) return;
    const batch = this.pending.join("");
    this.pending = [];
    this.pendingBytes = 0;
    await new Promise<void>((resolve, reject) => this.stream.write(batch, error => error ? reject(error) : resolve()));
  }

  async finish(header: Header, governorateIds: string[], publicBase: string): Promise<CatalogPack> {
    await this.flush();
    this.stream.end();
    await this.finished;
    const { size } = await stat(this.pendingPath);
    if (size <= 0 || size > maxPackBytes) throw new CatalogPackLimitError("Compressed catalog pack exceeds the publication limit");
    const hash = createHash("sha256");
    const file = createReadStream(this.pendingPath);
    file.on("data", bytes => hash.update(bytes));
    const unzip = createGunzip();
    const unzipFinished = pipeline(file, unzip);
    void unzipFinished.catch(() => undefined);
    const lines = createInterface({ input: unzip, crlfDelay: Infinity });
    let total = 0;
    let places = 0;
    for await (const line of lines) {
      if (total === 0 && line !== JSON.stringify(header)) throw new Error("Catalog snapshot header mismatch");
      if (total > 0) {
        const entry = JSON.parse(line) as CompactCatalogChange;
        if (entry.record ? entry.id !== entry.record.id : header.from_revision === undefined) {
          throw new Error("Catalog snapshot contains an invalid record");
        }
        if (entry.kind === "place" && entry.record) {
          if (!governorateIds.includes(String(entry.record.governorate_id))) throw new Error("Catalog snapshot coverage mismatch");
          places++;
        }
      }
      total++;
    }
    await unzipFinished;
    if (total !== this.records + 1 || places !== this.places) throw new Error("Catalog snapshot counts mismatch");
    const checksum = hash.digest("hex");
    const filename = `${this.scope}-${checksum}.ndjson.gz`;
    await rename(this.pendingPath, join(this.directory, filename));
    return {
      url: `${publicBase}/${catalogSnapshotPrefix}/${header.generation}/${header.revision}/${filename}`,
      record_count: this.records, place_count: this.places, byte_count: size, compression: "gzip",
      sha256: checksum, governorate_ids: governorateIds,
    };
  }
}

export async function buildCatalogSnapshot(directory: string, header: Header,
  entries: AsyncIterable<CompactCatalogChange>, publicBase: string, previous?: PreviousSnapshot): Promise<CatalogSnapshot> {
  headerSchema.parse(header);
  const full = new PackWriter(directory, "full", header);
  const governors = new Map<string, { country: string; writer: PackWriter }>();
  const definitions: CompactCatalogChange[] = [];
  let definitionsWritten = false;
  async function writePackDefinitions() {
    if (definitionsWritten) return;
    for (const [id, { country, writer }] of governors) {
      for (const change of definitions) {
        if (change.kind === "country" && change.id !== country) continue;
        if (change.kind === "governorate" && change.id !== id) continue;
        if (change.kind === "area" && change.record?.governorate_id !== id) continue;
        await writer.write(change);
      }
    }
    definitionsWritten = true;
  }
  try {
    for await (const change of entries) {
      if (!change.record) throw new Error("Cannot export a catalog tombstone");
      validatePublicCatalogRecord(change);
      if (change.kind === "place") {
        await writePackDefinitions();
        const pack = governors.get(String(change.record.governorate_id));
        if (!pack) throw new Error("Discoverable place has no verified governorate");
        await Promise.all([full.write(change), pack.writer.write(change)]);
        continue;
      }
      if (definitionsWritten) throw new Error("Catalog definitions must precede places");
      definitions.push(change);
      await full.write(change);
      if (change.kind === "governorate") {
        if (!/^[a-z0-9_-]+$/.test(change.id)) throw new Error("Invalid catalog governorate identifier");
        governors.set(change.id, {
          country: String(change.record.country_id), writer: new PackWriter(directory, change.id, header),
        });
      }
      if (definitions.length > 50_000) throw new Error("Catalog definition limit exceeded");
    }
    await writePackDefinitions();
    const packs = [...governors];
    const governorates: CatalogPack[] = [];
    for (const [id, { writer }] of packs) governorates.push(await writer.finish(header, [id], publicBase));
    const manifest: CatalogSnapshotManifest = {
      schema_version: header.schema_version, generation: header.generation, revision: header.revision, cursor: header.cursor,
      full: await full.finish(header, packs.map(([id]) => id), publicBase),
      governorates,
    };
    if (previous?.manifest.generation === manifest.generation &&
        previous.manifest.schema_version === manifest.schema_version &&
        new URL(previous.manifest.full.url).origin === new URL(publicBase).origin &&
        BigInt(previous.manifest.revision) < BigInt(manifest.revision)) {
      const delta = await buildCatalogDelta(directory, header, manifest, publicBase, previous);
      if (delta) {
        const chain = [delta];
        // A missing older archive only breaks the prefix that depends on it.
        // Clients before the surviving chain can install the new full archive.
        for (const retained of (previous.manifest.deltas ?? []).slice(-(retainedDeltas - 1)).reverse()) {
          if (!await readPreviousPack(previous, retained)) break;
          chain.unshift(retained);
        }
        manifest.deltas = chain;
      }
    } else if (previous?.manifest.full.url === manifest.full.url && previous.manifest.deltas) {
      manifest.deltas = previous.manifest.deltas;
    }
    const temporary = join(directory, "manifest.json.part");
    await writeFile(temporary, JSON.stringify(manifest), { flag: "wx" });
    await rename(temporary, join(directory, "manifest.json"));
    return { directory, manifest };
  } finally {
    await Promise.all([full.abort(), ...[...governors.values()].map(({ writer }) => writer.abort())]);
  }
}

function compareRecords(left: CompactCatalogChange, right: CompactCatalogChange) {
  return left.kind === right.kind ? (left.id < right.id ? -1 : left.id === right.id ? 0 : 1) :
    compactCatalogKinds.indexOf(left.kind) - compactCatalogKinds.indexOf(right.kind);
}

async function* readVerifiedPack(bytes: Buffer, manifest: CatalogSnapshotManifest,
  pack: CatalogPack | Delta = manifest.full): AsyncGenerator<CompactCatalogChange> {
  if (bytes.length !== pack.byte_count || sha256(bytes) !== pack.sha256) throw new Error("Local catalog pack verification failed");
  const input = Readable.from([bytes]);
  const gzip = createGunzip();
  const finished = pipeline(input, gzip);
  void finished.catch(() => undefined);
  const lines = createInterface({ input: gzip, crlfDelay: Infinity });
  const scope = new Set(pack.governorate_ids);
  const toRevision = "to_revision" in pack ? pack.to_revision : manifest.revision;
  const fromRevision = "from_revision" in pack ? pack.from_revision : undefined;
  let count = 0;
  let places = 0;
  let expanded = 0;
  let previous: CompactCatalogChange | undefined;
  try {
    for await (const line of lines) {
      const length = Buffer.byteLength(line);
      expanded += length + 1;
      if (expanded > maxExpandedBytes || length > maxRecordBytes || count > pack.record_count) {
        throw new Error("Catalog pack exceeds the supported client import limits");
      }
      if (count++ === 0) {
        const header = archiveHeaderSchema.parse(JSON.parse(line));
        if (header.generation !== manifest.generation || header.revision !== toRevision ||
            header.from_revision !== fromRevision || typeof header.cursor !== "string" ||
            !header.cursor || header.cursor.length > 4096 ||
            (toRevision === manifest.revision && header.cursor !== manifest.cursor) ||
            header.schema_version !== manifest.schema_version) {
          throw new Error("Catalog snapshot header mismatch");
        }
      } else {
        const record = JSON.parse(line) as CompactCatalogChange;
        if (!compactCatalogKinds.includes(record.kind) || typeof record.id !== "string" ||
            Object.keys(record).some(key => key !== "kind" && key !== "id" && key !== "record") ||
            (!record.record && (fromRevision === undefined || record.record !== null))) {
          throw new Error("Catalog snapshot contains an invalid record");
        }
        if (record.record) {
          validatePublicCatalogRecord(record);
          if (record.kind === "place") {
            if (!scope.has(String(record.record.governorate_id))) throw new Error("Catalog snapshot coverage mismatch");
            places++;
          }
        }
        if (previous && compareRecords(previous, record) >= 0) throw new Error("Catalog snapshot records are out of order");
        previous = record;
        yield record;
      }
    }
    await finished;
    if (count !== pack.record_count + 1 || places !== pack.place_count) throw new Error("Catalog snapshot counts mismatch");
  } finally {
    lines.close();
    gzip.destroy();
    await finished.catch(() => undefined);
  }
}

function content(record: CompactCatalogChange) {
  if (record.kind !== "place" || !record.record) return record.record;
  // The projection includes the export revision on every place, even when its public fields stayed the same.
  const { revision: _, ...fields } = record.record;
  return fields;
}

async function readPreviousPack(previous: PreviousSnapshot, pack: CatalogPack) {
  try {
    const bytes = await previous.readPack(pack);
    return bytes.length === pack.byte_count && sha256(bytes) === pack.sha256 ? bytes : null;
  } catch (error) {
    if (error instanceof CatalogPackIntegrityError || (error as NodeJS.ErrnoException).code === "ENOENT") return null;
    throw error;
  }
}

async function buildCatalogDelta(directory: string, header: Header, manifest: CatalogSnapshotManifest,
  publicBase: string, previous: PreviousSnapshot): Promise<Delta | null> {
  const from = revisionSchema.parse(previous.manifest.revision);
  const deltaHeader = { ...header, from_revision: from };
  const oldBytes = await readPreviousPack(previous, previous.manifest.full);
  if (!oldBytes) return null;
  const newBytes = await readFile(join(directory, basename(manifest.full.url)));
  const before = readVerifiedPack(oldBytes, previous.manifest);
  const after = readVerifiedPack(newBytes, manifest);
  const scope = `delta-${from}`;
  const writer = new PackWriter(directory, scope, deltaHeader);
  try {
    let [left, right] = await Promise.all([before.next(), after.next()]);
    let changes = 0;
    while (!left.done || !right.done) {
      const order = left.done ? 1 : right.done ? -1 : compareRecords(left.value, right.value);
      if (changes === maxDeltaRecords) throw new CatalogPackLimitError("Catalog delta exceeds its record limit");
      if (order < 0 && !left.done) {
        await writer.write({ kind: left.value.kind, id: left.value.id, record: null });
        changes++;
      } else if (!right.done && (left.done || order > 0 || !isDeepStrictEqual(content(left.value), content(right.value)))) {
        await writer.write(right.value);
        changes++;
      }
      if (order <= 0) left = await before.next();
      if (order >= 0) right = await after.next();
    }
    const pack = await writer.finish(deltaHeader, manifest.full.governorate_ids, publicBase);
    if (pack.byte_count < manifest.full.byte_count) return { ...pack, from_revision: from, to_revision: manifest.revision };
    await unlink(join(directory, basename(pack.url)));
    return null;
  } catch (error) {
    if (!(error instanceof CatalogPackLimitError)) throw error;
    await writer.abort();
    await unlink(join(directory, `${scope}.part`)).catch(error => {
      if ((error as NodeJS.ErrnoException).code !== "ENOENT") throw error;
    });
    return null;
  } finally {
    await Promise.all([before.return(undefined), after.return(undefined), writer.abort()]);
  }
}

export async function exportCatalogSnapshot(db: PrismaClient, outputDirectory: string, publicBase: string,
  previous?: PreviousSnapshot, options?: { deferWhileImporting: boolean }) {
  return db.$transaction(async tx => {
    await tx.$executeRaw`SET TRANSACTION READ ONLY`;
    const state = await tx.catalog_state.findUniqueOrThrow({ where: { catalog_key: "places" } });
    if (options?.deferWhileImporting) {
      const [lease] = await tx.$queryRaw<Array<{ active: boolean }>>`
        SELECT EXISTS(SELECT FROM place_sync_locks WHERE expires_at>transaction_timestamp()) AS active`;
      if (lease?.active) throw new CatalogImportInProgressError("Catalog import is still running");
    }
    const revision = state.revision.toString();
    const generation = state.generation_id;
    const header = {
      schema_version: compactCatalogSchemaVersion, generation, revision,
      cursor: encodeChangeCursor({ generation, revision }),
      rating_prior: await readCatalogRatingPrior(tx, { generation, revision }),
    };
    async function* entries() {
      let position: CompactCatalogPosition = { kind: "", id: "" };
      while (true) {
        const batch = await compactCatalogEntries(tx, position, 500);
        if (!batch.length) return;
        for (const change of await projectCompactCatalog(tx, batch, revision, true)) yield change;
        position = batch.at(-1)!;
      }
    }
    return buildCatalogSnapshot(await mkdtemp(join(outputDirectory, "places-")), header, entries(), publicBase, previous);
  }, { isolationLevel: Prisma.TransactionIsolationLevel.RepeatableRead, timeout: 300_000 });
}

type SnapshotStorage = Pick<R2StorageAdapter, "read" | "stat" | "writeConditional">;
type VerifyPack = (pack: CatalogPack) => Promise<void>;
type RollbackTarget = { generation: string; revision: string; sha256: string; expectedSha256: string };

const digestSchema = z.string().regex(/^[a-f0-9]{64}$/);
const revisionSchema = z.string().regex(/^(0|[1-9][0-9]{0,18})$/);
const headerSchema = z.strictObject({
  schema_version: z.literal(compactCatalogSchemaVersion),
  generation: z.uuid(),
  revision: revisionSchema,
  cursor: z.string().min(1).max(4096),
  rating_prior: z.strictObject({ count: z.int().min(0), sum: z.number().min(0), weight: z.number().min(1) }),
});
const archiveHeaderSchema = headerSchema.extend({ from_revision: revisionSchema.optional() });
const packSchema = z.strictObject({
  url: z.url({ protocol: /^https$/ }),
  record_count: z.int().min(0).max(maxPackRecords),
  place_count: z.int().min(0),
  byte_count: z.int().min(1).max(maxPackBytes),
  compression: z.literal("gzip"),
  sha256: digestSchema,
  governorate_ids: z.array(z.string().min(1).max(240)),
});
const manifestSchema = headerSchema.omit({ rating_prior: true }).extend({
  full: packSchema,
  governorates: z.array(packSchema),
  deltas: z.array(packSchema.extend({ from_revision: revisionSchema, to_revision: revisionSchema }))
    .max(retainedDeltas).optional(),
});

export function parseCatalogManifest(bytes: Buffer): CatalogSnapshotManifest {
  if (!bytes.length || bytes.length > maxManifestBytes) throw new Error("Catalog manifest exceeds the publication limit");
  const manifest = manifestSchema.parse(JSON.parse(bytes.toString("utf8")));
  const deltas = manifest.deltas ?? [];
  if (deltas.some((delta, index) => BigInt(delta.from_revision) >= BigInt(delta.to_revision) ||
      delta.record_count > maxDeltaRecords ||
      delta.to_revision !== (deltas[index + 1]?.from_revision ?? manifest.revision))) {
    throw new Error("Published catalog manifest has a disconnected delta chain");
  }
  for (const pack of [manifest.full, ...manifest.governorates, ...deltas]) catalogPackKey(manifest, pack);
  return manifest;
}

function catalogPackKey(manifest: CatalogSnapshotManifest, pack: CatalogPack) {
  const url = new URL(pack.url);
  const revision = "to_revision" in pack ? (pack as Delta).to_revision : manifest.revision;
  const prefix = `${catalogSnapshotPrefix}/${manifest.generation}/${revision}`;
  const pattern = new RegExp(`^[a-z0-9_-]+-${pack.sha256}\\.ndjson\\.gz$`);
  if (url.username || url.password || url.search || url.hash || url.origin !== new URL(manifest.full.url).origin ||
      url.pathname !== `/${prefix}/${basename(url.pathname)}` || !pattern.test(basename(url.pathname)) ||
      pack.place_count > pack.record_count) throw new Error("Invalid catalog pack URL or counts");
  return url.pathname.slice(1);
}

async function readRemotePack(storage: SnapshotStorage, manifest: CatalogSnapshotManifest, pack: CatalogPack) {
  const remote = await storage.read(catalogPackKey(manifest, pack), pack.byte_count);
  if (!remote || remote.length !== pack.byte_count || sha256(remote) !== pack.sha256) {
    throw new CatalogPackIntegrityError("R2 catalog pack verification failed");
  }
  return remote;
}

function archivedManifestKey(manifest: { generation: string; revision: string }, digest: string) {
  return `${catalogSnapshotPrefix}/${manifest.generation}/${manifest.revision}/manifest-${digest}.json`;
}

async function archiveManifest(storage: SnapshotStorage, manifest: CatalogSnapshotManifest, bytes: Buffer) {
  const digest = sha256(bytes);
  const key = archivedManifestKey(manifest, digest);
  await storage.writeConditional(key, bytes, "application/json", immutableCache, null);
  if (!(await storage.read(key, maxManifestBytes))?.equals(bytes)) throw new Error("R2 rollback manifest verification failed");
  return digest;
}

export async function readPublishedCatalogSnapshot(storage: SnapshotStorage, generation: string):
  Promise<(PreviousSnapshot & { digest: string }) | undefined> {
  const bytes = await storage.read(catalogManifestKey(generation), maxManifestBytes);
  if (!bytes) return undefined;
  const manifest = parseCatalogManifest(bytes);
  if (manifest.generation !== generation) throw new Error("Published catalog manifest has an unexpected generation");
  return { manifest, digest: sha256(bytes), readPack: pack => readRemotePack(storage, manifest, pack) };
}

/** Stage immutable files and a verified rollback manifest without moving the live pointer. */
export async function stageCatalogSnapshot(snapshot: CatalogSnapshot, storage: SnapshotStorage, verifyPack?: VerifyPack) {
  const bytes = Buffer.from(JSON.stringify(snapshot.manifest));
  const manifest = parseCatalogManifest(bytes);
  for (const pack of [manifest.full, ...manifest.governorates, ...(manifest.deltas ?? [])]) {
    const key = catalogPackKey(manifest, pack);
    const local = await readFile(join(snapshot.directory, basename(key))).catch(error => {
      if ("from_revision" in pack && (error as NodeJS.ErrnoException).code === "ENOENT") return null;
      throw error;
    });
    if (local) {
      for await (const _ of readVerifiedPack(local, manifest, pack)) { /* validate archive before uploading */ }
      await storage.writeConditional(key, local, "application/gzip", immutableCache, null);
    }
    const remote = await readRemotePack(storage, manifest, pack);
    if (!local) for await (const _ of readVerifiedPack(remote, manifest, pack)) { /* validate retained archive */ }
    await verifyPack?.(pack);
  }
  return archiveManifest(storage, manifest, bytes);
}

/** One conditional manifest update commits the already verified immutable files. */
export async function publishCatalogSnapshot(snapshot: CatalogSnapshot, storage: SnapshotStorage, verifyPack?: VerifyPack,
  beforeCommit?: () => Promise<void>) {
  const { manifest } = snapshot;
  const key = catalogManifestKey(manifest.generation);
  const bytes = Buffer.from(JSON.stringify(manifest));
  await stageCatalogSnapshot(snapshot, storage, verifyPack);
  for (let attempt = 0; attempt < 4; attempt++) {
    const previous = await storage.stat(key);
    if (previous) {
      if (!previous.etag) throw new Error("Published catalog manifest has no ETag");
      const existing = await storage.read(key, maxManifestBytes);
      if (!existing) throw new Error("Published catalog manifest could not be read");
      const current = parseCatalogManifest(existing);
      if (current.generation !== manifest.generation) throw new Error("Published catalog manifest has an unexpected generation");
      if (existing.equals(bytes)) return true;
      if (BigInt(current.revision) >= BigInt(manifest.revision)) return false;
      await archiveManifest(storage, current, existing);
      // R2 does not allow repeated writes to the same key in a one-second window.
      if ((await storage.stat(key))?.etag !== previous.etag) continue;
    }
    await beforeCommit?.();
    if (await storage.writeConditional(key, bytes, "application/json", manifestCache, previous?.etag ?? null)) {
      return true;
    }
    await delay(1100);
  }
  throw new Error("Concurrent catalog publication. Retry with the same verified snapshot.");
}

/** Restore one reviewed immutable manifest against an explicitly identified live pointer. */
export async function rollbackCatalogSnapshot(target: RollbackTarget, storage: SnapshotStorage, verifyPack?: VerifyPack,
  beforeCommit?: () => Promise<void>) {
  z.uuid().parse(target.generation);
  revisionSchema.parse(target.revision);
  digestSchema.parse(target.sha256);
  digestSchema.parse(target.expectedSha256);
  const key = catalogManifestKey(target.generation);
  const previous = await storage.stat(key);
  const current = await storage.read(key, maxManifestBytes);
  if (!previous?.etag || !current || sha256(current) !== target.expectedSha256) {
    throw new Error("Current catalog manifest changed");
  }
  const currentManifest = parseCatalogManifest(current);
  const bytes = await storage.read(archivedManifestKey(target, target.sha256), maxManifestBytes);
  if (!bytes || sha256(bytes) !== target.sha256) throw new Error("R2 rollback manifest verification failed");
  const manifest = parseCatalogManifest(bytes);
  if (currentManifest.generation !== target.generation ||
      manifest.generation !== target.generation || manifest.revision !== target.revision ||
      BigInt(manifest.revision) > BigInt(currentManifest.revision)) throw new Error("Invalid catalog rollback target");
  for (const pack of [manifest.full, ...manifest.governorates, ...(manifest.deltas ?? [])]) {
    const remote = await readRemotePack(storage, manifest, pack);
    for await (const _ of readVerifiedPack(remote, manifest, pack)) { /* validate rollback archive */ }
    await verifyPack?.(pack);
  }
  await beforeCommit?.();
  if ((await storage.stat(key))?.etag !== previous.etag ||
      !await storage.writeConditional(key, bytes, "application/json", manifestCache, previous.etag)) {
    throw new Error("Current catalog manifest changed");
  }
}
