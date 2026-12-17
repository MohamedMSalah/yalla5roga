# Compact discovery release and recovery

**Blocked until explicit release approval.** See the [current release and rollback procedure](PLACES_API_CUTOVER.md). The [results](../audit/PLACES_COMPACT_REPLAY.md) and [coverage tables](../audit/PLACES_COMPACT_COUNTS.md) describe isolated copies. The scope proposed for review is public search and nearby discovery plus authenticated history. Smart Meetup remains online. No new external service, map tile package or routing data is required.

## Resume locally

Run from backend with PowerShell 7, Node 24, installed pnpm dependencies, generated Prisma client, local Python venv, PostgreSQL 18.7/PostGIS, pg_trgm, UTF-8 and the private December inputs from [operations](../development/PLACES_OPERATIONS.md). Use the same OS identity as the fixture. Verify the cluster directory, absence of another server on 15469 and available disk first. Never load .env.device or a hosted database profile. Keep workers off.

```powershell
$ErrorActionPreference='Stop'
$PSNativeCommandUseErrorActionPreference=$true
$env:PGHOST='127.0.0.1'
$env:PGUSER='fixture'
$env:PGPORT='15469'
$env:PGDATABASE='yalla_test_compact'
$env:PGCLIENTENCODING='UTF8'
$env:PYTHONUTF8='1'
$env:NODE_ENV='test'
$env:DATABASE_URL='postgresql://fixture@127.0.0.1:15469/yalla_test_compact?sslmode=disable'
$env:DIRECT_URL=$env:DATABASE_URL
$env:YALLA_TEST_DATABASE_URL=$env:DATABASE_URL
$bin=(Resolve-Path .places-data/v2-rehearsal/pgsql/bin).Path
$pg=(Resolve-Path .places-data/nationwide-1216/pg).Path
$out=(Resolve-Path .places-data/national-pilot/compact).Path
& "$bin/pg_ctl.exe" -D $pg -l "$out/postgres.log" -o "-h 127.0.0.1 -p 15469" -w start
& "$bin/psql.exe" -X -c "SELECT current_database(),inet_server_addr(),inet_server_port(),current_setting('data_directory'),revision FROM catalog_state"
& ./scripts/places-compact-stage.ps1
& "$bin/psql.exe" -X -c "SELECT count(*) FROM places" -c "SELECT count(*) FROM discoverable_places"
.places-data/venv/Scripts/python.exe scripts/places-compact-report.py
```

The default staging script verifies hashes, rebuilds private aggregate inputs from the cached decisions, performs dry runs and checks conflicts. Expect four already-applied selections on the existing copy. Stop on any mismatch. The frozen original and second selection digests are in the script. The second selection must be frozen after the first cohort only. The current copy has already applied both. Never replace a mismatched digest with the latest output.

For a **fresh, absent** yalla_test_compact only, first clone the stopped-client yalla_test_pilot at revision 9690 with 8,053 rows and 7,674 visible. Do not overwrite either existing copy. The SQL rehearsal is for a physical disposable clone and does not mark Prisma migration history. The final migration was also rehearsed independently in yalla_test_compact_verify.

```powershell
& "$bin/createdb.exe" -T yalla_test_pilot yalla_test_compact
& "$bin/psql.exe" -X -1 -v ON_ERROR_STOP=1 -f prisma/migrations/20261216010000_compact_discovery_search/migration.sql
& ./scripts/places-compact-stage.ps1 -ApplyLocal
```

Run the following checks on the compact clone only. The API probe temporarily suppresses a fixture row, restores it in a finally block and advances the local revision. Check for zero compact_fixture suppressions on interruption. Do not point generic regression suites at this data.

