# Nationwide implementation checkpoint

Historical pilot evidence only. Resume with the [metro review](../audit/egypt27/metro/README.md).

**17 December 2026.** [API-only catalogue, source import and branch results](../audit/PLACES_API_CUTOVER.md) and [release and rollback](../deployment/PLACES_API_CUTOVER.md) supersede earlier archive instructions and counts. Production remains unchanged.

## Compact replay, 16 December 2026, after the regional pilot

Use the [current results](../audit/PLACES_COMPACT_REPLAY.md), [counts](../audit/PLACES_COMPACT_COUNTS.md) and [resume and release instructions](../deployment/PLACES_COMPACT_RELEASE.md). The original pilot is unchanged. The separate local yalla_test_compact clone finished with 9,410 IDs and 8,999 visible. All four selection replays inserted zero. The cluster is stopped. Production remains blocked. Earlier regional checkpoints below are historical.

## Final checkpoint, 16 December 2026 at 17:30 Cairo time

**Release is blocked.** Use [operations](PLACES_OPERATIONS.md) and the [release gates](../deployment/PLACES_RELEASE_PLAN.md). All times and file names below refer to this local checkout. Older entries describe intermediate checkpoints. The active local export is **slim-no2YWQ**, verified digest 0243562ef7aa630b8f18c3fdd69d98286eab747cd4c5207efae9d5a7a9d18b5a. Only the ignored backend cache points at it. All live services and schedules remain unchanged.

- Recovery, audit, normalization, replay and staging rehearsal completed on the available files. Acquisition is partial. See [inventory](../audit/PLACES_SOURCE_INVENTORY.md), [classification](../audit/PLACES_CLASSIFICATION_REPORT.md) and [licenses](../audit/PLACES_LICENSE_REPORT.md). No independent Foursquare export or combined redistribution clearance. The current area review, branch review and any merging of existing identities remain open.
- Added --reuse-normalized to scripts/places_gis.py and coverage tests to tests/test_places_gis.py. The first December attempt in national-pilot/dec-geo rejected different boundary hashes. The corrected run verifies all candidate coordinates against both independent releases and refuses any disagreement. Reuse **national-pilot/dec-geo-verified/coverage.json** and its hashed aggregate Parquet files. Both boundaries agreed for 24,621 candidates. Of 14,193 area holds, 12,874 have a single independent district hit. The [coverage report](../audit/PLACES_COVERAGE_REPORT.md) records every governorate and visible brand, category and area. Replayed cached Wikidata and chain evidence without a new acquisition.
- Application changes include the place_contributions migration, routes, validators, repository, use cases and Swagger, catalogue CLI and import guardrails, Smart Meetup spatial repository and bounded ranking, snapshot and retention code, backend cache and quota tools, Flutter Discover transport, ingestion, store, offline repository, Provider, Settings, localization, tests and benchmark. Reuse existing first-party review paths. [Architecture](../architecture/PLACES_ARCHITECTURE.md) describes opt-in and unconnected paths.
- Final validation passed 24 Python tests, ten publisher and retention cases and TypeScript analysis. CATALOG_RETENTION_DAYS is configurable with a 45-day default and pruning off. PNPM ai:sync and ai:check validated 42 skills and 30 adapters, updated zero. The 64 pre-existing index paths were unchanged. [Storage](../audit/PLACES_STORAGE_REPORT.md) and [free tier](../audit/PLACES_FREE_TIER_REPORT.md) document the failed mobile budget and server headroom. Remaining release work includes the compact client, verified live policy invalidation for the backend cache, representative graph and hosting tests and release approval.
- Resume from the verified digests in the runbook. The pilot is stopped. Do not use the device profile to start a database operation. No commit, push, release or production data change occurred.

## 17:23 Cairo time. Capacity and host verification

The latest source and review evidence, regional export and counts are in the 17:15 section below. Final SQL scale checks, independent Flutter host imports and APK inspection finished. PostgreSQL stopped cleanly at 17:18:50. The log is national-pilot/server.log. No active pilot client remained. The new backend/scripts/places-capacity.sql created only transaction-local fixtures and rolled back after measuring 610,983,936 bytes for 300k places with one source each. The 300k Flutter test failed the 45-minute timeout with a 1,341,792,256-byte partial database. Only the generated scratch fixture was cleaned up after writing timeout-sizes.json. Do not retry an unchanged 300k mobile layout. Scale gating is documented in the [benchmark report](../audit/PLACES_BENCHMARK_REPORT.md).

