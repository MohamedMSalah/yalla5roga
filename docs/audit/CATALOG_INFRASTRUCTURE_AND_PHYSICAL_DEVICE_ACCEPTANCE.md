# Catalog infrastructure and physical-device acceptance

2026-12-04 to 2026-12-05, Africa/Cairo. **Production NO-GO.** Revision `8699` is published to the R2 Public Development URL, advertised by the development Places API and verified through initial sync on the Galaxy A56. Production delivery and an automatic live incremental update remain separate release gates.

## Connected recheck on 2026-12-05

| Check | Result |
| --- | --- |
| Authoritative Neon Database V2 | Target matched the main branch and generation `f01da307-10c5-47f6-b21a-1ed80f4d51ab`. PostGIS 3.6.4 reported 8,028 eligible places and revision `8699`. All 12 applied migrations matched local SHA-256 checksums. The recheck used read-only database access. |
| Signed R2 storage and isolation | The root device profile passed the account, endpoint, jurisdiction and separate bucket checks. Signed HEAD, LIST, conditional PUT and GET succeeded for one unique 39-byte gzip object in each bucket. Both objects were deleted and their absence confirmed by LIST. Anonymous S3 requests were denied and the private object's key returned 404 on the public development origin. |
| R2 management configuration | Cloudflare reported Standard storage and default jurisdiction for both buckets. The managed public URL is enabled only on the public bucket. Neither bucket has a custom domain. The enabled lifecycle rule aborts incomplete multipart uploads after seven days. No lifecycle rule expires completed catalog objects. |
| Anonymous public distribution | The public object returned matching HEAD and GET metadata, an ETag-backed 304 and a 206 byte range with matching bytes, `Content-Range` and `Content-Length`. Full downloads verified the SHA-256 and expected compressed sizes of every archive referenced by the live signed manifest. The manifest returned 304 for its ETag and `Cache-Control: no-cache, must-revalidate, no-transform`. |
| Initial live catalog | The published and authoritative revisions both remained `8699`. The manifest advertised schema 1 and zero deltas. The full gzip held 8,028 places and 157 public definitions in 984,701 bytes. The elapsed host download sample was 1.25 seconds. There was no fresher main revision to republish. [Manifest](https://pub-d23b9a30ae44498daab1fa83edbbe8cd.r2.dev/catalog/places/v1/f01da307-10c5-47f6-b21a-1ed80f4d51ab/manifest.json) · [Full catalog](https://pub-d23b9a30ae44498daab1fa83edbbe8cd.r2.dev/catalog/places/v1/f01da307-10c5-47f6-b21a-1ed80f4d51ab/8699/full-2b07420067219e7961995f8e5e2c493ca05a26c00560bfede62ca50859362564.ndjson.gz) |
| Places version API | The development API was initially stopped. After starting the guarded profile, it returned the nonempty verified manifest URL, revision `8699` and the publication time. The first LAN request took 318 ms. Six subsequent normal requests took 136–189 ms and six conditional requests took 136–137 ms, each returning 304. This was a host sample with the API already initialized. |
| Galaxy A56 | ADB detected SM-A566B, Android 17 and ARM64. The existing installed build code 1 reopened after force-stop with airplane mode on and Wi-Fi off. Its public SQLite database was open and Discover displayed matching results for a new `mall` search. The test restored airplane mode and Wi-Fi to their original values. [Device evidence](ANDROID_PHYSICAL_DEVICE_VERIFICATION.md#existing-install-recheck-on-2026-12-05) |

The public development origin remains the only verified distribution endpoint. The shared profile's automatic writes are disabled. [Cloudflare Public Development URL](https://developers.cloudflare.com/r2/buckets/public-buckets/)

### Scheduled Neon-to-R2 acceptance

The publisher ran on an expiring branch of the configured Neon project, using distinct catalog generations and the development R2 bucket. The interval was one minute in this rehearsal. The default for the application remains five minutes. The initial 8,028-place publication took 65.31 seconds from worker start to verified manifest. Direct SQL changes committed after that baseline. The existing scheduler, without a manual export or publication call, produced these verified results.

| Committed fixture change | Revision range | Gzip bytes | Change rows | Commit to verified manifest |
| --- | --- | ---: | ---: | ---: |
| Insert an eligible Arabic/English test café | 8699 → 8700 | 865 | 1 | 129.85 s |
| Update its name and add Monday hours in one transaction | 8700 → 8702 | 906 | 1 | 111.78 s |
| Hard-delete a disposable café in the repeated rehearsal | 8704 → 8705 | 289 | 1 tombstone | 123.25 s |

All three deltas passed anonymous gzip SHA-256, HEAD, Range 206 and ETag checks. The first deletion observation window expired at 140 seconds while the worker was still running. The repeat allowed the active export to finish before collecting the verified tombstone. The two runs removed their 36 test objects after verification and confirmed no remaining objects under their test generations. The test compute was suspended, and the branch expires on December 6 at 14:51 Cairo time. Revisions and timings in the table belong to the test branch. The shared phone and main manifest stayed on their existing development target.

Database-to-device update latency, physical replay of the live deltas, native interrupted-transfer counters and cached map behavior remain unverified. The weekly import still commits validated batches during a run and needs a release gate for withholding the results of a failed run. Separate production prerequisites are a verified HTTPS CDN origin, a reviewed recurring publisher runtime and completion of the physical and authenticated application checks.

### Current automated checks

- Flutter catalog startup, native progress contracts, resumable transports and SQLite passed 52 tests. The gzip recovery fixtures reused 5, 14, 29, 43 and 57 of 58 bytes. They requested the remaining 53, 44, 29, 15 and 1 bytes. These are host byte measurements.
- The final serial backend pass reported 527 passed, zero failed and six skipped. Four skipped opt-in cases passed separately on dedicated databases. The two live Valhalla cases still require the private Egypt router. The earlier broad failure of an empty legacy chat-read request was fixed. The Smart Meetup deadline failure passed both the targeted and final full reruns.
- The final full Flutter suite recorded 365 passed, zero failed and one skipped. The skipped opt-in benchmark was executed separately.
- The final Dart analysis finished with no errors or warnings and 38 informational findings. Flutter hot reload on the existing installation remained unverified because the debug service could not be attached.
- The separate publisher, archive, retention and contract checks passed all 13 tests. The test for a corrupt retained delta verifies that a healthy publication can keep a shorter compatible chain. The disposable PostGIS test verifies that archived venues cannot affect the public rating prior. TypeScript checking passed.

The Windows journal now retries an atomic rename when an open reader temporarily prevents replacement. The previous verified checkpoint remains available during that retry. The final focused run exercised abrupt interruption and verified the resumed offsets.

The device ARM64 release built successfully. Its ZIP contains native libraries only for `arm64-v8a`. A scan of all 330 uncompressed entries found neither configured R2 write credential. The APK is 45,093,831 bytes with SHA-256 `5dd01fa4ba039d9c323155f33582c6c40f8f97dffa92942695cb1085e7ce3a56`. The package contains the catalog sync and SQLite fixes. The later Windows-only checkpoint retry was verified on the host. [ARM64 device APK](../../flutter/build/app/outputs/flutter-apk/app-device-arm64-v8a-release.apk)

The repeat benchmark installed the exact published archive in 20.81 seconds on Windows. Warm P95 was 89.49 ms for ordinary search, 105.87 ms for fuzzy search, 7.56 ms for combined filtering and 56.65 ms for viewport queries. The fuzzy and viewport results still miss the targets. All six samples through 250,000 places completed with zero Places API requests. The test-only 250,000-place case took 449.88 seconds and occupied 1,147.03 MiB of SQLite storage. [Full benchmark and comparisons](DISCOVER_SQLITE_PERFORMANCE.md#published-archive-repeat-on-2026-12-05)

### Files changed in this recheck

- Backend changes covered the compact rating prior, snapshot recovery, chat request validation and Chat OpenAPI in `backend/src/datasources/places/catalog-compact.datasource.ts`, `backend/src/services/places/catalog-snapshot.ts`, `backend/src/validators/chat/chat.validator.ts` and `backend/src/routes/outings/outing.chat.routes.ts`. Focused checks extend the existing catalog publisher and compact snapshot tests.
- Flutter changes covered progress, detail invalidation and Windows checkpoint recovery in `discover_catalog_sync.dart`, `places_catalog_ingestion.dart` and `catalog_snapshot_download_io.dart`. The existing viewport, reconciliation and benchmark tests were updated.
- Repository docs updated include the README and its catalog flow diagram, API contracts, backend and database architecture, environment configuration, catalog operations, local Discover and its release, application integration, Android and SQLite performance reports. The verification scripts, test logs and release APK are in ignored runtime or build directories. The recheck added no database migration.

## Cloudflare R2 and catalog distribution

| Check | Observed result |
| --- | --- |
| Profile source | The checkout consumes root `.env.device` and `.env.production`. `backend/.env` is absent. Both real profile files are ignored by Git. |
| R2 account and S3 endpoint | The configured account matched the signed-in dashboard. The configured S3 endpoint matched the dashboard and the default jurisdiction. |
| Private storage | Created `yalla5roga-private` with automatic placement in the default jurisdiction, Standard storage and Public Access disabled. Both root profiles now select it. |
| Public storage | The dashboard lists `yalla5roga-public-catalog`. The configured Public Development URL returned HTTP 404 for a unique missing key. It is the development distribution host. |
| Original key authentication | The Access Key ID and Secret Access Key fields contained the same value. A signed bucket HEAD returned HTTP 403. A signed object list and conditional PUT returned `SignatureDoesNotMatch`. The failed disposable PUT did not create an object. |
| Scoped replacement | The operator rolled the credential that appeared in the earlier tool result. The new pair was written directly to the two ignored runtime profiles and passed signed HEAD, LIST, PUT and GET on both scoped buckets. The synthetic objects were deleted and their absence was confirmed by signed LIST. |
| Anonymous reads, Range and integrity | The public 50-byte gzip test returned HEAD/GET 200, verified SHA-256, a consistent ETag, `206` with `Content-Range: bytes 2-10/50`, and `304` for `If-None-Match`. No content encoding transformed the gzip. The signed private object round trip matched bytes. Anonymous S3 returned `400 InvalidArgument`, and the public origin returned `404` for the private key. Cloudflare's managed-domain API confirmed the private bucket's public access disabled. |
| Development API | `/api/places/version` returned HTTP 200 and reported both authoritative and published revision `8699`, with the verified R2 manifest URL. Protected diagnostics reported both R2 probes ready. The automatic publisher remained disabled by the shared-development guard. |
| Production CDN | **UNAVAILABLE.** Cloudflare labels `r2.dev` as a rate-limited Public Development URL. An approved production distribution origin remains required. [Cloudflare public buckets](https://developers.cloudflare.com/r2/buckets/public-buckets/) |

## Public snapshot and automatic publication

- The target-checked export and first publication is revision `8699`, generation `f01da307-10c5-47f6-b21a-1ed80f4d51ab` and schema version `1`. It contains 8,028 places and 8,185 total records in 984,701 compressed bytes. SHA-256 `2b07420067219e7961995f8e5e2c493ca05a26c00560bfede62ca50859362564` matched the full archive. The earlier post-migration local export took 57.64 seconds. A grouped pre-migration export at revision `8698` took 69.17 seconds and matched the previous enriched exporter byte for byte. The older archive without the new projections was 867,629 bytes.
- The exact reviewed manifest digest `ab9079d95735adff8c614c2dafa9ce0dbda9416daa8aa817434614dfa24dc022` matched public readback. All four gzip archives were verified before promotion. The manifest was last modified at 00:33:16 Cairo time on December 5 and returned 304 for its ETag. The full artifact took 1.00 and 0.86 seconds for two host transfer samples. This initial manifest contains zero deltas. [Public manifest](https://pub-d23b9a30ae44498daab1fa83edbbe8cd.r2.dev/catalog/places/v1/f01da307-10c5-47f6-b21a-1ed80f4d51ab/manifest.json) · [Full catalog](https://pub-d23b9a30ae44498daab1fa83edbbe8cd.r2.dev/catalog/places/v1/f01da307-10c5-47f6-b21a-1ed80f4d51ab/8699/full-2b07420067219e7961995f8e5e2c493ca05a26c00560bfede62ca50859362564.ndjson.gz) · [Source and license notices](https://pub-d23b9a30ae44498daab1fa83edbbe8cd.r2.dev/catalog/places/v1/f01da307-10c5-47f6-b21a-1ed80f4d51ab/8699/licenses.json)
- The backend distinguishes the authoritative PostgreSQL revision from the latest verified public manifest. It exposes the manifest URL and published revision when verification succeeds for the current generation.
- PostgreSQL triggers record committed changes in the existing revision and change tables. The publisher batches by revision, exports from a repeatable-read transaction, stages immutable objects, verifies bytes anonymously and promotes the mutable pointer using a conditional PUT. A separate PostgreSQL advisory lock serializes cooperating writers. Errors back off and the last published pointer survives interrupted attempts.
- The disposable PostGIS publisher test verified a concurrent lock collision, rollback without a revision advance, import lease deferral, and direct SQL changes to the venue, hours, gallery credit, brand logo and a withdrawal reaching a single gzip delta. Neon-to-R2 and database-to-device latency are pending live evidence.
- The local migration rehearsal installed all ten migrations. Neon reported its manual snapshot limit. The same project has a ready pre-change recovery branch with parent lineage verified and no compute attached. Automatic approval review blocked a local backup that would have copied private rows outside the checkout, so no local dump was written. After the user explicitly approved `20261204010000_compact_catalog_public_detail_dependencies` for Neon main, Prisma applied it. Readback matched all ten migration checksums, with zero pending, changed, unexpected or failed migrations.
- The shared development profile keeps automatic writes and weekly imports disabled. Manual development publication requires the explicitly verified database target and matching public R2 account and bucket pins. An independent publisher schedule prevents manual changes from depending on the weekly import.

## Galaxy A56 and performance

ADB reported the Galaxy A56 on Android 17 with `arm64-v8a`. The updated device release `1.0.0` build `2001` installed in place, and the prior install timestamp was preserved. The APK is 45,001,183 bytes with SHA-256 `9d9ff56740f58cd1542e4d10e96397d290440dfdc2b38a34693d26cd6eab8bcd`. [APK](../../flutter/build/app/outputs/flutter-apk/app-device-arm64-v8a-release.apk) · [Physical-device report](ANDROID_PHYSICAL_DEVICE_VERIFICATION.md)

| Acceptance item | Evidence in this pass |
| --- | --- |
| First catalog download, integrity and SQLite activation | The Galaxy A56 requested the development version endpoint at 00:38:57 Cairo time (HTTP 200, 1,186.1 ms). Native install was visible at 4.94 s after launch, indexing at 6.99 s, activation at 18.16 s and ready at 19.16 s. Android reported the open public SQLite database at 68,528 KiB. The only advertised archive was revision `8699`. |
| Unchanged revision and persistence | After a process relaunch, the same-size public SQLite database was available by 2.8 s. The phone made a second version request (HTTP 200, 390.85 ms). No native transfer, verification or install appeared in the 14.51 s observation window. Device network bytes were not measured. |
| Automatic delta, visible update and unchanged camera/filter state | Host regression coverage. Physical acceptance pending. |
| Native progress, notification permission, pause and actual resume offsets | Native install, indexing, activation and ready were sampled with the existing notification permission granted. Physical pause and byte-level resume were outside this pass. The host suite reused 5, 14, 29, 43 and 57 bytes of a 58-byte gzip with 53, 44, 29, 15 and 1 further bytes received, respectively. |
| Process interruption, network switching, offline restart, cached tiles and images | Pending physical scenarios. |
| Startup and resources | The previous APK took 758 ms in the same-session Android activity launch sample. The updated APK took 1,547 ms with a wait of 1,576 ms, then 333,923 KiB PSS at the process sample. The updated frame sample contained one frame, so it cannot establish P95 or jank. The 258-line app-process log sample contained no matched fatal, unhandled, skipped-frame or SQLite errors. Peak install memory, CPU, battery, network bytes and map storage remain unmeasured. |
| SQLite performance | On the same 8,028-place Windows fixture, the earlier repeat versus current measured installation of 20.33 → 19.55 s, warm ordinary search P95 of 98.64 → 106.07 ms, fuzzy P95 of 127.14 → 136.66 ms, viewport P95 of 52.41 → 58.04 ms and combined filtering P95 of 9.32 → 9.56 ms. The current run recorded zero Places API requests and 65.8 MiB of SQLite data. Host load was not controlled across runs. Search, fuzzy and viewport missed the current targets. [Prior host benchmark](DISCOVER_AUTOMATIC_CATALOG_VERIFICATION.md) |
| API performance | Earlier Galaxy A56 request logs recorded about 1,497 ms for catalog version and 4,270 ms for authenticated user sync. The updated phone run logged successful version requests in 276.8, 279.8 and 1,545.3 ms. A Windows loopback sample to the live Neon backend returned HTTP 200 in 920.7 ms on the first request, then P95 of 266 ms for 12 regular requests and 289.8 ms for 12 conditional HTTP 304 requests. The samples used different startup and network conditions. |

## Test results

| Suite | Result |
| --- | --- |
| Full backend with seeded PostgreSQL 18.7 and PostGIS 3.7.0 | 518 passed, six opt-in or live-provider cases skipped, zero failures. Separate disposable runs covered the catalog contract, publication, reviewed geography and Flutter-to-Express social journey. Private live Valhalla remained unavailable. |
| Flutter host | 306 passed, one opt-in benchmark skipped in the full run. The same 8,028-place benchmark passed separately, with three query P95 targets missed. |
| Dart static analysis | Zero errors and warnings, 40 informational findings. |
| Python source ingestion checks | 12 passed, including the OpenStreetMap and DuckDB Spatial paths. |
| TypeScript | Typecheck and emit passed. The standard backend build could not regenerate the existing Prisma client because Windows returned `EPERM` while replacing the query-engine DLL. The unchanged Prisma schema and existing generated client worked in the backend tests and development server. The focused release and media repeat with local HTTP fixtures permitted had 22 passed and one isolated-database case skipped. |
| Galaxy A56 | The existing updated ARM64 build completed its first live development catalog sync and reopened the persisted database after relaunch. Both sampled runs had zero matched fatal, unhandled or SQLite errors. |

## Remaining connected acceptance

- Run an automatic committed database-to-device delta on an isolated test target with an authorized session. Measure actual byte offsets, interruptions, offline behavior and device performance. The broader acceptance matrix identifies which authentication, routing and feature journeys remain open.

## Related evidence

- [Full application integration and service verification](FULL_APPLICATION_INTEGRATION_AND_SERVICE_VERIFICATION.md)
- [Discover local catalog and recovery](../development/DISCOVER_LOCAL_CATALOG.md)
- [Catalog operations](../development/PLACE_CATALOG.md)

## Working-tree change inventory

This is the checkout inventory at verification time. It includes pre-existing uncommitted work preserved during the task. The two ignored local runtime profiles were also updated with the reviewed bucket and catalog target settings.

<details>
<summary>Modified tracked files (57)</summary>

- `.env.example`
- `.gitignore`
- `README.md`
- `backend/src/cli/places-snapshot.ts`
- `backend/src/config/database.ts`
- `backend/src/config/deployment.ts`
- `backend/src/config/media.ts`
- `backend/src/config/places-openapi.ts`
- `backend/src/datasources/places/catalog-compact.datasource.ts`
- `backend/src/datasources/places/catalog.datasource.ts`
- `backend/src/monitoring/health.ts`
- `backend/src/monitoring/jobs.ts`
- `backend/src/repositories/meetups/meetup-spatial.repository.ts`
- `backend/src/repositories/places/catalog.repository.ts`
- `backend/src/server.ts`
- `backend/src/services/media/media.service.ts`
- `backend/src/services/media/r2-storage.adapter.ts`
- `backend/src/services/places/catalog-cdn-verification.ts`
- `backend/src/services/places/catalog-notifications.ts`
- `backend/src/services/places/catalog-snapshot-config.ts`
- `backend/src/services/places/catalog-snapshot.ts`
- `backend/src/services/routing/valhalla-route-preview.service.ts`
- `backend/tests/catalog-compact.test.ts`
- `backend/tests/environment.test.ts`
- `backend/tests/media.service.test.ts`
- `backend/tests/release-boundaries.test.ts`
- `docs/API_CONTRACTS.md`
- `docs/BACKEND_ARCHITECTURE.md`
- `docs/DATABASE_ARCHITECTURE.md`
- `docs/FLUTTER_ARCHITECTURE.md`
- `docs/SYSTEM_ARCHITECTURE.md`
- `docs/development/DISCOVER_LOCAL_CATALOG.md`
- `docs/development/ENVIRONMENT_CONFIGURATION.md`
- `docs/development/OBSERVABILITY.md`
- `docs/development/PLACE_CATALOG.md`
- `docs/development/PRODUCTION_DEPLOYMENT.md`
- `docs/development/RUN_LOCAL_AND_PRODUCTION.md`
- `docs/development/SMART_MEETUP_SEARCH.md`
- `flutter/lib/core/config/app_config.dart`
- `flutter/lib/core/di/app_dependencies.dart`
- `flutter/lib/core/network/app_sync_provider.dart`
- `flutter/lib/features/discover/data/datasources/catalog_snapshot.dart`
- `flutter/lib/features/discover/data/datasources/catalog_snapshot_download.dart`
- `flutter/lib/features/discover/data/datasources/catalog_snapshot_download_io.dart`
- `flutter/lib/features/discover/data/datasources/discover_remote_datasource.dart`
- `flutter/lib/features/discover/data/repositories/discover_catalog_sync.dart`
- `flutter/lib/features/discover/data/repositories/discover_repository_impl.dart`
- `flutter/lib/features/discover/domain/repositories/discover_repository.dart`
- `flutter/lib/features/discover/presentation/catalog_notifications_bootstrap.dart`
- `flutter/lib/features/notifications/data/services/fcm_background_handler.dart`
- `flutter/lib/features/notifications/data/services/fcm_messaging_service.dart`
- `flutter/test/catalog_snapshot_download_test.dart`
- `flutter/test/catalog_startup_test.dart`
- `flutter/test/viewport_storage_test.dart`
- `scripts/check-environments.mjs`
- `scripts/environment.mjs`
- `scripts/flutter-config.mjs`

</details>

<details>
<summary>Files added to the working tree (10)</summary>

- `backend/prisma/migrations/20261204010000_compact_catalog_public_detail_dependencies/migration.sql`
- `backend/src/jobs/catalog-publisher.job.ts`
- `backend/src/services/places/catalog-publication-state.ts`
- `backend/src/services/places/catalog-retention.ts`
- `backend/tests/catalog-publication-contract.test.ts`
- `backend/tests/catalog-publisher.database.test.ts`
- `docs/audit/ANDROID_PHYSICAL_DEVICE_VERIFICATION.md`
- `docs/audit/CATALOG_INFRASTRUCTURE_AND_PHYSICAL_DEVICE_ACCEPTANCE.md`
- `docs/audit/ENVIRONMENT_CONFIGURATION_AND_SERVICE_AUDIT.md`
- `docs/audit/FULL_APPLICATION_INTEGRATION_AND_SERVICE_VERIFICATION.md`

</details>

No tracked files were removed.
