import { getMediaConfig } from "../../config/media.js";
import { compactCatalogSchemaVersion } from "../../datasources/places/catalog-compact.datasource.js";
import { verifiedCatalogPublication } from "./catalog-publication-state.js";

export const catalogSnapshotPrefix = `catalog/places/v${compactCatalogSchemaVersion}`;

export function automaticCatalogPublishing() {
  return process.env.CATALOG_AUTO_PUBLISH_ENABLED === "true" &&
    process.env.SHARED_PRODUCTION_SERVICES !== "true";
}

export function catalogManifestKey(generation: string) {
  return `${catalogSnapshotPrefix}/${generation}/manifest.json`;
}

export function publicCatalogPublication(generation: string, authoritativeRevision: bigint) {
  if (process.env.PLACES_CATALOG_SNAPSHOTS_ENABLED !== "true") return null;
  const verified = verifiedCatalogPublication();
  if (!verified || verified.generation !== generation || BigInt(verified.revision) > authoritativeRevision) return null;
  const media = getMediaConfig();
  if (!media.publicBaseUrlConfigured) return null;
  return { ...verified, url: `${media.publicBaseUrl}/${catalogManifestKey(generation)}` };
}