The new [operations guide](PLACES_OPERATIONS.md) documents source commands, verified checkpoint replay, PowerShell environment and safe restart. GIS now supports --memory-mb. Python tests passed 23 again after this change. Latest Dart analysis passed with 36 informational diagnostics. No staged file changes were requested. Pending work is storage and release reporting, repository checks and final handoff.

16 December 2026, Windows checkout. No commit, deployment, shared migration, publication, scheduler or device authorized. Preserve the pre-existing staged privacy and Docker changes as well as unrelated authentication, monitoring and Flutter work. Use backend as working directory unless specified. All paths starting with .places-data are ignored local files.

## Recovery inventory

1. Repository, review queues and November reconciliation inspected. See [primary outcomes](../audit/PLACES_REJECTION_ANALYSIS.md), [district replay](../audit/PLACES_COVERAGE_REPORT.md) and [original operations](NATIONWIDE_OPERATIONS.md). Completed evidence is reusable. The 285,730 OSM observations dated 2026-11-13 and 324,073 Overture 2026-11-18.0 observations are in the two .places-data/*-v3-ba2599db0964.manifest.json files. Source decisions and supplementary evidence are under .places-data/audit-eg-XkBziG. The baseline and ADM2 cache are under .places-data/nationwide-1216.
2. DuckDB and Parquet replay complete. scripts/places_gis.py and places-gis-analysis.mjs, tests/test_places_gis.py. Four GIS tests passed in the previous session. .places-data/gis-1216-final/complete.json records input and output hashes. Leads SHA-256 c3355c7116d7c63d56c201e02f8a0f76cd7563a21666f37dce0f8f1c60d5828e. Of 14,136 area holds, 12,817 have one district hit. These remain review evidence.
3. Isolated PostGIS restore yalla_test_pilot at 127.0.0.1 port 15469, PostgreSQL 18 data directory .places-data/nationwide-1216/pg. The contribution migration was applied locally. scripts/places-staging.mjs dry run and apply passed with 24,535 evidence rows across 27 governorates, 376 isolated holds and 7,652 visible of 8,028. No public additions. .places-data/national-pilot/stage-apply.log. New contribution and Smart Meetup code under src, prisma and tests requires regression verification.
5. December Geofabrik PBF acquisition complete, 179,515,296 bytes. Use .places-data/national-pilot/sources/osm-v3-ba2599db0964.manifest.json dated 2026-12-15. Overture STAC matched the existing release. Do not count two versions as additive.

## Resume

Check the completion files before running commands. Only rerun GIS into a new empty directory if inputs change. Use a locally configured test URL for the pilot. Never substitute a hosted database.

```powershell
$env:YALLA_TEST_DATABASE_URL="postgresql://fixture@127.0.0.1:15469/yalla_test_pilot?sslmode=disable"
python scripts/places_gis.py .places-data/audit-eg-XkBziG .places-data/osm-v3-ba2599db0964.manifest.json .places-data/overture-v3-ba2599db0964.manifest.json --cache .places-data/nationwide-1216 --output .places-data/gis-recheck --baseline .places-data/nationwide-1216/export/places-sUj6fE/manifest.json
node --import tsx scripts/places-staging.mjs --leads=.places-data/gis-1216-final/leads.ndjson --osm=.places-data/osm-v3-ba2599db0964.manifest.json --overture=.places-data/overture-v3-ba2599db0964.manifest.json
node --import tsx scripts/places-scale.mjs
```

## 16 December, 17:15 Cairo time. Verified regional build and replay

This checkpoint supersedes the earlier pilot counts and exports. The December supplement and comparison completed, with 625,420 current observations across the two main providers including 14,901 supplemental rows. Recovered three previously non-preliminary OSM IDs as candidates. Reuse national-pilot/comparison and recovery. The selection manifest digests in [operations](PLACES_OPERATIONS.md) apply only to the isolated pilot. 112 selected, 87 held before insertion, 25 inserted, three further holds, 22 additional staging-visible records. Replays added zero. SQL readback in national-pilot/final-db.log confirmed 8,053 distinct stored IDs, 7,674 visible, 51 area IDs and 23 brand IDs. The 761 active suppression rows include source holds and are not a count of distinct hidden venues.

Use the slim SQLite export at revision 9690, with 9577 as its direct predecessor. Never publish these experiments. Rechecked integrity and delta replay across 27 packages. Installed each nonempty package into an independent host Flutter store. The standalone backend cache opened in 3,296 ms. APK built for ARM64, 88,728,328 bytes, never installed. Post-projection TypeScript analysis passed, 17 follow-up backend passes with one skip, Python tests 23 passed. Host scale run and final analysis pending.

```powershell
.places-data/venv/Scripts/python.exe scripts/places_resume.py --baseline .places-data/gis-1216-final --audit .places-data/audit-eg-7oYzFz --osm .places-data/national-pilot/sources/osm-v3-ba2599db0964.manifest.json --supplement .places-data/national-pilot/supplement/osm-v3-ba2599db0964-3f1f286f51f7c48ecb980077.review.json --cache .places-data/nationwide-1216 --output .places-data/national-pilot/comparison
```



## Revised staging head, 17:01 local time

scripts/places-staging.mjs now supports digest-pinned local review batches and a follow-up conflict gate. With private reviewed-osm.json and reviewed-overture.json in national-pilot, the existing importer handled 112 hand-selected provider observations in two transactions. Of 25 inserts, three were withheld after address and nearby-name checks. The original 8,028 canonical IDs are retained. 8,053 total rows, 379 holds, **7,674 visible**. The earlier 7,677 export is superseded. Both selection replays returned already_applied and zero inserts. No production growth.

The superseded richer build was **places-nbgpOZ** at revision 9690, SHA-256 b923c81a30a79aff31bf2814aa92af2fa7f7b24e62f5a1e2c6e55e43f61124d1. The regional verification compared each SQLite payload with its NDJSON, checked integrity and replayed 27 scoped changes against revision 9577. Results in verified-regions.log and cache-final.log. The current index is 2,736,128 bytes. Do not use places-s60aeY, which predates the three conflict holds.

```powershell
```

Added scripts/places_submissions.py and tests/test_places_recovery.py. Python suite passed 21 tests. Quota test passed. Flutter follow-up passed 62 tests. Static analysis showed 36 information-level findings. The benchmark harness changed afterwards to select regional packs by digest. Rerun it and analysis. Pending measurements include 300k host and individual regions. Supplement-only OSM acquisition uses cached December PBF and writes .review.json with complete=false to prevent accidental import. Inspect national-pilot/supplement.log.

## Pending at recovery

Reclassify the original exclusions, audit December changes, check additional rights-cleared sources, quota and backend cache, validate regional deltas, Flutter and ratings, run regressions and complete release reports. Keep review and public counts separate. Further checkpoints below supersede this list.

## Recovery and classification

The new scripts/places_classify.py rechecked both Parquet files in 7.862 seconds. Reuse .places-data/national-pilot/recovery/complete.json, review.parquet and coverage.parquet. Of 1,503 flagged observations, 156 have an exact additional token, 319 have name or brand clues, 52 conflict and 976 retain provider-confidence holds. The independent GeoNames EG.zip dated 16 December contains 35,031 rows, including 739 governorate-clipped feature leads and one outside. No new public approvals. Run from backend to verify digests and reuse the checkpoint.

```powershell
.places-data/venv/Scripts/python.exe scripts/places_classify.py --gis .places-data/gis-1216-final --cache .places-data/nationwide-1216 --manifest .places-data/osm-v3-ba2599db0964.manifest.json --output .places-data/national-pilot/recovery --geonames .places-data/national-pilot/sources/EG.zip
```

December audit output is .places-data/audit-eg-7oYzFz. src/cli/places-reconcile.ts now applies the branch writer's strict nesting guard and withholds both unmatched sides of a duplicate. New PNPM commands are under backend/package.json. src/cli/places-sync.ts adds a hosted scheduler interlock. Flutter localization and the Discover detail summary now use the requested unrated text.

## Staging verification and application integration

- December audit and temporary reconciliation complete. See .places-data/audit-eg-7oYzFz/report.json and reconciliation.json. The latest paired run has 24,621 preliminary observations, 1,994 new leads, 14,193 area holds and no publication.
- Revision 9577 rebuilt against 8700 with scoped deltas in .places-data/national-pilot/exports/places-s1ybG7. Manifest b447954fc3c8b555002d07a3d77fc12a8f3e40e62ba7a05ddc00be79010f0a23. Three nonempty packages and 24 empty, all checks remain local.
- Backend full loopback regression 571 passed, eight skipped in national-pilot/regression.log. Dedicated catalogue, publisher, contribution, nationwide tests all passed separately in nationwide-1216/*dec16.log. Cache and delta follow-up 17 passed, one skipped. Flutter isolated host copy 492 passed and three skipped in national-pilot/flutter-all.log. Analyzer 46 infos. Recheck after the newest Settings preferences, credits and empty-region controls.

```powershell
pnpm places:quota-check
pnpm exec tsc --noEmit
```
