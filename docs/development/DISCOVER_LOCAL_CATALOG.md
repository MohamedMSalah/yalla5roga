# Discover local catalog

Discover uses PostgreSQL as the venue authority and the existing Flutter SQLite store to browse eligible public places. Once a complete catalog is installed, camera changes, search, rating and other ordinary filters use local data. MapLibre caches eligible basemap resources requested during use and keeps the native store independent of the public catalog. Smart Meetup searches continue to use backend PostGIS and Valhalla.

Previously, each settled viewport could fetch another compact page, search remained tied to the viewport, and rating criteria took the remote ranking path. A floating suggestion list duplicated results from the carousel. Revision invalidations also dropped visible public cards before refetching. The new flow keeps the committed catalog visible, keeps search global by default and removes the second result list.

## Synchronization and storage

1. App dependency creation starts one repository job before restoring the user session. The job opens the origin-scoped catalog, checks the public version endpoint and keeps usable rows visible. Foreground, connectivity and coalesced catalog notices feed the same job. Installed clients retain the existing freshness window.
2. First installation or cursor recovery reads the small CDN manifest named by the version endpoint. The manifest describes schema, generation, revision, coverage, sizes and SHA-256. Transfer files and bounded checkpoints live in application support storage. A partial transfer resumes with `Range` and a strong validator when available. The client verifies `206`, `Content-Range`, the artifact identity and compressed SHA-256 before importing. A server that sends the full response or changes the artifact triggers a clean transfer for that artifact.
3. The importer writes indexed places and catalog definitions into a transaction. Success commits the new generation and cursor with the data. A failed operation leaves the last good catalog readable. Private places, saved locations and MapLibre tile packs have separate lifecycles.
4. Subsequent checks prefer a contiguous chain of checksum-verified CDN deltas when one starts at the installed revision. Each edge commits additions, edits, removals, index updates and its checkpoint together. A full archive recovers a missing or invalid chain. The compact API feed bridges the CDN revision to the live revision and can advance an installed catalog when the CDN is unavailable. Stale snapshots cannot move an installed generation backwards.
5. The bounded Places API remains available while coverage is incomplete. The app uses existing detail APIs and caching for full place content. Card thumbnails use the existing image cache and category fallback. The snapshot carries no complete reviews, menus, long descriptions, private locations or account rows.

The application downloads the initial snapshot from the configured CDN. This keeps the packaged app independent of a publication revision and lets an installation verify against the live manifest. First-launch catalog availability without connectivity depends on previously installed data. Size and import telemetry should be reviewed against a representative region and device before deciding whether to ship a bundled first-launch catalog. [Publisher and R2 setup](PLACE_CATALOG.md) · [API contracts](../API_CONTRACTS.md)

Release environments need an available CDN manifest to install complete coverage. The older bounded viewport fallback continues to serve online browsing when that manifest is unavailable. Isolated development builds can explicitly allow a compact API bootstrap with the `DISCOVER_ALLOW_CATALOG_REPLAY` Dart define.

Full installation reports download, verification, decompression, database preparation, indexing, validation and activation. A complete verified archive can survive restart. A verified and completely staged payload can resume indexing if the previous indexing transaction was interrupted. Incomplete staging is rebuilt from the verified payload. The public snapshot is staged in bounded batches and checked against its declared revision, coverage and counts before promotion. A fresh SQLite store keeps FTS5 terms without term positions or stored document lengths. Devices with an existing FTS table retain its compatible layout. Devices without FTS5 or R-Tree use the existing indexed fallbacks.

A checkpoint records whether the installed state represents an exact revision. An intermediate API page can contain projections from a newer revision, so it cannot start a CDN delta chain. A complete API catch-up or a verified full snapshot establishes an exact base. A catalog marked inexact can recover through a current-head full snapshot. The local database upgrade retains existing rows and treats older checkpoints conservatively until their next successful catch-up. Temporarily closed public venues retain their status in the compact catalog.

