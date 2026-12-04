# Automatic Discover catalog and map cache verification

**Production NO-GO.** The Windows suite verifies the public catalog and map fallback logic. Release still requires a published CDN endpoint and native acceptance on the Galaxy A56 and iOS. The production profile in this checkout has empty API and R2 public URLs.

## Implementation and ownership

App dependency creation starts the existing Discover repository's public job before session restoration. Firebase and local session setup remain on the startup path. Catalog I/O and Crashlytics initialization run independently. Discover observes the repository's current phase and committed catalog changes. Routine map and search queries use SQLite when complete coverage is available. Explicit online detail reads and account operations still use their APIs.

The transfer journal stores artifact identity, compressed size and checksum, committed bytes, segment digests, ETag, retry and phase data. It flushes periodically and on pause. Recovery validates the saved prefix and ranged response, reuses complete archives, and replays from a completed SQLite staging or index checkpoint. The active checkpoint, public rows and indexes commit together. A corrupt public store can be rebuilt without modifying private pins. Interrupted deltas preserve the active revision.

MapLibre starts on demand and caches eligible styles, tiles, sprites and glyphs used during rendering. The native ambient limit defaults to 50 MiB. Existing native packs and eligible saved images remain available. Settings no longer offers offline map management. The fallback map and local results can render when the basemap is unavailable. The app uses runtime caching under the provider's terms. [OpenFreeMap terms](https://openfreemap.org/tos/)

Android uses a data-sync foreground service and a dedicated progress channel. iOS uses background URLSession and local milestone notifications. Both platforms share Flutter's install and progress state. System notifications depend on permission. iOS can lose bytes held exclusively by an OS task after user force-quit. [Native behavior and platform limits](../NOTIFICATIONS.md#discover-catalog-progress)

## Host checks

The main-branch publication check on 2026-12-04 verified the configured Neon endpoint against project `rough-mountain-69896781`, branch `br-fragrant-heart-avfm4h2t` and database `yalla5roga_database_v2`. All nine local migration SHA-256 checksums matched completed live Prisma history, including `20261204000000_compact_catalog_change_dependencies`. There were zero pending or failed migrations, invalid constraints or invalid indexes. The CLI status attempt returned a schema-engine error. The connected Neon query supplied the live history and integrity readback. The existing migration receipt records its backup and rehearsals. [Migration deployment receipt](DISCOVER_LOCAL_CATALOG_DATABASE_DEPLOYMENT.json)

| Check | Result |
| --- | --- |
| Flutter suite, Windows isolated project copy | 303 passed, 1 opt-in benchmark skipped, 0 failed. The isolated copy avoided an in-use SQLite DLL in the original build directory. |
| Flutter analyzer | 0 errors, 0 warnings, 41 informational lints. |
| Backend suite | 458 passed, 47 skipped, 0 failed. Tests used the repository runner directly because the sandbox denied the pnpm store lock. The skipped gates include database and sidecar integration tests. TypeScript checking passed. |
| Android compile | The device debug Kotlin task and Flutter kernel compilation passed. The device release build produced APKs for arm64-v8a, armeabi-v7a and x86_64. The final source also passed a fresh ARM64 device release build. |
| Physical Android and iOS | ADB listed zero devices. iOS compilation and hardware acceptance require a Mac and a device. |

