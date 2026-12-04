# Discover Local-First production release evidence

**Decision: NO-GO.** Publication to the production CDN, profile-mode acceptance on the Samsung Galaxy A56, and live airplane-mode recovery are release gates. Windows host tests measure SQLite and repository behavior. They cannot establish native MapLibre performance, basemap coverage or battery usage.

## Nine release gates

| Gate | Status | Evidence |
| --- | --- | --- |
| 1. Database V2 migration and recovery | Complete | Restored the pre-deploy Neon snapshot independently, rehearsed migration and rollback, corrected a restricted-role trigger permission defect, deployed through Prisma and verified live history, drift and row preservation. |
| 2. Public artifact distribution | Partial | Exported and independently verified production revision 8698. Versioned gzip, SHA-256, immutable uploads, bounded deltas and conditional publication and rollback passed loopback checks. Missing R2 and custom CDN settings block live publication and timings. |
| 3. Samsung Galaxy A56 | Pending | ADB enumerated zero connected devices. Startup, download, import, CPU, RAM, storage and battery need a connected target with a profile build. |
| 4. Airplane mode and reconnect | Partial | SQLite and repository coverage includes installed public rows, both scripts, fuzzy queries, filters and independent private pins. Physical offline restart, downloaded tiles, uncached tiles/images and reconnect require a connected device. |
| 5. Catalog import and storage | Partial | Windows FFI benchmark covers the public fixture and generated workloads. Full install stages rows in bounded batches, compacts fresh FTS metadata and reports download, preparation and indexing progress. The under-five-second Android goal remains unverified. |
| 6. SQLite search and scale | Partial | Arabic/English normalization, FTS5/token fallback, R-Tree/coordinate fallback and relevance ordering are covered by host tests. Large result sets still use a bounded candidate window. Relevance recall and paging completeness for dense searches remain a release risk. |
| 7. MapLibre | Partial | Source audit confirms native GeoJSON clustering, stable place IDs, buffered viewport queries with stale completion rejection, source-key checks, cached sprites and disposal. Native FPS, UI/raster frame times, jank, sustained RAM and battery need device traces. |
| 8. Catalog synchronization and requests | Partial | Verified multi-version CDN deltas and corrupt-edge full recovery through the Flutter repository. Each edge commits with its checkpoint and private pins survive. Installed rows remain readable during full staging. Request-path tests confirm zero ordinary remote Places data calls. OS termination, storage exhaustion and longer concurrent writes still need device fault testing. |
| 9. Regression and release qualification | Partial | Flutter passed 273 tests. A fresh serial PostGIS backend run passed 513 with zero failures and four opt-in skips. Two of the skipped cases passed separately. Live Valhalla and iOS acceptance remain pending. [Backend QA and all historical skips](DISCOVER_LOCAL_CATALOG_BACKEND_QA.md) |

## Windows baseline and measurement method

| Dataset and run | Gzip | SQLite | Install | Viewport P95 | Search P95 | Fuzzy P95 | Combined P95 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 8,028 places, historical Windows | 847 KiB | 69.5 MiB | 26.8 s | 27.1 ms | 76.3 ms | 96.0 ms | 4.2 ms |
| 8,028 places, release baseline | 867,347 B | 72,863,744 B | 51.172 s | 70.530 ms | 363.183 ms | 244.710 ms | 9.451 ms |
| 10,000 places, generated release baseline | 326,275 B | 47,452,160 B | 44.851 s | 104.289 ms | 355.904 ms | 281.600 ms | 79.815 ms |

The historical benchmark used the same 8,028-place archive. The Windows release baseline and subsequent tests ran while independent release checks used the same host. The 10,000-place results use generated bilingual names, location and filter distributions. The fixture is reproducible and less diverse than the national production catalog. Query timings use a fresh SQLite connection for the first-pass samples and a reused connection for warm samples. The Windows filesystem cache was left in service. First-pass runs use six samples per operation, so P90, P95 and P99 can coincide. The warm runs use 36 samples per operation. Recorded process RSS samples are host before/after observations and exclude native-device peaks.

