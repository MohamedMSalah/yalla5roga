import { createHash } from "node:crypto";
import { mkdir, readFile } from "node:fs/promises";
import { basename, join, resolve } from "node:path";
import { parseArgs } from "node:util";
import { getMediaConfig } from "../config/media.js";
import { R2StorageAdapter } from "../services/media/r2-storage.adapter.js";
import { verifyCatalogCdnManifest, verifyCatalogCdnPack } from "../services/places/catalog-cdn-verification.js";
import { loadCatalogEnvironment } from "./places-environment.js";

async function main() {
  const { values } = parseArgs({ options: {
    publish: { type: "boolean" },
    stage: { type: "boolean" },
    "expect-artifact": { type: "string" },
    previous: { type: "string" },
    rollback: { type: "string" },
    "expect-head": { type: "string" },
    "development-r2": { type: "boolean" },
    output: { type: "string", default: ".places-data/snapshots" },
    help: { type: "boolean", short: "h" },
  } });
  if (values.help) {
    console.log("pnpm places:snapshot [--output=DIR] [--previous=DIR] [--stage|--publish]");
    console.log("pnpm places:snapshot --publish --expect-artifact=SHA256");
    console.log("pnpm places:snapshot --rollback=REVISION:SHA256 --expect-head=SHA256");
    console.log("Add --development-r2 to use the explicitly approved R2 Public Development URL.");
    console.log("Without a publication action, export verified public data to local files.");
    return;
  }
  const remoteOperations = [values.publish, values.stage, values.rollback].filter(Boolean).length;
  if (remoteOperations > 1 || Boolean(values.rollback) !== Boolean(values["expect-head"]) ||
      values["expect-artifact"] && !values.publish ||
      values.previous && remoteOperations ||
      values["development-r2"] && !remoteOperations) throw new Error("Choose one snapshot publication action");
  await loadCatalogEnvironment();
  const [{ assertDatabaseV2, prisma }, { verifyPlacesTarget }, publisher,
    { automaticCatalogPublishing, catalogManifestKey }, { withCatalogPublicationLock }] = await Promise.all([
    import("../config/database.js"), import("../services/places/bulk-sync.js"), import("../services/places/catalog-snapshot.js"),
    import("../services/places/catalog-snapshot-config.js"), import("../services/places/catalog-publication-state.js"),
  ]);
  try {
    const target = await verifyPlacesTarget();
    await assertDatabaseV2();
    const media = getMediaConfig();
    let storage: R2StorageAdapter | undefined;
    if (remoteOperations) {
      const { accountId, accessKeyId, secretAccessKey, publicBucket, endpoint } = media.r2;
      const cdn = URL.parse(media.publicBaseUrl);
      if (target.loopback || process.env.PLACES_ENVIRONMENT !== "production" ||
          !accountId || !accessKeyId || !secretAccessKey || !publicBucket || !media.publicBaseUrlConfigured ||
          Boolean(cdn?.hostname.endsWith(".r2.dev")) !== Boolean(values["development-r2"]) ||
          process.env.EXPECTED_R2_ACCOUNT_ID?.trim() !== accountId ||
          process.env.EXPECTED_R2_PUBLIC_BUCKET?.trim() !== publicBucket) {
        throw new Error("Publishing requires the reviewed hosted database, R2 account, separate public bucket, and HTTPS CDN origin");
      }
      storage = new R2StorageAdapter({ accountId, accessKeyId, secretAccessKey, bucket: publicBucket, endpoint, privateReads: false });
      await storage.probe();
    }
    async function run(verifyLock?: () => Promise<void>) {
      const initial = await prisma.catalog_state.findUniqueOrThrow({ where: { catalog_key: "places" } });
      const origin = new URL(media.publicBaseUrl).origin;
      const manifestUrl = `${media.publicBaseUrl}/${catalogManifestKey(initial.generation_id)}`;
      const beforeCommit = async () => {
        const current = await prisma.catalog_state.findUniqueOrThrow({ where: { catalog_key: "places" } });
        if (current.generation_id !== initial.generation_id) throw new Error("Catalog generation changed during staging");
        await verifyLock?.();
      };
      if (values.rollback && storage) {
        if (automaticCatalogPublishing()) throw new Error("Pause automatic publication before rolling back the live manifest");
        const [revision, sha256, extra] = values.rollback.split(":");
        if (!revision || !sha256 || extra !== undefined) throw new Error("Use --rollback=REVISION:SHA256");
        await publisher.rollbackCatalogSnapshot({
          generation: initial.generation_id, revision, sha256, expectedSha256: values["expect-head"]!,
        }, storage, async pack => { await verifyCatalogCdnPack(pack, origin); }, beforeCommit);
        await verifyCatalogCdnManifest(manifestUrl, origin, sha256);
        console.log(JSON.stringify({ rolled_back_to: revision, manifest_sha256: sha256 }));
        return;
      }

      const output = resolve(values.output);
      let previous: Parameters<typeof publisher.exportCatalogSnapshot>[3] =
        storage ? await publisher.readPublishedCatalogSnapshot(storage, initial.generation_id) : undefined;
      if (values.previous) {
        const directory = resolve(values.previous);
        const manifest = publisher.parseCatalogManifest(await readFile(join(directory, "manifest.json")));
        previous = { manifest, readPack: pack => readFile(join(directory, basename(new URL(pack.url).pathname))) };
      }
      await mkdir(output, { recursive: true });
      const snapshot = await publisher.exportCatalogSnapshot(prisma, output, media.publicBaseUrl, previous,
        { deferWhileImporting: Boolean(storage) });
      if (storage && (initial.generation_id !== snapshot.manifest.generation || new URL(snapshot.manifest.full.url).origin !== origin)) {
        throw new Error("Catalog target changed during export. Export the current generation and approved origin before publishing.");
      }
      const digest = createHash("sha256").update(JSON.stringify(snapshot.manifest)).digest("hex");
      if (values["expect-artifact"] && values["expect-artifact"] !== digest) {
        throw new Error("The verified snapshot changed since staging");
      }
      let published = false;
      let cdnSamples;
      if (storage) {
        const verify = async (pack: typeof snapshot.manifest.full) => {
          if (pack.url === snapshot.manifest.full.url) {
            const first = await verifyCatalogCdnPack(pack, origin);
            const warm = await verifyCatalogCdnPack(pack, origin, { sampleRange: true });
            if (!values["development-r2"] && warm.cacheStatus !== "HIT") {
              throw new Error("The CDN did not serve the repeated full catalog request from its cache");
            }
            cdnSamples = { first, warm };
          } else await verifyCatalogCdnPack(pack, origin);
        };
        if (values.publish) {
          published = await publisher.publishCatalogSnapshot(snapshot, storage, verify, beforeCommit);
          if (!published) throw new Error("The CDN already has a newer or different catalog publication");
          await verifyCatalogCdnManifest(manifestUrl, origin, digest);
        } else await publisher.stageCatalogSnapshot(snapshot, storage, verify);
      }
      console.log(JSON.stringify({ directory: snapshot.directory, published, staged: Boolean(storage),
        manifest_sha256: digest, cdn_samples: cdnSamples, ...snapshot.manifest }, null, 2));
    }
    if (!storage) await run();
    else if (!await withCatalogPublicationLock(run)) throw new Error("Another catalog operation is running");
  } finally {
    await prisma.$disconnect();
  }
}

try { await main(); }
catch (error) {
  console.error(error instanceof Error ? error.message : "Catalog snapshot failed");
  process.exitCode = 1;
}