```powershell
.places-data/venv/Scripts/python.exe scripts/places-cohort.py
& "$bin/psql.exe" -X -f scripts/places-observations.sql
# On first rehearsal only, make a new private pg_dump -Fc before changing brands.
node --import tsx scripts/places-branches.mjs
node --import tsx scripts/places-compact-check.mjs
& "$bin/psql.exe" -X -f scripts/places-compact-scale.sql
pnpm exec tsc --noEmit
.places-data/venv/Scripts/python.exe -m unittest discover -s tests -p 'test_places*.py'
& "$bin/psql.exe" -X -c "SELECT count(*) FROM pg_stat_activity WHERE backend_type='client backend' AND pid<>pg_backend_pid()"
# Only when zero clients and this session started the verified cluster
& "$bin/pg_ctl.exe" -D $pg stop -m smart -w -t 120
Remove-Item Env:YALLA_TEST_DATABASE_URL
Remove-Item Env:DATABASE_URL
Remove-Item Env:DIRECT_URL
node --import tsx --import ./tests/support/isolated-database.ts --test --test-concurrency=1 tests/places-ingestion.test.ts tests/places-cache.test.ts tests/places-catalog.test.ts
Set-Location ../flutter
dart analyze
flutter --suppress-analytics --no-version-check test --no-pub --concurrency=1 "--dart-define=NEARBY_FIXTURE=$out/real.json" test/nearby_discovery_test.dart test/catalog_startup_test.dart test/discover_location_access_test.dart test/discover_viewport_pagination_test.dart test/discover_local_browsing_test.dart test/offline_places_page_test.dart test/sqlite_catalog_query_test.dart test/local_catalog_search_test.dart
flutter --suppress-analytics --no-version-check build apk --debug --no-pub --flavor device --target-platform android-arm64 --dart-define=APP_ENV=development --dart-define=API_BASE_URL=http://127.0.0.1:3000
```

## Proposed production sequence

1. Obtain explicit approval for a target-specific plan. Confirm the Neon project, branch, database yalla5roga_database_v2, direct TLS role and current migration checksums. Freeze the reviewed release SHA, provider releases, licenses, source IDs and conflict exceptions. Rehearse against an isolated copy of the actual target. Never use the compact staging runner or database dump to populate production.
2. The earlier selection stage projected **1,357 inserts, zero rewrites to existing place rows, 13 hidden inserts, 19 existing visibility holds and zero category changes** only if the target is identical to the 8,053-row starting clone. For a target matching the previous 8,028 baseline, account separately for the earlier 25 inserts and previous 379 holds. Neither baseline is assumed for production. Stop on drift, re-run the audited importer with fresh identity checks, and obtain approval for the exact new diff. Keep the 22,795 area holds and other unresolved rows private. The recovery confidence override and generated selections are isolated only. A reviewed production cohort with real approval records is still required.
3. Resolve rights for the actual combined projection. Check OSM credit, ODbL obligations and any database offer, Overture upstream sources, CDLA, Apache notices, CC0 evidence and boundary terms against the [license register](../audit/PLACES_LICENSE_REPORT.md). Supply offline notices and links on both surfaces. Keep GeoNames, Wikidata and chain leads out of the release. Verify actual Neon storage/compute, memory and API egress under concurrent load. Unknown usage blocks publication. Reserve room for backup, GIN build, WAL, rollback and growth. Budget the per-process cell and cursor stores separately.
4. Pause writers and publication, take an encrypted backup and Neon snapshot, verify a restore to an isolated branch and capture generation, revision, source links, all place and relationship fingerprints. Follow the [production runbook](../development/PRODUCTION_DEPLOYMENT.md). Check pending migrations with `node scripts/project-command.mjs production prisma migrate status` from backend. In order, review **20261216000000_place_contributions** if pending, then **20261216010000_compact_discovery_search**. The latter installs pg_trgm, two immutable functions and a GIN expression index. Budget a write lock. Abort if any unrelated migration is pending. After approval only, use `node scripts/project-command.mjs production prisma migrate deploy`. Verify grants for the runtime role and measure an Arabic and English plan.
5. Deploy the backward-compatible API first. Verify health, 401 isolation, real positive history, suppression invalidation, rate limits, failure recovery and exact membership deltas. Apply only an approved insert/hold cohort under the normal lease, then reconcile source and ID counts, dependent tables, first-party reviews and revisions. Freeze release if visibility differs. Rehearse migration, permissions, dense-device scrolling, storage exhaustion, actual GPS, offline list and unavailable basemap on authorized devices before promoting Flutter.
6. Keep legacy traffic isolated during the [compatibility period](PLACES_API_CUTOVER.md). Review 558 provisional brand links separately from the earlier selection counts. No catalogue uploads or remote pruning are part of this release.
7. On regression, halt new imports and client rollout. Keep the compatible API available to installed clients. Expire process caches and invalidate affected API cursors. Suppress the exact new cohort reversibly without deleting identities or user references. Preserve valid policy holds. Use a rehearsed forward migration for schema corrections. For data recovery, restore the backup into a separate branch, reconcile subsequent writes and verify references before an approved cutover. Do not reset the shared database or restore an old client that silently downloads the country.