The 10,000-place prebuilt experiment used a freshly generated, public-only SQLite file. Gzip verification, extraction, SQLite quick-check and representative FTS/R-Tree opens took 1.818 s. It increased transfer size from 326,275 B to 11,999,342 B. This experiment exercised Windows SQLite FFI. Android and iOS SQLite feature compatibility, production CDN transfer time and an atomic migration path for existing installs remain unverified. The release keeps gzip NDJSON.

<!-- BEGIN WINDOWS BENCHMARK RESULTS -->

### Current host runs

| Dataset | Records | Gzip bytes | SQLite bytes | Index bytes | Local install (s) | Status |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| 8,028 production export | 8,185 | 867,629 | 69,513,216 | 57,847,808 | 43.903 | Measured |
| 8,028 rehearsal fixture | 8,179 | 867,347 | 69,509,120 | 57,847,808 | 48.444 | Measured |
| 10,000 generated | 10,010 | 326,275 | 45,465,600 | 40,554,496 | 42.778 | Measured |
| 25,000 generated | 25,010 | 814,848 | 114,745,344 | 102,203,392 | 91.821 | Measured |
| 50,000 generated | 50,010 | 1,629,129 | 233,951,232 | 208,629,760 | 271.041 | Measured |
| 100,000 generated | 100,010 | 3,257,708 | 475,975,680 | 425,046,016 | 514.117 | Measured |
| 250,000 generated | 250,010 | 8,137,971 | 1,214,312,448 | 1,081,999,360 | 764.014 | Measured |

### Before and after for the matched fixtures

| Fixture | Import before → after | SQLite before → after | Warm viewport P95 | Warm search P95 | Warm fuzzy P95 | Warm combined P95 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 8,028 rehearsal fixture | 51.172 → 48.444 s | 69.5 → 66.3 MiB | 70.5 → 88.5 ms | 363.2 → 220.7 ms | 244.7 → 232.7 ms | 9.5 → 16.9 ms |
| 10,000 generated | 44.851 → 42.778 s | 45.3 → 43.4 MiB | 104.3 → 114.4 ms | 355.9 → 471.8 ms | 281.6 → 402.7 ms | 79.8 → 107.6 ms |

The new builds reduced measured import time and storage on both matched fixtures. Search and viewport timings varied across workloads under concurrent host activity. The 100 ms P95 search target is unmet in the measured Windows runs.

| Prebuilt fixture | NDJSON gzip bytes | SQLite gzip bytes | Verify, extract and open (s) |
| --- | ---: | ---: | ---: |
| 8,028 rehearsal fixture | 867,347 | 18,992,002 | 3.027 |
| 10,000 generated | 326,275 | 11,688,584 | 1.162 |

### First connection latency (ms)

