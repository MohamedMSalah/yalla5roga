import assert from "node:assert/strict";
import test from "node:test";
import { getMediaConfig } from "../src/config/media.js";

const publicProfile = {
  R2_ACCOUNT_ID: "fixture-account",
  R2_ACCESS_KEY_ID: "fixture-access-key",
  R2_SECRET_ACCESS_KEY: "fixture-secret-key",
  R2_PUBLIC_BUCKET_NAME: "catalog-fixture",
  R2_PUBLIC_BASE_URL: "https://catalog-fixture.r2.dev",
};

test("the public image configuration works without private storage and rejects an ambiguous bucket", () => {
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

import { CatalogRepository } from "../src/repositories/places/catalog.repository.js";
import { CatalogDatasource } from "../src/datasources/places/catalog.datasource.js";

test("legacy clients get an API cursor with no remote snapshot", async t => {
  const source = new CatalogDatasource();
  const generation = "11111111-1111-4111-8111-111111111111";
  t.mock.method(source, "version", async () => ({ generation, revision: "42" }));
  const version = await new CatalogRepository(source).version();
  assert.ok(version.cursor);
  assert.equal(version.manifest_url, null);
  assert.equal(version.published_revision, null);
  assert.equal(version.manifest_sha256, null);
});
