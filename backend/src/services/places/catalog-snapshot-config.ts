import { getMediaConfig } from "../../config/media.js";
import { compactCatalogSchemaVersion } from "../../datasources/places/catalog-compact.datasource.js";

export const catalogSnapshotPrefix = `catalog/places/v${compactCatalogSchemaVersion}`;

export function catalogManifestKey(generation: string) {
  return `${catalogSnapshotPrefix}/${generation}/manifest.json`;
}

export function publicCatalogManifestUrl(generation?: string) {
  if (process.env.PLACES_CATALOG_SNAPSHOTS_ENABLED !== "true" || !generation) return null;
  const media = getMediaConfig();
  return media.publicBaseUrlConfigured ? `${media.publicBaseUrl}/${catalogManifestKey(generation)}` : null;
}
