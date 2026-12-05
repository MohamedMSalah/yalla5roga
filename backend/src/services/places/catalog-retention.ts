import { createHash } from "node:crypto";
import type { R2StorageAdapter } from "../media/r2-storage.adapter.js";
import { catalogSnapshotPrefix } from "./catalog-snapshot-config.js";
import { parseCatalogManifest, readPublishedCatalogSnapshot, type CatalogSnapshotManifest } from "./catalog-snapshot.js";

const revisionDirectory = /^(0|[1-9][0-9]{0,18})\/(.+)$/;
const archivedName = /^manifest-([a-f0-9]{64})\.json$/;
const managedPack = /^(?:full|delta-[0-9]{1,19}|[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12})-[a-f0-9]{64}\.ndjson\.gz$/;
const maxInventoryObjects = 20_000;
const maxArchiveSize = 1024 * 1024;
const maxPruneObjects = 200;
const gracePeriodMs = 45 * 24 * 60 * 60_000;

type RetentionStorage = Pick<R2StorageAdapter, "list" | "read" | "delete" | "stat" | "writeConditional">;

/** Track only this generation's versioned objects. A legacy or unrelated key is never a prune candidate. */
export async function inspectCatalogRetention(storage: RetentionStorage, generation: string, now = Date.now()) {
  const live = await readPublishedCatalogSnapshot(storage, generation);
  if (!live) throw new Error("Catalog inventory requires a live manifest");
  const prefix = `${catalogSnapshotPrefix}/${generation}/`;
  const objects = await storage.list(prefix, maxInventoryObjects);
  const references = new Set<string>();
  function protect(manifest: CatalogSnapshotManifest) {
    for (const pack of [manifest.full, ...manifest.governorates, ...(manifest.deltas ?? [])]) {
      references.add(new URL(pack.url).pathname.slice(1));
    }
  }
  protect(live.manifest);
  const expiredManifests = [];
  const oldPacks = [];
  let bytes = 0;
  for (const object of objects) {
    if (!object.key.startsWith(prefix)) throw new Error("Catalog inventory contained an unexpected key");
    const match = revisionDirectory.exec(object.key.slice(prefix.length));
    if (!match) continue;
    const [, revision, name] = match;
    const archived = archivedName.exec(name!);
    if (!archived && !managedPack.test(name!)) continue;
    bytes += object.size;
    const expired = object.lastModified !== null && object.lastModified.getTime() <= now - gracePeriodMs;
    if (archived) {
      const [, digest] = archived;
      if (digest === live.digest) continue;
      if (expired) {
        expiredManifests.push(object.key);
        continue;
      }
      const manifestBytes = await storage.read(object.key, maxArchiveSize);
      if (!manifestBytes || createHash("sha256").update(manifestBytes).digest("hex") !== digest) {
        throw new Error("Catalog rollback manifest could not be verified for inventory");
      }
      const manifest = parseCatalogManifest(manifestBytes);
      if (manifest.generation !== generation || manifest.revision !== revision) {
        throw new Error("Catalog rollback manifest has an unexpected scope");
      }
      protect(manifest);
    } else if (expired) oldPacks.push(object.key);
  }
  return { digest: live.digest, bytes, expiredManifests, unreferencedPacks: oldPacks.filter(key => !references.has(key)) };
}

/** Caller holds the publication lock. Delete expired rollback pointers before deleting their packs. */
export async function pruneCatalogRetention(storage: RetentionStorage, generation: string,
  inventory: Awaited<ReturnType<typeof inspectCatalogRetention>>, verifyLock: () => Promise<void>) {
  const head = await readPublishedCatalogSnapshot(storage, generation);
  if (head?.digest !== inventory.digest) throw new Error("Catalog manifest changed during inventory");
  const keys = [...inventory.expiredManifests, ...inventory.unreferencedPacks].slice(0, maxPruneObjects);
  for (const key of keys) {
    await verifyLock();
    await storage.delete(key);
  }
  return keys.length;
}