| Dataset | Operation | N | P50 | P90 | P95 | P99 | Average | Maximum |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 8,028 production export | viewport | 6 | 46.10 | 61.79 | 61.79 | 61.79 | 45.44 | 61.79 |
| 8,028 production export | search | 6 | 119.87 | 199.08 | 199.08 | 199.08 | 134.27 | 199.08 |
| 8,028 production export | fuzzy | 6 | 130.90 | 289.99 | 289.99 | 289.99 | 167.32 | 289.99 |
| 8,028 production export | filter | 6 | 5.14 | 9.21 | 9.21 | 9.21 | 5.89 | 9.21 |
| 8,028 rehearsal fixture | viewport | 6 | 50.63 | 73.56 | 73.56 | 73.56 | 49.45 | 73.56 |
| 8,028 rehearsal fixture | search | 6 | 132.52 | 222.21 | 222.21 | 222.21 | 142.85 | 222.21 |
| 8,028 rehearsal fixture | fuzzy | 6 | 141.57 | 312.72 | 312.72 | 312.72 | 180.84 | 312.72 |
| 8,028 rehearsal fixture | filter | 6 | 6.59 | 9.11 | 9.11 | 9.11 | 6.54 | 9.11 |
| 10,000 generated | viewport | 6 | 48.88 | 66.12 | 66.12 | 66.12 | 50.59 | 66.12 |
| 10,000 generated | search | 6 | 90.61 | 247.62 | 247.62 | 247.62 | 125.59 | 247.62 |
| 10,000 generated | fuzzy | 6 | 86.06 | 245.16 | 245.16 | 245.16 | 101.84 | 245.16 |
| 10,000 generated | filter | 6 | 30.67 | 37.60 | 37.60 | 37.60 | 32.69 | 37.60 |
| 25,000 generated | viewport | 6 | 78.79 | 89.11 | 89.11 | 89.11 | 73.99 | 89.11 |
| 25,000 generated | search | 6 | 120.50 | 294.35 | 294.35 | 294.35 | 177.92 | 294.35 |
| 25,000 generated | fuzzy | 6 | 80.30 | 370.78 | 370.78 | 370.78 | 151.09 | 370.78 |
| 25,000 generated | filter | 6 | 44.09 | 72.48 | 72.48 | 72.48 | 48.87 | 72.48 |
| 50,000 generated | viewport | 6 | 244.73 | 1883.89 | 1883.89 | 1883.89 | 520.64 | 1883.89 |
| 50,000 generated | search | 6 | 373.11 | 1651.56 | 1651.56 | 1651.56 | 678.75 | 1651.56 |
| 50,000 generated | fuzzy | 6 | 331.49 | 4019.82 | 4019.82 | 4019.82 | 1123.34 | 4019.82 |
| 50,000 generated | filter | 6 | 162.59 | 236.89 | 236.89 | 236.89 | 184.84 | 236.89 |
| 100,000 generated | viewport | 6 | 399.80 | 410.48 | 410.48 | 410.48 | 364.59 | 410.48 |
| 100,000 generated | search | 6 | 399.18 | 2434.04 | 2434.04 | 2434.04 | 955.26 | 2434.04 |
| 100,000 generated | fuzzy | 6 | 388.04 | 2565.51 | 2565.51 | 2565.51 | 724.49 | 2565.51 |
| 100,000 generated | filter | 6 | 236.40 | 394.98 | 394.98 | 394.98 | 264.28 | 394.98 |
| 250,000 generated | viewport | 6 | 533.31 | 602.73 | 602.73 | 602.73 | 555.18 | 602.73 |
| 250,000 generated | search | 6 | 556.67 | 2538.83 | 2538.83 | 2538.83 | 1169.49 | 2538.83 |
| 250,000 generated | fuzzy | 6 | 652.18 | 2555.39 | 2555.39 | 2555.39 | 874.34 | 2555.39 |
| 250,000 generated | filter | 6 | 373.44 | 442.85 | 442.85 | 442.85 | 390.36 | 442.85 |

### Warm connection latency (ms)

