import assert from "node:assert/strict";
import test from "node:test";
import { getMediaConfig } from "../src/config/media.js";
import { recordVerifiedCatalog } from "../src/services/places/catalog-publication-state.js";
import { publicCatalogPublication } from "../src/services/places/catalog-snapshot-config.js";

const publicProfile = {
  R2_ACCOUNT_ID: "fixture-account",
  R2_ACCESS_KEY_ID: "fixture-access-key",
  R2_SECRET_ACCESS_KEY: "fixture-secret-key",
  R2_PUBLIC_BUCKET_NAME: "catalog-fixture",
  R2_PUBLIC_BASE_URL: "https://catalog-fixture.r2.dev",
  PLACES_CATALOG_SNAPSHOTS_ENABLED: "true",
};

test("the public catalog configuration works without private storage and rejects an ambiguous bucket", () => {
  const publicOnly = getMediaConfig(publicProfile);
  assert.equal(publicOnly.provider, "unavailable");
  assert.equal(publicOnly.configurationError, "R2_BUCKET_NAME");
  assert.equal(publicOnly.publicBaseUrlConfigured, true);
  const incorrectPrivate = getMediaConfig({ ...publicProfile, NODE_ENV: "production",
    R2_BUCKET_NAME: "wrong-fixture", EXPECTED_R2_PRIVATE_BUCKET: "private-fixture" });
  assert.equal(incorrectPrivate.provider, "unavailable");
  assert.equal(incorrectPrivate.publicBaseUrlConfigured, true);
  assert.equal(getMediaConfig({ ...publicProfile, R2_BUCKET_NAME: publicProfile.R2_PUBLIC_BUCKET_NAME })
    .publicBaseUrlConfigured, false);
  const copiedAccessKey = "a".repeat(32);
  assert.equal(getMediaConfig({ ...publicProfile, R2_ACCESS_KEY_ID: copiedAccessKey,
    R2_SECRET_ACCESS_KEY: copiedAccessKey }).configurationError, "R2_SECRET_ACCESS_KEY");
});

test("catalog version advertisement follows the verified publication for the authoritative generation", () => {
  const old = Object.entries(publicProfile).map(([key, value]) => {
    const previous = process.env[key];
    process.env[key] = value;
    return [key, previous] as const;
  });
  try {
    const generation = "7bd2044b-b460-4702-957c-aea18c840ce1";
    assert.equal(publicCatalogPublication(generation, 17n), null);
    recordVerifiedCatalog(generation, "16", "fixture-digest", "2026-12-04T12:00:00.000Z");
    const publication = publicCatalogPublication(generation, 17n);
    assert.equal(publication?.url, `${publicProfile.R2_PUBLIC_BASE_URL}/catalog/places/v1/${generation}/manifest.json`);
    assert.equal(publication?.revision, "16");
    assert.equal(publication?.publishedAt, "2026-12-04T12:00:00.000Z");
    assert.equal(publicCatalogPublication(generation, 15n), null);
    assert.equal(publicCatalogPublication("another-generation", 17n), null);
  } finally {
    for (const [key, value] of old) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
  }
});
