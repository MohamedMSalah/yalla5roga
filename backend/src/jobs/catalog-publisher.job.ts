import { createHash } from "node:crypto";
import { mkdtemp, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { prisma } from "../config/database.js";
import { getMediaConfig } from "../config/media.js";
import { setDependency } from "../monitoring/health.js";
import { scheduleJob } from "../monitoring/jobs.js";
import { errorCode, logger } from "../monitoring/logger.js";
import { collect } from "../monitoring/metrics.js";
import { R2StorageAdapter } from "../services/media/r2-storage.adapter.js";
import { verifyPlacesTarget } from "../services/places/bulk-sync.js";
import {
  automaticCatalogPublishing, catalogManifestKey,
} from "../services/places/catalog-snapshot-config.js";
import {
  recordVerifiedCatalog, verifiedCatalogPublication, withCatalogPublicationLock,
} from "../services/places/catalog-publication-state.js";
import { verifyCatalogCdnManifest, verifyCatalogCdnPack } from "../services/places/catalog-cdn-verification.js";
import { inspectCatalogRetention, pruneCatalogRetention } from "../services/places/catalog-retention.js";
import {
  CatalogImportInProgressError, exportCatalogSnapshot, publishCatalogSnapshot, readPublishedCatalogSnapshot,
} from "../services/places/catalog-snapshot.js";

export function catalogPublisherSettings(env: NodeJS.ProcessEnv) {
  if (env.PLACES_CATALOG_SNAPSHOTS_ENABLED !== "true" ||
      env.SHARED_PRODUCTION_SERVICES === "true" || env.CATALOG_AUTO_PUBLISH_ENABLED !== "true") return null;
  const rawInterval = env.CATALOG_PUBLISH_INTERVAL_MS?.trim();
  const interval = rawInterval ? Number(rawInterval) : 300_000;
  if (!Number.isInteger(interval) || interval < 60_000 || interval > 3_600_000 ||
      (rawInterval && !/^\d+$/.test(rawInterval))) throw new Error("CATALOG_PUBLISH_INTERVAL_MS");
  const media = getMediaConfig(env);
  const { accountId, accessKeyId, secretAccessKey, publicBucket, endpoint } = media.r2;
  if (!media.publicBaseUrlConfigured || !accountId || !accessKeyId ||
      !secretAccessKey || !publicBucket ||
      accountId !== env.EXPECTED_R2_ACCOUNT_ID?.trim() ||
      publicBucket !== env.EXPECTED_R2_PUBLIC_BUCKET?.trim()) throw new Error("EXPECTED_R2_PUBLIC_BUCKET");
  if (env.NODE_ENV === "production" && new URL(media.publicBaseUrl).hostname.endsWith(".r2.dev")) {
    throw new Error("R2_PUBLIC_BASE_URL");
  }
  return { interval, base: media.publicBaseUrl, prune: env.CATALOG_PRUNE_ENABLED === "true",
    storage: { accountId, accessKeyId, secretAccessKey, bucket: publicBucket, endpoint } };
}

export function startCatalogPublisher() {
  const settings = catalogPublisherSettings(process.env);
  if (!settings) {
    setDependency("catalog_publisher", automaticCatalogPublishing() ? "degraded" : "disabled");
    return startManualCatalogProbe();
  }
  const { interval, base, prune } = settings;
  const storage = new R2StorageAdapter({ ...settings.storage, privateReads: false });
  const origin = new URL(base).origin;
  setDependency("catalog_publisher", "pending");
  setDependency("catalog_manifest", "pending");
  setDependency("catalog_retention", "pending");
  let inventoryDay = "";
  let inventoryMetrics = { catalog_inventory_bytes: 0, catalog_inventory_expired_manifests: 0, catalog_inventory_unreferenced_packs: 0 };
  collect("catalog_retention", () => inventoryMetrics);
  return scheduleJob("catalog_publisher", interval, async () => {
    try {
      const state = await prisma.catalog_state.findUniqueOrThrow({ where: { catalog_key: "places" } });
      const generation = state.generation_id;
      const manifestUrl = `${base}/${catalogManifestKey(generation)}`;
      const published = await readPublishedCatalogSnapshot(storage, generation);
      if (!published || BigInt(published.manifest.revision) < state.revision) {
        const acquired = await withCatalogPublicationLock(async verifyLock => {
          if ((await verifyPlacesTarget()).loopback) throw new Error("Catalog publishing requires a reviewed hosted database");
          const current = await readPublishedCatalogSnapshot(storage, generation);
          if (current && BigInt(current.manifest.revision) >= state.revision) {
            await checkPublicManifest(storage, generation, manifestUrl, origin);
            return;
          }
          const directory = await mkdtemp(join(tmpdir(), "yalla-public-catalog-"));
          try {
            const snapshot = await exportCatalogSnapshot(prisma, directory, base, current, { deferWhileImporting: true });
            if (snapshot.manifest.generation !== generation) throw new Error("Catalog generation changed during export");
            const committed = await publishCatalogSnapshot(snapshot, storage, async pack => {
              await verifyCatalogCdnPack(pack, origin, { sampleRange: pack.url === snapshot.manifest.full.url });
            }, async () => {
              const authoritative = await prisma.catalog_state.findUniqueOrThrow({ where: { catalog_key: "places" } });
              if (authoritative.generation_id !== generation) throw new Error("Catalog generation changed during staging");
              await verifyLock();
            });
            const digest = createHash("sha256").update(JSON.stringify(snapshot.manifest)).digest("hex");
            await checkPublicManifest(storage, generation, manifestUrl, origin, committed ? digest : undefined);
          } catch (error) {
            if (!(error instanceof CatalogImportInProgressError)) throw error;
            if (current) await checkPublicManifest(storage, generation, manifestUrl, origin);
          } finally {
            await rm(directory, { recursive: true, force: true });
          }
        });
        if (!acquired) return;
      } else {
        await checkPublicManifest(storage, generation, manifestUrl, origin);
      }
      setDependency("catalog_publisher", "ready");
      const day = new Date().toISOString().slice(0, 10);
      if (verifiedCatalogPublication()?.generation === generation && inventoryDay !== day) {
        await withCatalogPublicationLock(async verifyLock => {
          inventoryDay = day;
          const inventory = await inspectCatalogRetention(storage, generation);
          inventoryMetrics = { catalog_inventory_bytes: inventory.bytes,
            catalog_inventory_expired_manifests: inventory.expiredManifests.length,
            catalog_inventory_unreferenced_packs: inventory.unreferencedPacks.length };
          if (prune) await pruneCatalogRetention(storage, generation, inventory, verifyLock);
          setDependency("catalog_retention", "ready");
        }).catch(error => {
          setDependency("catalog_retention", "degraded");
          logger.warn({ errorCode: errorCode(error) }, "Catalog artifact inventory failed");
        });
      }
    } catch (error) {
      setDependency("catalog_manifest", "degraded");
      setDependency("catalog_publisher", "degraded");
      throw error;
    }
  }, { maxRetryIntervalMs: Math.max(interval, 30 * 60_000) });
}

async function checkPublicManifest(storage: R2StorageAdapter, generation: string, manifestUrl: string, origin: string,
  newlyVerifiedDigest?: string) {
  const snapshot = await readPublishedCatalogSnapshot(storage, generation);
  if (!snapshot || new URL(snapshot.manifest.full.url).origin !== origin) throw new Error("Catalog manifest unavailable");
  if (snapshot.digest !== verifiedCatalogPublication()?.digest && snapshot.digest !== newlyVerifiedDigest) {
    const { full, governorates, deltas = [] } = snapshot.manifest;
    for (const pack of [full, ...governorates, ...deltas]) {
      await verifyCatalogCdnPack(pack, origin, { sampleRange: pack === full });
    }
  }
  const { publishedAt } = await verifyCatalogCdnManifest(manifestUrl, origin, snapshot.digest);
  recordVerifiedCatalog(generation, snapshot.manifest.revision, snapshot.digest, publishedAt);
  setDependency("catalog_manifest", "ready");
}

function startManualCatalogProbe() {
  if (process.env.PLACES_CATALOG_SNAPSHOTS_ENABLED !== "true") return () => {};
  const media = getMediaConfig();
  const { accountId, accessKeyId, secretAccessKey, publicBucket, endpoint } = media.r2;
  if (!media.publicBaseUrlConfigured || !accountId || !accessKeyId || !secretAccessKey || !publicBucket) {
    setDependency("catalog_manifest", "degraded");
    return () => {};
  }
  const base = media.publicBaseUrl;
  const origin = new URL(base).origin;
  const storage = new R2StorageAdapter({ accountId, accessKeyId, secretAccessKey,
    bucket: publicBucket, endpoint, privateReads: false });
  setDependency("catalog_manifest", "pending");
  return scheduleJob("catalog_manifest_probe", 300_000, async () => {
    try {
      const { generation_id: generation } = await prisma.catalog_state.findUniqueOrThrow({ where: { catalog_key: "places" } });
      await checkPublicManifest(storage, generation, `${base}/${catalogManifestKey(generation)}`, origin);
    } catch (error) {
      setDependency("catalog_manifest", "degraded");
      throw error;
    }
  }, { maxRetryIntervalMs: 30 * 60_000 });
}