| Dataset | Operation | N | P50 | P90 | P95 | P99 | Average | Maximum |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 8,028 production export | viewport | 36 | 42.83 | 56.95 | 68.52 | 97.75 | 42.50 | 97.75 |
| 8,028 production export | search | 36 | 58.62 | 156.39 | 165.12 | 174.04 | 70.67 | 174.04 |
| 8,028 production export | fuzzy | 36 | 75.44 | 194.54 | 264.52 | 285.53 | 99.32 | 285.53 |
| 8,028 production export | filter | 36 | 6.24 | 8.64 | 12.14 | 14.88 | 5.94 | 14.88 |
| 8,028 rehearsal fixture | viewport | 36 | 49.96 | 73.47 | 88.46 | 110.18 | 50.14 | 110.18 |
| 8,028 rehearsal fixture | search | 36 | 67.74 | 182.27 | 220.71 | 344.94 | 94.44 | 344.94 |
| 8,028 rehearsal fixture | fuzzy | 36 | 91.53 | 217.47 | 232.67 | 411.71 | 123.04 | 411.71 |
| 8,028 rehearsal fixture | filter | 36 | 7.81 | 12.44 | 16.91 | 17.88 | 7.63 | 17.88 |
| 10,000 generated | viewport | 36 | 62.73 | 98.60 | 114.44 | 155.45 | 66.41 | 155.45 |
| 10,000 generated | search | 36 | 99.23 | 365.74 | 471.82 | 869.00 | 174.39 | 869.00 |
| 10,000 generated | fuzzy | 36 | 97.11 | 271.71 | 402.70 | 461.18 | 123.86 | 461.18 |
| 10,000 generated | filter | 36 | 41.33 | 75.80 | 107.62 | 136.60 | 48.41 | 136.60 |
| 25,000 generated | viewport | 36 | 55.48 | 78.24 | 83.28 | 87.83 | 59.63 | 87.83 |
| 25,000 generated | search | 36 | 81.86 | 340.69 | 391.26 | 421.59 | 146.64 | 421.59 |
| 25,000 generated | fuzzy | 36 | 69.12 | 284.64 | 330.08 | 335.25 | 103.23 | 335.25 |
| 25,000 generated | filter | 36 | 38.84 | 53.67 | 55.19 | 61.92 | 41.35 | 61.92 |
| 50,000 generated | viewport | 36 | 236.41 | 299.39 | 339.49 | 530.83 | 251.62 | 530.83 |
| 50,000 generated | search | 36 | 296.80 | 1355.02 | 1375.13 | 1423.53 | 598.77 | 1423.53 |
| 50,000 generated | fuzzy | 36 | 322.03 | 1312.18 | 1445.13 | 1679.22 | 448.74 | 1679.22 |
| 50,000 generated | filter | 36 | 166.69 | 195.40 | 196.21 | 229.95 | 168.03 | 229.95 |
| 100,000 generated | viewport | 36 | 419.74 | 534.96 | 587.81 | 697.95 | 429.41 | 697.95 |
| 100,000 generated | search | 36 | 554.99 | 2368.48 | 2599.01 | 2638.05 | 988.31 | 2638.05 |
| 100,000 generated | fuzzy | 36 | 571.98 | 2050.22 | 2254.95 | 2256.06 | 719.21 | 2256.06 |
| 100,000 generated | filter | 36 | 307.66 | 397.33 | 423.45 | 476.58 | 318.39 | 476.58 |
| 250,000 generated | viewport | 36 | 532.32 | 608.92 | 614.51 | 616.07 | 552.14 | 616.07 |
| 250,000 generated | search | 36 | 548.40 | 2536.32 | 2564.40 | 2730.44 | 1167.98 | 2730.44 |
| 250,000 generated | fuzzy | 36 | 644.90 | 2541.24 | 2552.09 | 2560.94 | 866.48 | 2560.94 |
| 250,000 generated | filter | 36 | 377.35 | 444.48 | 449.37 | 450.79 | 391.63 | 450.79 |

<!-- END WINDOWS BENCHMARK RESULTS -->

A read-only Windows SQLite 3.50.4 `EXPLAIN QUERY PLAN` used the R-Tree virtual index for the viewport subquery and a temporary B-tree for viewport ordering. Prefix and trigram lookups used the respective primary keys. Combined vibe membership used the covering `catalog_vibe_row` index. These plans describe representative host SQL. Native SQLite query planning and sustained map performance remain unmeasured.

## Flutter verification

- The latest full Flutter run passed 273 tests and skipped the opt-in benchmark, which ran separately. Coverage includes catalog schema compatibility, checksum mismatch and range resume, alternate writing-system search, combined filters, fallback without FTS5/R-Tree, stale snapshot rejection, temporarily closed venues, interrupted API and snapshot imports, and private-pin preservation.
- Two repository-to-SQLite integration tests installed a two-edge CDN chain across skipped revisions. A corrupt second edge recovered through a full archive. Both scenarios checked a deletion, a place/category/image update, preservation of a private pin and zero compact API delta requests.
- Full `dart analyze` exited successfully with 34 existing informational style findings and zero errors or warnings. No DTD or running app was present for hot reload.
- The Flutter-to-Express smoke used a dedicated local V2 database and checked persisted social operations. [Backend QA and individual skip statuses](DISCOVER_LOCAL_CATALOG_BACKEND_QA.md)
- The Discover request-path regression counts calls at the repository boundary after installation. It observed zero ordinary remote Places data calls and one version probe on activation. CDN downloads, ordinary tile traffic, image transfers and explicit detail APIs have separate request paths.
- The final Windows Android build produced a 103,478,466-byte device-flavor profile APK with `lib/arm64-v8a/libapp.so`. Its SHA-256 is `9e94533b747b6ec19b24296dc94a3570dc8f94faa0c8549ad39ebb453ae79fad`. The build used a 2 GiB Gradle heap and two workers. ADB again enumerated zero devices after the rebuild. Android production signing and the hosted HTTPS API origin remain unconfigured. iOS build verification requires macOS and Xcode.