Discover's first-install panel stays alongside the map and navigation. It uses measured bytes or an indeterminate indicator. Select Pause to checkpoint the transfer and keep it paused across launches. Connectivity and foreground recovery restart a network-interrupted job, subject to backoff and OS limits. The notification system reads the same progress. On Android a data-sync foreground service can keep the app worker alive while the transfer runs. On iOS a background URLSession transfers the archive and local staging continues when the app has an execution window. Notification permission controls system display. Android shows download and application progress for published CDN delta chains and restores their aggregate byte count from the existing artifact journal. Compact API-feed updates run silently. [Native notifications and limitations](../NOTIFICATIONS.md)

## Runtime map and image caching

Map screens initialize on demand independently of the catalog. MapLibre loads the visible style, tiles, sprites and glyphs and reuses eligible resources from its native ambient cache. `MAP_RUNTIME_CACHE_MIB` sets the ambient limit and defaults to 50 MiB. The old Settings download flow was removed. The native SDK can still read previously installed packs, and previously saved images remain eligible for reuse. OpenFreeMap permits ordinary interactive rendering and caching under its terms. The app uses no speculative area downloader. [OpenFreeMap terms](https://openfreemap.org/tos/)

An uncached area can show a lightweight map status or a local fallback style while place results and saved pins remain usable. Coverage depends on the resources the device already has. When connectivity returns, a failed style can reload independently of the catalog. Place images load on demand using bounded disk caches and fall back through the existing branch, brand and category artwork. Current directions, live review content and server mutations still depend on their services.

## Local browse and ranking

- Map camera idle triggers a bounded spatial read after a short debounce. Buffer containment and meaningful zoom changes avoid repeat reads. Each new query invalidates obsolete results. Discover updates the existing clustered MapLibre source only when marker membership or map-facing metadata changes. Selected place styling uses the existing selection layer.
- SQLite uses R-Tree and FTS5 when available and uses indexed coordinate and token queries when they are unavailable. Geographical IDs, category groups, categories, budget, rating and vibe relationships constrain candidates before ranking.
- The search pipeline normalizes Arabic diacritics, spelling and layout variants, Latin accents and Egyptian Arabizi. Original names remain available for display. Egyptian aliases, Arabic and Latin transliterations, exact names, prefixes, FTS5, token and trigram candidates feed bounded fuzzy scoring. Adjacent transpositions use the optimal string alignment form of Damerau–Levenshtein.
- SQLite can serve a complete page of primary-name matches before fuzzy candidate retrieval. It verifies the actual direct-match tier and rating, distance and ID ordering before taking that path. A fixed name window and a deduplicated fallback keep pages in the same order when a shorter direct tier ends. Area-only queries use a partial area and recency index.
- Catalog taxonomy, geography and published aliases supply the facets. Deterministic intent rules recognize location clauses, categories, vibes, budgets and numeric minimum ratings. Explicit selections are combined with those clauses. An exact name outranks a weaker textual match. Catalog-wide Bayesian inputs, first-party rating counts and distance are secondary ordering signals where available.
- Search spans the installed catalog. The bottom carousel gets bounded pages, and matching map markers are capped by the viewport/search result limit. Ordinary browsing first shows viewport cards; once those are exhausted, the carousel continues through the wider installed catalog so places outside the camera view remain reachable. The provider keeps selection by place ID while it remains in the results. Camera movement comes from explicit card or map actions.
- Category and vibe sheets support multiple choices, the Location sheet reflects the three administrative levels, and Rating and Budget stay behind grouped chips. Selection and filter changes preserve the search query. Clearing search resumes browsing. Search and applicable filters work with an installed catalog while offline, including after reopening the app.

## Verification

Run the focused Flutter catalog, map and provider tests and backend contract tests from the respective packages. Use a disposable PostgreSQL/PostGIS instance to rehearse the migration and exercise snapshot and delta behavior. For before/after checks, compare the same viewport sequence, locale, profile, catalog generation and device. Report actual Places API attempts separately from CDN and basemap transfers. Diagnostics distinguish local source use, request caching, frame timings and catalog transfers.

### Request-path comparison

The pre-change provider at `16c2aad` called the remote Places repository nine times in a controlled test that panned Giza → Cairo → Alexandria → Giza, nudged the viewport, typed a search, moved the map while searching, applied rating and budget selections, and cleared search. The new provider made zero remote Places data calls and checked the catalog version once on activation. The test uses a complete local catalog interface fixture. It counts requests at the repository boundary and serves no network traffic. One of five pre-search camera events reused the existing buffered results. [Regression test](../../flutter/test/discover_local_browsing_test.dart)

### Download and storage decision

A read-only export from a disposable Database V2 rehearsal contained 8,028 public places and 8,179 catalog records across three verified governorates. The full gzip was 867,347 bytes, about 847 KiB. Its three governorate packs were 819,942 bytes combined. Export and verification took 37.3 seconds on the Windows host. The initial release path uses the CDN archive so installation starts with the published revision and the APK does not carry a stale seed. CDN transfer time and physical-device import and storage are separate release measurements. [Repeatable SQLite benchmark](../../flutter/test/discover_catalog_benchmark_test.dart)

On Windows SQLite FFI, preparing and indexing that archive took 26.8 seconds. The SQLite file occupied 69.5 MiB, with 56.3 MiB attributed to catalog index tables and their indexes. The standalone benchmark ran 36 samples per operation without API requests.

| Local operation | P50 | P95 |
| --- | ---: | ---: |
| Viewport query | 23.6 ms | 27.1 ms |
| Search | 41.7 ms | 76.3 ms |
| Fuzzy search workload | 41.0 ms | 96.0 ms |
| Combined filtering | 3.2 ms | 4.2 ms |

The Windows test measured SQLite, candidate scoring and Dart decoding. Native frame rates, startup rendering, device CPU and cache hit ratio across user sessions still need device profiling.

The SQLite performance follow-up compares an 8,028-place public export and generated fixtures from 10,000 to 250,000 places. The automatic-catalog release audit records host recovery measurements, test results and the outstanding mobile and CDN gates. [Performance results](../audit/DISCOVER_SQLITE_PERFORMANCE.md) · [Automatic catalog verification](../audit/DISCOVER_AUTOMATIC_CATALOG_VERIFICATION.md)

The 11,306-place synthetic workload uses deliberately common names and vibes. Its combined-filter P95 fell from 6.28 seconds to 20.7 ms when the query switched from combining two large row-ID lists to checking the existing vibe index for each candidate. The final synthetic run measured 30.8 ms viewport P95, 127.5 ms search P95 and 120.9 ms fuzzy P95. The SQLite file occupied 51.3 MiB and import took 23.0 seconds.

The full Flutter run passed 267 tests including the request-path baseline, with the opt-in benchmark skipped in that run. The final focused run passed 33 tests after the filter query change. The broader backend suite passed 454 tests and skipped 47, and all 12 focused tests passed on the seeded loopback PostGIS database. Targeted Flutter analysis, TypeScript type checking and the isolated migration run passed.

### Device acceptance scenarios

| Scenario | Expected result |
| --- | --- |
| Warm browse: Giza → Cairo → Alexandria → Giza, including zoom and rapid pan | Installed catalog supplies places and the map keeps stable selection and sources. Ordinary movement produces zero Places API calls. Continuing past the last viewport card appends nearby catalog places beyond the camera view while map markers stay viewport-bound. |
| Prefix, alternate spelling, Arabic, Franco Arabic and typo | Relevant places appear only in bottom cards and on the map. Search can find a place outside the viewport. |
| Combined search, category, vibes, rating, budget and geography | Each applied selection constrains the same results. Clearing one selection preserves the rest. |
| Catalog edits, closure, unpublish and recovery | Incremental updates change only affected catalog rows. Failed download or import preserves the committed catalog and private pins. |
| Airplane mode, restart and reconnect | Installed catalog browsing and search still work. Tiles depend on the retained map resource cache or previously installed packs. Reconnect continues from the committed revision or the saved artifact byte offset. |
| Native interaction and performance | Verify RTL, LTR, light, dark, marker selection, card focus and offline restart on Android and iOS. Capture P95 local query, import and marker update time, native frame timing, CPU, RAM and database/index size. |

Targets are P95 at or below 100 ms for local search and fuzzy search, 30 ms for combined filtering, 50 ms for viewport queries and smooth browsing at 60 FPS on supported hardware. Host tests demonstrate request-path and recovery behavior. Device measurements cover startup, UI and raster frame timing, dropped frames, CPU, memory, battery, cache storage and native request counts. Live details, routing and uncached basemap tiles require their corresponding online services.

### Release requirements

See the [current release checklist and measured results](../audit/DISCOVER_LOCAL_CATALOG_RELEASE.md) for migration and publication evidence, blockers and scalability measurements. The Windows test supports `DISCOVER_BENCHMARK_PLACES`, `DISCOVER_BENCHMARK_SNAPSHOT` and `DISCOVER_BENCHMARK_PREBUILT`. The 250,000-place stress run uses `DISCOVER_CATALOG_MAX_RECORDS=250010` to include ten generated taxonomy records. The production v1 distribution limit is 250,000 total records.

The compact catalog migration passed PostgreSQL/PostGIS rehearsal, backup restore verification and deployment to the verified Neon Database V2 target. Hosted rollout still requires a published and verified R2 manifest and archive and Android and iOS device acceptance. Include an airplane-mode restart and reconnect on the Samsung Galaxy A56 or a comparable device. Track native basemap availability separately and measure download time against a real CDN origin. An offline device can display the last published data it installed until it receives a later revocation.

## Changed files

| Directory | Modified | Added |
| --- | --- | --- |
| `.` | [DESIGN.md](../../DESIGN.md), [README.md](../../README.md) |  |
| `backend` | [package.json](../../backend/package.json) |  |
| `backend/src/cli` | [places-sync.ts](../../backend/src/cli/places-sync.ts) | [places-environment.ts](../../backend/src/cli/places-environment.ts), [places-snapshot.ts](../../backend/src/cli/places-snapshot.ts) |
| `backend/src/config` | [database.ts](../../backend/src/config/database.ts), [places-openapi.ts](../../backend/src/config/places-openapi.ts) |  |
| `backend/src/controllers/places` | [catalog.controller.ts](../../backend/src/controllers/places/catalog.controller.ts) |  |
| `backend/src/datasources/places` | [catalog-changes.datasource.ts](../../backend/src/datasources/places/catalog-changes.datasource.ts), [catalog.datasource.ts](../../backend/src/datasources/places/catalog.datasource.ts) | [catalog-compact.datasource.ts](../../backend/src/datasources/places/catalog-compact.datasource.ts) |
| `backend/src/repositories/places` | [catalog.repository.ts](../../backend/src/repositories/places/catalog.repository.ts) |  |
| `backend/src/services/media` | [r2-storage.adapter.ts](../../backend/src/services/media/r2-storage.adapter.ts) |  |
| `backend/src/services/places` | [catalog-cursor.ts](../../backend/src/services/places/catalog-cursor.ts) | [catalog-snapshot-config.ts](../../backend/src/services/places/catalog-snapshot-config.ts), [catalog-snapshot.ts](../../backend/src/services/places/catalog-snapshot.ts) |
| `backend/src/usecases/places` | [catalog.usecase.ts](../../backend/src/usecases/places/catalog.usecase.ts) |  |
| `backend/tests` | [catalog-v2.database.test.ts](../../backend/tests/catalog-v2.database.test.ts) | [catalog-compact.test.ts](../../backend/tests/catalog-compact.test.ts) |
| `docs` | [API_CONTRACTS.md](../../docs/API_CONTRACTS.md), [BACKEND_ARCHITECTURE.md](../../docs/BACKEND_ARCHITECTURE.md), [DATABASE_ARCHITECTURE.md](../../docs/DATABASE_ARCHITECTURE.md), [FLUTTER_ARCHITECTURE.md](../../docs/FLUTTER_ARCHITECTURE.md), [SYSTEM_ARCHITECTURE.md](../../docs/SYSTEM_ARCHITECTURE.md), [SYSTEM_DESIGN.md](../../docs/SYSTEM_DESIGN.md), [USER_SCENARIOS.md](../../docs/USER_SCENARIOS.md) |  |
| `docs/development` | [ENVIRONMENT_CONFIGURATION.md](../../docs/development/ENVIRONMENT_CONFIGURATION.md), [OBSERVABILITY.md](../../docs/development/OBSERVABILITY.md), [PLACE_CATALOG.md](../../docs/development/PLACE_CATALOG.md) | [DISCOVER_LOCAL_CATALOG.md](../../docs/development/DISCOVER_LOCAL_CATALOG.md) |
| `flutter/lib/core/localization` | [l10n.dart](../../flutter/lib/core/localization/l10n.dart) |  |
| `flutter/lib/core/maps` | [yalla_map_markers.dart](../../flutter/lib/core/maps/yalla_map_markers.dart) |  |
| `flutter/lib/core/network` | [app_sync_provider.dart](../../flutter/lib/core/network/app_sync_provider.dart) |  |
| `flutter/lib/core/network/diagnostics` | [request_diagnostics.dart](../../flutter/lib/core/network/diagnostics/request_diagnostics.dart), [request_diagnostics_interceptor.dart](../../flutter/lib/core/network/diagnostics/request_diagnostics_interceptor.dart) |  |
| `flutter/lib/core/widgets` | [yalla_map_view.dart](../../flutter/lib/core/widgets/yalla_map_view.dart) |  |
| `flutter/lib/features/discover/data/datasources` | [discover_remote_datasource.dart](../../flutter/lib/features/discover/data/datasources/discover_remote_datasource.dart), [places_local_store.dart](../../flutter/lib/features/discover/data/datasources/places_local_store.dart) | [catalog_snapshot.dart](../../flutter/lib/features/discover/data/datasources/catalog_snapshot.dart), [catalog_snapshot_download.dart](../../flutter/lib/features/discover/data/datasources/catalog_snapshot_download.dart), [catalog_snapshot_download_io.dart](../../flutter/lib/features/discover/data/datasources/catalog_snapshot_download_io.dart), [local_catalog_search.dart](../../flutter/lib/features/discover/data/datasources/local_catalog_search.dart), [places_catalog_index.dart](../../flutter/lib/features/discover/data/datasources/places_catalog_index.dart), [places_catalog_ingestion.dart](../../flutter/lib/features/discover/data/datasources/places_catalog_ingestion.dart), [places_catalog_query.dart](../../flutter/lib/features/discover/data/datasources/places_catalog_query.dart) |
| `flutter/lib/features/discover/data/repositories` | [discover_repository_impl.dart](../../flutter/lib/features/discover/data/repositories/discover_repository_impl.dart) | [discover_catalog_sync.dart](../../flutter/lib/features/discover/data/repositories/discover_catalog_sync.dart) |
| `flutter/lib/features/discover/domain/entities` | [place_catalog.dart](../../flutter/lib/features/discover/domain/entities/place_catalog.dart) | [catalog_search_text.dart](../../flutter/lib/features/discover/domain/entities/catalog_search_text.dart), [discover_viewport.dart](../../flutter/lib/features/discover/domain/entities/discover_viewport.dart) |
| `flutter/lib/features/discover/domain/repositories` | [discover_repository.dart](../../flutter/lib/features/discover/domain/repositories/discover_repository.dart) |  |
| `flutter/lib/features/discover/presentation/pages` | [discover_page.dart](../../flutter/lib/features/discover/presentation/pages/discover_page.dart) |  |
| `flutter/lib/features/discover/presentation/providers` | [discover_map_provider.dart](../../flutter/lib/features/discover/presentation/providers/discover_map_provider.dart), [place_catalog_provider.dart](../../flutter/lib/features/discover/presentation/providers/place_catalog_provider.dart) |  |
| `flutter/lib/features/discover/presentation/widgets` | [discover_filter_chips.dart](../../flutter/lib/features/discover/presentation/widgets/discover_filter_chips.dart), [discover_floating_search_bar.dart](../../flutter/lib/features/discover/presentation/widgets/discover_floating_search_bar.dart), [discover_geography_filter.dart](../../flutter/lib/features/discover/presentation/widgets/discover_geography_filter.dart), [discover_map_view.dart](../../flutter/lib/features/discover/presentation/widgets/discover_map_view.dart), [discover_place_carousel.dart](../../flutter/lib/features/discover/presentation/widgets/discover_place_carousel.dart), [discover_place_card.dart](../../flutter/lib/features/discover/presentation/widgets/discover_place_card.dart), [private_place_sheet.dart](../../flutter/lib/features/discover/presentation/widgets/private_place_sheet.dart) | [discover_filter_sheet.dart](../../flutter/lib/features/discover/presentation/widgets/discover_filter_sheet.dart), [discover_results_status.dart](../../flutter/lib/features/discover/presentation/widgets/discover_results_status.dart), [discover_taxonomy_filter.dart](../../flutter/lib/features/discover/presentation/widgets/discover_taxonomy_filter.dart) |
| `flutter/test` | [map_selection_test.dart](../../flutter/test/map_selection_test.dart), [viewport_storage_test.dart](../../flutter/test/viewport_storage_test.dart) | [catalog_snapshot_download_test.dart](../../flutter/test/catalog_snapshot_download_test.dart), [discover_catalog_benchmark_test.dart](../../flutter/test/discover_catalog_benchmark_test.dart), [discover_local_browsing_test.dart](../../flutter/test/discover_local_browsing_test.dart), [local_catalog_search_test.dart](../../flutter/test/local_catalog_search_test.dart) |
| `backend/prisma/migrations/20261204000000_compact_catalog_change_dependencies` |  | [migration.sql](../../backend/prisma/migrations/20261204000000_compact_catalog_change_dependencies/migration.sql) |

## Publisher and development distribution

For a dedicated development catalog bucket, verify authenticated object access and anonymous HTTPS byte delivery against the configured r2.dev origin. Keep anonymous access disabled on the distinct private media bucket. Production release acceptance still requires a verified production CDN.

The automatic publisher requires the reviewed account and public bucket identity. It polls every five minutes by default, defers active bulk imports, and reads the revision and eligible rows in one repeatable-read snapshot. Archived place rows include approved image metadata and credits, regular opening hours, item prices and public directory fields. Brand rows can include an approved global logo. The compact API retains its summary payload for bounded API recovery.

The worker and CLI use a PostgreSQL advisory lock for publication. The publisher verifies immutable objects before changing the R2 manifest with an ETag condition. The manifest is the durable checkpoint. Failed attempts retry on a bounded exponential schedule, and a restart reads the last committed manifest. The manifest HTTP `Last-Modified` reports the live pointer's publication time and `/api/places/version` exposes the verified value when available. Disable automatic publication before deliberately rolling the pointer back.

If an older retained delta is missing or has the wrong checksum, the next publication keeps the verified contiguous suffix. When the preceding full archive is unavailable, clients can install the new verified full archive. Transient storage errors defer the attempt. SQLite invalidates public detail overlays for places touched by a delta and clears those overlays when activating a full replacement. On Android, ordinary delta chains under 1 MiB run silently. Larger chains, full installs and explicit recovery can show the existing native progress.

The current manifest can reference the latest five compatible deltas. The daily protected inventory counts expired manifests and unreferenced objects within the current catalog generation. Optional `CATALOG_PRUNE_ENABLED=true` prunes only recognized files older than 45 days and preserves every artifact referenced by the live manifest or a rollback manifest still in its retention window. Leave pruning disabled until the inventory and R2 permissions are verified. Keep Cloudflare lifecycle rules from deleting managed catalog objects independently. Flutter foreground checks retain their 15-minute freshness window, with reconnection and catalog hints using the existing refresh path.

The normal server profile does not enable weekly imports. The import CLI has a separate opt-in schedule and interval in seconds.

The R2 development manifest for revision `8699` and all four referenced archives passed connected readback. The scheduled worker published direct SQL changes on a separately pinned Neon branch. Independent platform-scheduled manifest polling and live delta activation on the phone remain open. [Current release evidence](../audit/CATALOG_INFRASTRUCTURE_AND_PHYSICAL_DEVICE_ACCEPTANCE.md)
