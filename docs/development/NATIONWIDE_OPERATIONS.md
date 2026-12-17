# Operating the Egypt catalogue rehearsal

Use [the catalogue runbook](PLACE_CATALOG.md) for target verification, lease and resume options, import approval, rights, immutable publication and rollback. See [the December evidence](../audit/NATIONWIDE_CATALOG.md) for limitations. Run the following commands from `backend` with the repository's Node 24, pnpm and Python virtual environment containing `scripts/places-requirements.txt`. Keep datasets, logs and backups under ignored local storage. Never set a production URL for a test.

## Acquisition and audit

```sh
pnpm places:download --source=osm --all-governorates
pnpm places:download --source=overture --all-governorates
pnpm places:audit <osm-manifest> <overture-manifest>
pnpm places:evidence <audit-directory> <osm-manifest> --download
pnpm places:deduplicate <audit-directory>
```

The download wrappers use Python on PATH. Use `--reuse` for a cached release or `--overture-release=VERSION` for a reviewed release. The audit requires the two exact nationwide V3 scopes. It is always file-only. It writes a new `.places-data/audit-eg-*` folder, provider NDJSON evidence and a final `report.json` containing release and evidence digests. A folder missing the final report is incomplete. A subsequent audit creates a new folder. The full importer, separately, supports checkpoints.

The supplementary command uses the configured Python `PLACES_DATA_DIR` or `.places-data` cache. Specify `--cache DIR` for a separate staging directory. Omitting `--download` replays its cache of `gb.json`, `adm2.geojson`, `wikidata.json` and the three Egyptian chain GeoJSON files. To review a licensed Foursquare OS Places Parquet export, add `--fsq FILE.parquet --fsq-release VERSION`. Only use reviewed, local provider files. The script writes separate `*.review.ndjson` files and `supplementary.json`. No supplementary row can bypass curation or enter the public importer directly. Review names, location, duplicates, business status, brand evidence, access and licensing first. Do not substitute OSM identities for independent provider IDs.

The local comparison accepts only `YALLA_TEST_DATABASE_URL=postgresql://USER@127.0.0.1:PORT/yalla_test_nationwide?sslmode=disable` on an isolated host. It requires a migrated and seeded V2 catalogue rehearsal with reviewed source identities and polygons. Follow the [testing guide](TESTING.md) and use a separate database for each named suite. Verify backup restoration in another disposable target before changes. The comparison writes only temporary tables in a rolled-back transaction. It produces `reconciliation.ndjson` and `reconciliation.json`. Preserve rows with a `place_id` and no source in a private existing-place review list. Never turn these proposed decisions into automatic approvals.

The 16 December run reused `.places-data/osm-v3-ba2599db0964.manifest.json` and `.places-data/overture-v3-ba2599db0964.manifest.json`. Its local evidence is under `.places-data/audit-eg-XkBziG`. The raw provider files have SHA-256 values `9ae4e214349e035aacd4ac629376f06198a278bde5a4edca3ba3fa0df2280b3a` and `365bc117eba235363019570a7363a5daf4a976ee32a892dbf5f62dc1abd8f69a`. The isolated cluster, dump, logs, supplementary inputs and export directories are in `.places-data/nationwide-1216`. The PostgreSQL server is stopped. The rehearsal-only dump SHA-256 is `d2420537dc1dd72666dc46706f959d5f64d3f928f9ab92901d4b797a8869a925`. The original public baseline was loaded with the target-guarded local V2 release fixture. It is not a backup of live Neon.

## Rehearse and verify

```sh
pnpm places:sync --all-governorates --sources=osm,overture --manifest=osm:PATH,overture:PATH --mode=full --dry-run
node --import tsx scripts/nationwide-spatial-benchmark.mjs
pnpm exec tsc --noEmit
python -m unittest discover -s tests -p "test_places*.py"
pnpm exec tsx --test --import ./tests/support/isolated-database.ts tests/nationwide-staging.database.test.ts
```

The first command uses the existing importer and its own environment checks. Review its target independently. Do not assume a device profile is isolated. The file audit and the comparison above are separate from that importer. The snapshot commands use the loopback test URL with a test-only HTTPS `R2_PUBLIC_BASE_URL`. Without remote action flags they only write local files. Use the previous directory containing the exact manifest and its referenced files. Do not use stage, publish, rollback, prune or scheduling actions in production without approval. Roll back database suppressions by deactivating the specific reviewed suppressions and generating a new revision. Preserve every place UUID. For publication incidents, follow the expected-head rollback procedure in the runbook. Installed clients must recover forward with a new monotonic revision.

With a fresh `yalla_test_v2_catalog` fixture, use the suite below. Run the publisher separately with `yalla_test_publisher`. Set `CATALOG_SQLITE_TRANSPORT=true` for the dual-format checks. The staging test and spatial benchmark require `yalla_test_nationwide`.

```sh
pnpm exec tsx --test --test-concurrency=1 --import ./tests/support/isolated-database.ts tests/catalog-v2.database.test.ts tests/places-ingestion.test.ts tests/places-catalog.test.ts tests/catalog-compact.test.ts tests/places-sync*.test.ts tests/meetup*swagger*.test.ts tests/smart-meetup.test.ts tests/catalog-publication-contract.test.ts
pnpm exec tsx --test --import ./tests/support/isolated-database.ts tests/catalog-publisher.database.test.ts
```

From `flutter`, run host tests only. For each benchmark use the absolute path of the actual full archive beside its manifest.

```sh
flutter test --no-pub test/nearby_discovery_test.dart test/catalog_startup_test.dart
```

## Configuration and rollout

| Setting | Purpose |
| --- | --- |
| `PLACES_MIN_CONFIDENCE`, `PLACES_DUPLICATE_DISTANCE_METERS`, `PLACES_BATCH_SIZE` | Existing importer configuration. The offline comparison uses 0.70 confidence, 60 m and 1,000-row temporary batches. |
| `PLACES_EXPECTED_TARGET`, `PLACES_ENVIRONMENT` | Existing guarded operations. Verify database name, branch and role. |
| `PLACES_SCHEDULER_ENABLED`, `PLACES_SYNC_INTERVAL_SECONDS` | Disabled unless approved. 2,592,000 seconds gives 30 days after each completed run. Interruptible daily waits avoid timer overflow. |
| DISCOVER_NEARBY_RADIUS_METERS, DISCOVER_NEARBY_LIMIT, DISCOVER_CACHE_BYTES | Mobile cache defaults are 5000 metres, 5000 nearby places and 100000000 bytes. |

The pack experiments above are historical. See the [current workflow](../deployment/PLACES_API_CUTOVER.md). R2 credentials are confined to backend media.