## Catalog publication verification

The focused publisher suite passed 15 tests. It used AWS SDK requests against a loopback S3-compatible fixture, followed by anonymous HTTP reads that checked compressed SHA-256, gzip cache headers, byte range and the manifest pointer. This exercised immutable writes, staging, conditional manifest promotion and rollback. Live Cloudflare edge caching, propagation, transfer times and production publication remain blocked by absent R2 and CDN settings. The production configuration also lacks the reviewed HTTPS API base and has snapshots disabled.

The shared 8,028-place archive was 867,347 bytes. At gzip level 6, 64 KiB batching preserved byte identity and reduced paired Windows serialization plus archive verification from a 1,659 ms median to 1,138 ms. The trial used five samples per implementation and included the full and three regional archives. It excluded database reads, CDN transfer and device installation. Increasing the gzip level from 6 to 9 reduced the full archive to 856,820 bytes in a separate compression trial and increased CPU time. The producer retains level 6.

The read-only production export took about 160 seconds from its first query through the final live head check. Revision `8698` in generation `f01da307-10c5-47f6-b21a-1ed80f4d51ab` contains 8,028 public places and 8,185 records. The full archive was 867,629 bytes compressed and 9,160,146 bytes expanded. Its SHA-256 is `c7f559ca0bd4d4ec6ff587226ce13e1de8896f278779ffc9e18e8b53e2beb515`. The three regional packs total 820,735 bytes. Independent verification checked archive bytes, duplicate IDs, visibility, allowed fields and declared coverage. The output is local under `backend/.places-data/release-production-catalog/places-qHJGpH`. Its manifest uses placeholder URLs and must be regenerated for the reviewed CDN before upload.

| Regional pack | Places | Gzip bytes |
| --- | ---: | ---: |
| Cairo | 5,201 | 534,898 |
| Giza | 1,472 | 147,967 |
| Alexandria | 1,355 | 137,870 |

Production publication requires the approved source and attribution release notices, target-verified public/private bucket settings and an anonymous HTTPS custom hostname. See the [catalog release commands and rollback procedure](../development/PLACE_CATALOG.md).

## Production database verification

Prisma applied `20261204000000_compact_catalog_change_dependencies` on `yalla5roga_database_v2.public` at 14:10 Cairo on December 4. The live ledger reports checksum `89d34d581f3f5c4f2bd5fe98ee2fcc717b07602e56e9e5b2b266127286c39e39` and no rollback. All nine migrations are current. Prisma diff is empty and PostgreSQL objects match both isolated replays. Counts and aggregate row digests matched across 94 application tables before and after migration. Live PostGIS retained 164 foreign keys, four GiST indexes, 8,028 eligible places across three governorates and zero invalid constraints, indexes or public geometries. A Cairo viewport plan used `places_location_idx`.

The pre-deploy Neon snapshot `snap-sparkling-mud-avuiysyf` was 124,076,032 bytes. Restore was verified on a separate branch with the eight original migration records and identical public venue counts. The exact ninth SQL passed there and on local PostgreSQL 18.7/PostGIS 3.7.0. Local rollback assertions and the restricted-role regression passed. The live target runs PostgreSQL 18.7/PostGIS 3.6.4. Hosted configuration exposes the owner login only. The restricted-writer test used an isolated role. [Database deployment receipt](DISCOVER_LOCAL_CATALOG_DATABASE_DEPLOYMENT.json)

## Recovery

- **Database.** Preserve the pre-deploy Neon snapshot and evidence. Restore it first to an isolated branch for comparison. If live writes have continued, reconcile affected state and apply a reviewed forward correction. A production branch replacement requires explicit coordination and reconciliation of writes made after the snapshot.
- **CDN.** Verify an immutable archive and its checksum before updating the active manifest. Restore an archived verified manifest with the exact current digest and conditional update from the [publication runbook](../development/PLACE_CATALOG.md). Older installed clients can retain the latest valid checkpoint. For catalog removals, publish a forward revision with the correct contents and revocations.
- **Device.** Keep the last committed SQLite rows when downloads fail, compatibility checks reject an artifact, or staging is interrupted. Matching partial bytes resume with Range if supported. Full archives replace staging only after validation. Public catalog recovery leaves account-owned locations and downloaded basemap packs in their independent stores.