The covered scenarios include single-flight startup, persistent manual pause and retry, Arabic and English local search, grouped filters, branch queries, saved pins, local map fallback, validated ranges, changed artifacts, checksum and partial-file corruption, and interrupted SQLite staging, indexing and activation. The viewport regression exercises ordinary navigation and records zero remote Places data calls against a complete local catalog fixture. [Catalog and browse checks](../development/DISCOVER_LOCAL_CATALOG.md#verification)

### Download recovery measurements

Each row is one Windows host sample from a 58-byte gzip fixture. The first response stopped at the logged offset. The test reopened the transfer journal, asserted the exact Range offset and validator, then replayed the remainder, verified SHA-256 and decoded the records. Durations include filesystem and isolate scheduling under the concurrent test suite. A separate test killed an isolate while a response was stalled and verified reuse of its timed checkpoint. That regression passed the full suite and three consecutive focused reruns after the checkpoint writer began closing its file handle before publishing the checkpoint.

| Requested cutoff | Reused bytes | Additional bytes | Recovery, verify and decode (ms) |
| ---: | ---: | ---: | ---: |
| 10% | 5 | 53 | 54.224 |
| 25% | 14 | 44 | 45.925 |
| 50% | 29 | 29 | 493.178 |
| 75% | 43 | 15 | 36.506 |
| 99% | 57 | 1 | 48.936 |

Run `flutter test --no-pub --dart-define=DISCOVER_RECOVERY_METRICS=true test/catalog_snapshot_download_test.dart` to repeat the transport checks. The completed archive check performs zero additional downloads. The resumed staging test verifies that indexing continues beyond the first committed block.

## Performance and resource costs

The serial Windows SQLite benchmark covers a public export and five generated datasets. The query timing starts after the call reaches the local store. P95 is based on 36 warm runs per operation. Before and after install measurements use identical archives. Catalog installation includes decoding, staging, index creation and activation. [Full percentiles and method](DISCOVER_SQLITE_PERFORMANCE.md)

| Places | Install before → after (s) | SQLite after (MiB) | Warm search / fuzzy / filter / viewport P95 (ms) |
| ---: | ---: | ---: | --- |
| 8,028 public | 43.90 → 10.79 | 65.8 | 43.92 / 55.00 / 4.05 / 24.33 |
| 10,000 | 42.78 → 8.66 | 42.9 | 32.46 / 65.46 / 17.29 / 18.40 |
| 25,000 | 91.82 → 23.26 | 108.3 | 62.20 / 129.59 / 42.13 / 42.89 |
| 50,000 | 271.04 → 42.82 | 220.9 | 101.11 / 243.76 / 82.49 / 70.92 |
| 100,000 | 514.12 → 90.19 | 449.4 | 188.50 / 464.25 / 172.40 / 148.14 |
| 250,000 | 764.01 → 256.21 | 1,147.0 | 455.64 / 1,209.10 / 463.08 / 411.84 |

The public and 10,000-place fixtures meet all four P95 targets on the host. The 25,000-place fixture exceeds the fuzzy and combined-filter targets. Every larger generated fixture exceeds the four query targets. A prebuilt SQLite experiment verified and opened a 10,000-place database in 0.72 seconds. Its compressed size was 11.64 MB versus 0.33 MB for gzip NDJSON. Distribution stays on gzip NDJSON pending Android and iOS compatibility and CDN verification.

A repeat on the final Flutter source used the same 8,028-place public export. Installation took **20.33 seconds** and the SQLite file occupied **65.8 MiB**, from an **847.3 KiB** gzip. Fuzzy search and viewport missed their targets in this run. The test process reported RSS of **131.8 MiB** before and **91.4 MiB** after the import. These two Windows samples show process memory at the measurement points. APK compilation and analyzer activity on the same host occurred close to the repeat run.

| Warm query | P50 (ms) | P95 (ms) | P99 (ms) |
| --- | ---: | ---: | ---: |
| Search | 12.66 | 98.64 | 98.72 |
| Fuzzy search | 57.31 | 127.14 | 170.33 |
| Combined filter | 6.34 | 9.32 | 11.45 |
| Viewport | 43.69 | 52.41 | 52.57 |

Cold and warm app startup, time to interactive, UI and raster frame times, dropped frames, CPU, peak and sustained mobile memory, battery, and native cache occupancy still require mobile traces. The host measurements cover SQLite size and fixture byte counts. A host regression cannot qualify live CDN throughput, native notification accuracy, OS process death, disk exhaustion, airplane-mode relaunch, or cached-tile availability on the phone.

## File inventory

- Startup, app wiring and lifecycle. `flutter/lib/main.dart`, `flutter/lib/app.dart`, `flutter/lib/core/di/{app_dependencies,repository_factory}.dart`, `flutter/lib/core/network/app_sync_provider.dart`.
- Catalog processing and UI. `flutter/lib/features/discover/data/datasources/{catalog_snapshot,catalog_snapshot_download,catalog_snapshot_download_io,discover_remote_datasource,places_catalog_ingestion,places_local_store}.dart`, `data/repositories/{discover_catalog_sync,discover_repository_impl}.dart`, and `domain/repositories/discover_repository.dart`. View changes cover `discover_page.dart`, `discover_place_details_page.dart`, `discover_map_provider.dart`, `discover_results_status.dart`, `catalog_installation_copy.dart`, `l10n.dart` and `home_nearby_section.dart`.
- Native and platform adapters. New Android `CatalogNotificationBridge.kt` and `MapResourceCache.kt`, iOS `CatalogBackgroundTransfer.swift` and `CatalogNotificationBridge.swift`, Flutter `ios_catalog_transfer*.dart`, `catalog_download_notifications.dart` and `catalog_notifications_bootstrap.dart`. Updated `MainActivity.kt`, `AndroidManifest.xml`, `app/build.gradle.kts`, `AppDelegate.swift` and `Runner.xcodeproj/project.pbxproj`.
- Map and image caching. New `yalla_map_resources.dart`. Updated `yalla_map_view.dart`, `yalla_map_style.dart`, `yalla_map_offline_file_{io,stub}.dart`, `yalla_offline_images.dart`, `app_network_image.dart`, `settings_preferences_section.dart`, `saved_location_map_page.dart`, `.env.example` and `scripts/flutter-config.mjs`. Removed `yalla_map_offline.dart` and `offline_maps_page.dart` and their route, labels and manual region-download hooks.
- Tests. New `catalog_startup_test.dart`, `catalog_download_notifications_test.dart` and `ios_catalog_transfer_test.dart`. Extended `catalog_snapshot_download_test.dart`, `viewport_storage_test.dart` and `map_selection_test.dart`.
- Documentation. Updated the root and Flutter READMEs, catalog and environment guides, Flutter and system architecture, system design, user scenarios, notifications, project structure and architecture decisions. The updated diagrams show startup, transfer recovery, progress and native map caching. Database V2, Smart Meetup and Valhalla retain their existing responsibilities.