## On-device acceptance still required

With the Samsung A56 connected, run matched cold/warm profile sessions, log download and import separately, and capture DevTools UI and raster frames over stable and rapid movement across Cairo, Giza and Alexandria. Also capture Android CPU, peak and sustained memory, storage, battery and leak observations. Repeat the browse sequence after installing both a public catalog and the relevant basemap packs, restarting in airplane mode, and reconnecting. Exercise exact, prefix, infix, alias, typo and Arabic/English inputs, combined filters, map pins/clusters, place cards, private pins, missing tile/photo fallbacks and supported range recovery. Report Places requests independently of version probes, CDN transfers, image requests and tile traffic. [Flutter profile-mode guidance](https://docs.flutter.dev/perf/ui-performance)

## Documentation and file inventory

The [Discover implementation inventory](../development/DISCOVER_LOCAL_CATALOG.md#changed-files) lists the preexisting worktree changes reviewed for this release. The files below were added or edited during the release work. The system architecture diagram now includes both snapshot and delta delivery. No ER relationship changed.

**Added**

- `backend/src/services/places/catalog-cdn-verification.ts`
- `docs/audit/DISCOVER_LOCAL_CATALOG_BACKEND_QA.md`
- `docs/audit/DISCOVER_LOCAL_CATALOG_DATABASE_DEPLOYMENT.json`
- `docs/audit/DISCOVER_LOCAL_CATALOG_RELEASE.md`

**Edited**

- `.gitattributes`
- `backend/prisma/migrations/20261204000000_compact_catalog_change_dependencies/migration.sql`
- `backend/src/cli/places-snapshot.ts`
- `backend/src/repositories/meetups/meetup-spatial.repository.ts`
- `backend/src/services/places/catalog-snapshot.ts`
- `backend/tests/catalog-compact.test.ts`
- `backend/tests/catalog-v2.database.test.ts`
- `database/test_integrity.sql`
- `docs/API_CONTRACTS.md`
- `docs/BACKEND_ARCHITECTURE.md`
- `docs/DATABASE_ARCHITECTURE.md`
- `docs/FLUTTER_ARCHITECTURE.md`
- `docs/SYSTEM_ARCHITECTURE.md`
- `docs/SYSTEM_DESIGN.md`
- `docs/development/DISCOVER_LOCAL_CATALOG.md`
- `docs/development/PLACE_CATALOG.md`
- `docs/development/PRODUCTION_DEPLOYMENT.md`
- `docs/development/SMART_MEETUP_SEARCH.md`
- `docs/development/TESTING.md`
- `flutter/lib/core/localization/l10n.dart`
- `flutter/lib/features/discover/data/datasources/catalog_snapshot.dart`
- `flutter/lib/features/discover/data/datasources/catalog_snapshot_download.dart`
- `flutter/lib/features/discover/data/datasources/catalog_snapshot_download_io.dart`
- `flutter/lib/features/discover/data/datasources/local_catalog_search.dart`
- `flutter/lib/features/discover/data/datasources/places_catalog_index.dart`
- `flutter/lib/features/discover/data/datasources/places_catalog_ingestion.dart`
- `flutter/lib/features/discover/data/datasources/places_local_store.dart`
- `flutter/lib/features/discover/data/repositories/discover_catalog_sync.dart`
- `flutter/lib/features/discover/data/repositories/discover_repository_impl.dart`
- `flutter/lib/features/discover/domain/repositories/discover_repository.dart`
- `flutter/lib/features/discover/presentation/pages/discover_page.dart`
- `flutter/lib/features/discover/presentation/providers/discover_map_provider.dart`
- `flutter/lib/features/discover/presentation/widgets/discover_results_status.dart`
- `flutter/test/catalog_snapshot_download_test.dart`
- `flutter/test/discover_catalog_benchmark_test.dart`
- `flutter/test/discover_local_browsing_test.dart`
- `flutter/test/local_catalog_search_test.dart`
- `flutter/test/map_selection_test.dart`
- `flutter/test/viewport_storage_test.dart`

The release work removed zero source files.
