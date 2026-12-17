# Yalla 5roga startup and performance audit

15–16 December 2026 · checkout dcbe5f0 with pre-existing staged and working changes

## Decision

**BLOCKED for production.** The A56 failure is local to opening encrypted storage. The API also incurred an avoidable network round trip during initialization. The tests below distinguish automated coverage from device and live-provider acceptance.

## 16 December follow-up and latest results

The [device, Swagger and Prisma tables](DEVICE_SWAGGER_PRISMA.md) contain the route-by-route results, request counts, caller, status, latency, repeated operation labels and slow query groups. The [anonymous contract sweep](STARTUP_API_MATRIX.md) separately checks denial and public response examples. Results below supersede earlier snapshots where the same checks were repeated.

|Scope|Result|Evidence and limit|
|---|---|---|
|Device backend|PASS|Restored pnpm dev:device with the shared-services guard. The 14:57 restart reported 206 registered and 206 documented API operations, zero mismatches, only the catalog listener running, 280.80 ms merged SQL, 289.39 ms readiness, 1,340.47 ms DB initialization, 2,434.19 ms total and 324.2 MiB RSS. Both PC and A56 LAN probes returned HTTP 200 afterward. RSS varied considerably between restarts and needs sustained profiling.|
|Swagger inventory|PASS|Compared method and path pairs to the live OpenAPI JSON. All 214 matched including eight outside /api. The isolated test app also exposes two mock storage helpers. Scripted HTTP requests exercised the spec directly. Manual Swagger UI interaction remains NOT TESTED.|
|Anonymous contracts|PASS|214 of 214 statuses matched. 199 example bodies passed schema checks. 15 body checks remain NOT TESTED.|
|Isolated HTTP success|PASS|213 of 214 documented operations returned a 2xx in at least one fixture. GET /health/ready returned the expected 503 without initialized dependencies and 200 on the normal server. Full role, validation, pagination and schema permutations on every route remain NOT TESTED.|
|Android navigation|PASS|Two more release walkthroughs on Samsung SM-A566B. Each selected Groups, Outings, Discover, Settings and Home in one process with no observed fatal, unhandled, bootstrap or DB exceptions. The app generated traffic on ten distinct allowlisted paths.|
|Android location read|BLOCKED|All six GET /api/users/cuser/locations requests returned HTTP 500 under enforced read-only PostgreSQL. See reproduction below. The other 29 allowlisted Flutter requests returned 200.|
|External effects|BLOCKED|No automated live account mutation, FCM send, WhatsApp delivery or shared worker run. Live socket authentication, complete phone flows and actual OS permission switches remain unverified.|

### Phone and backend running together

The test temporarily used scripts/audit-device-reads.mjs on the device port. It loads device configuration, verifies transaction_read_only, preloads account denials and uses the normal Express authentication and authorization stack. Only explicit GET paths can reach Express. The normal listener was restored after closing the test app. No data clear or uninstall was needed. These request counts include retries and foreground returns between 03:15 and 03:22.

|Observed release trace|Android launch ms|Splash frame ms|Firebase ms|App frame ms|Home interactive ms|Feed ready ms|PSS after tabs KiB|
|---|---:|---:|---:|---:|---:|---:|---:|
|Cold process|660|85|225|2,403|2,445|5,780|726,544|
|Second process trace|Unknown|10|164|2,414|2,459|4,452|709,828|

The trace columns are elapsed milestones from Dart main. Android reported zero launch time and an unknown launch state on the second invocation with an existing process. It cannot establish warm launch time. The guard rejected 13 FCM token registrations, three user sync attempts, 30 unmatched GETs and two intentional readiness probes before Express. Repeated requests under forced 503s warrant checking retry behavior on an isolated device deployment. They do not establish duplicate successful registrations.

LocationPrivacyRepository.lockUsers uses SELECT FOR SHARE in readOrUpdate to protect location ownership. PostgreSQL refuses this lock in a read-only transaction. tests/audit-read-paths.test.ts reproduced Prisma P2010 with SQLSTATE 25006 and passed the equivalent writable local control. Kept the lock. On a disposable DB both cuser-location-settings tests passed. With YALLA_BENCHMARK_LOCATION_SETTINGS=1 two 20-round runs measured the following local request groups. Query counts here are engine statements.

|Settings read|HTTP calls|Mean statements|First p50 / p95 ms|Repeat p50 / p95 ms|
|---|---:|---:|---:|---:|
|Legacy saved data only|2|12|6.34 / 10.44|8.82 / 23.48|
|Legacy saved data and preferences|4|19|15.48 / 28.90|17.02 / 69.47|
|Aggregate|1|7|14.20 / 30.54|10.77 / 23.85|

The aggregate uses fewer statements. Tail latency varied between runs. The narrower saved-only workload returns less information.

### Changes verified in this follow-up

**FIXED — catalog synchronization.** In datasources/places/catalog-changes.datasource.ts a completed cursor still queried changes. Legacy projection also requested images, brands, categories and vibes with empty ID sets. After validating generation and revision and handling bootstrap positions, the current head now returns an empty delta. Projection skips empty lookups. Repeatable-read consistency, current rating prior, reset behavior and cursor advancement are retained. The regression failed with six operations before the change. Both tests in audit-read-paths passed after it, including stale or future cursor handling and single-entry bootstrap. The V2 catalog fixture separately passed on a clean database.

|Shared read-only workload|Requests per run|Prisma calls before → after|Median Express ms before → after|
|---|---:|---|---|
|Legacy completed cursor|8|6 → 1|1,193.85 → 537.37|
|Compact completed cursor|8|3 first then 2 → 2 first then 1|662.28 → 536.65|
|Bootstrap limit 1|6|5 → 3|1,379.44 → 1,072.07|

Both cursor formats returned zero changes, unchanged cursors and no further page. Other controls moved slightly upward, including version 134.43 → 139.19 ms and places 386.06 → 398.92 ms. No general network improvement is inferred. A transaction can still pay for connection acquisition, begin, transaction settings and commit outside these operation counts. The anonymous bootstrap sample used four calls with a different cold state.

**FIXED — Smart Meetup candidate selection.** repositories/meetups/meetup-spatial.repository.ts previously joined the bounded places back to discoverable_places, which already projects the same underlying location. The planner repeatedly evaluated the eligibility relations. The query now bounds the eligible view directly, then computes exact distances for each origin. The original visibility, area, budget, opening time, exclusions, radius, ordering and ID tie-break remain. No schema or index change.

On disposable PostGIS, scripts/audit-spatial-plan.mjs used 400 synthetic venues, 100 affordable, two origins and a ten-result page. Each mode ran four EXPLAIN ANALYZE BUFFERS samples after warming. All samples had zero shared block reads. These are server execution times.

|Hours filter|Maximum loops before → after|Shared buffer hits before → after|Median ms before → after|Independent repeat median ms|
|---|---|---|---|---:|
|Off|160,000 → 400|1,289,616 → 7,619|753.91 → 11.56|59.64|
|On|40,000 → 100|740,322 → 3,762|2,566.11 → 22.68|17.90|

The independent repeat still scanned the small budget fixture up to 400 times. The regression checks the loop bound, first and second page IDs, distances and exclusions in both modes and rolls back. The served discovery workflow took 57.67 s before and 10.18 s after. Its eleven successful calculate requests had median 3,002.07 → 312.06 ms and maximum 7,724.12 → 734.44 ms. Slow raw calls across that file fell from 36 to nine. The fixture polls pending searches every 100 ms, so total HTTP observations varied from 206 to 41. Load and statistics differed between runs. This does not predict production latency.

**FIXED — queued WhatsApp invitations.** An isolated worker test observed queued instead of unapproved. The due-row comparison mixed the database default timestamp with the worker's millisecond clock. tests/whatsapp-reverse.test.ts reproduced it with a worker clock 10 seconds behind. services/whatsapp/invitations.ts now compares next_at to CURRENT_TIMESTAMP in the existing indexed state and due-time lookup, selecting only the three required fields. Reservation, authorization, retry budget and consent remain in place. All three focused mock tests passed. No message was delivered externally.

### Remaining latency and observability

* **PASS** for collection. monitoring/context, http, prisma, jobs, health and logger associate slow operations with request templates, job or startup stage. HTTP summaries bound operation names to 30 plus an overflow bucket, retain slow requests and report counts, totals and maxima. The warning threshold stays at 100 ms. scripts/audit-timings.mjs subscribes only when explicitly loaded. It omits SQL arguments, bodies, tokens, account IDs and coordinates.
* The final fixture matrix contains 1,347 HTTP observations and 15,386 Prisma operations, including setup and teardown. 69 reached 100 ms. The earlier slow operations from superseded suites appear separately. The largest request outlier was meetup_participants.createMany at 1,970.94 ms during group meetup creation in cuser-location-settings. It took about 44 ms on recheck and 1–24 ms in other meetup fixtures. Isolated place teardown reached 1,457.60 ms and synthetic user setup 916.33 ms. Cause of those individual spikes remains unresolved. No evidence supports a new index from those samples.
* The raw label appeared up to 29 times per calculation, 17 per transportation request and 15 per account deletion or private route. It includes distinct checks, updates and reads. The tables preserve this review list. Parameter-level duplication and precise connection wait remain NOT TESTED. Request totals can overlap and authentication already includes DB time.
* On the A56, notification sync and drafts had backend medians of 1,637.20 and 1,472.58 ms, including authentication medians of 1,365.20 and 1,205.01 ms. Their account checks through requireSessionAccount reached roughly 1.2 s, compared with approximately 132–140 ms on warm paths. Protected reads generally performed that check and one model or raw read. Groups added an activity summary. No identity or membership result was cached. Warm round trips alone can exceed the warning threshold. Connection setup, provider time and Neon wake cannot be separated from client timings alone.
* Version and individual catalog lookups each performed one query. Geography issued three concurrent lookups. Places used a single filtered projection and ranking query. The initial read-only verification included connection establishment at 1,252.23 and 1,449.01 ms. The subsequent combined startup reads were 267.89 and 270.45 ms. The shared measurements contain no server-side ANALYZE or private row data.

### Test sequence and reproduction

**PASS** Prisma validation, TypeScript no-emit compilation and pnpm audit:routes. The newest serialized full run on a fresh isolated database passed 564 of 570 with zero failures and six opt-in skips in 338.64 s. The discovery file ran before the spatial edit. The subsequent eight-file meetup, realtime and routing rerun passed 13/13 in 64.81 s. The catalog publisher, V2 catalog and Flutter social HTTP opt-ins passed separately. An earlier V2 catalog trial shared synthetic geography with other tests. A clean fixture removed the three unexpected regions. Earlier separate evidence for the other opt-ins appears below. The location benchmark recheck is reported independently.

**PASS** auth-swagger-flow exercises synthetic signup, login, changed credentials, invalid previous password and recovery using signed WhatsApp proof fixtures, real hashing and mocked Firebase transport. Expanded account-deletion, cuser-location-settings, observability-workflows and meetup-results tests exercise cross-account checks, membership, invitation decline and revocation, token removal, voting, notifications and outing handoff. The focused expanded run passed 7/7.

From backend, point YALLA_TEST_DATABASE_URL, DATABASE_URL and DIRECT_URL only at a seeded disposable local test database for the following commands. Give each capture a fresh YALLA_TIMING_RUN name. The spatial harness additionally requires the database name yalla_test_sideanon.

~~~sh
pnpm exec tsx --test --test-concurrency=1 --import ./tests/support/isolated-database.ts --import ./scripts/audit-timings.mjs tests/*.test.ts
node --import tsx --import ./scripts/audit-timings.mjs scripts/audit-anonymous.mjs
node --import tsx scripts/audit-spatial-plan.mjs
~~~

For the guarded device pass use a separate shell with the device profile. Run node --import tsx scripts/audit-device-reads.mjs --check before opening the temporary listener without --check on the free device port. Do not direct mutation tests to it. The regular server runs separately with pnpm dev:device. The following command summarizes this run's local, ignored timing directories in order. Later test files replace the same suite from an earlier directory. optins16 contains the successful publisher and social fixtures, catalog16 the clean catalog run.

~~~sh
node scripts/audit-summary.mjs device16 after16 anonymous16 pm16 catalog16 optins16 spatial16
~~~

## Architecture and scope

The device flavor uses the PC LAN origin on port 3000. The emulator loopback is inappropriate on the A56. Flutter renders the startup gate, initializes Firebase, creates private storage and repositories and restores only a cached profile matching the Firebase UID. The app owns the shared Socket.IO client, private snapshots and pending chat writes. Public Discover data has a separate SQLite lifecycle. The Node process owns Express, schema checks, authentication and authorization, Prisma, workers and realtime delivery. Firebase identity, App Check, Reverse WhatsApp ownership challenges, R2 signing, FCM and the private Valhalla sidecar have distinct trust boundaries.

The storage path introduced by e356027 runs before the reverse verification changes in d15b9a0, c1e24d7 and dcbe5f0 can handle login. The device release loaded libsqlcipher and logged successful keying, followed by this exception at 00:36:46.226 and 00:36:47.817 on Dec 15, then 01:45:38.889 on Dec 16.

~~~text
DatabaseException(unknown error (code 0): Queries can be performed using
SQLiteDatabase query or rawQuery methods only.) sql 'PRAGMA secure_delete = ON'
~~~

The original cold launch took 1,021 ms by Android am start -W, reaching only the failure UI. PSS after four seconds was 314,227 KiB. These are activity and process measures, not Dart time to interactive. No evidence implicated DNS, App Check, invalid credentials or an inaccessible key in this incident.

### Captured pre-fix trace

On Dec 16 at 01:54:13 the in-place device build logged SqfliteDatabaseException, kind unavailable, attempt 1. The original release printed only the SQL error. A diagnostic-only change captured the following frames before the repair, shortened to package file names.

~~~text
#0 SqfliteSqlCipherDatabaseFactoryImpl.wrapDatabaseException  factory_sql_cipher_impl.dart:44
#1 BasicLock.synchronized                                     basic_lock.dart:38
#2 SqfliteDatabaseMixin.txnSynchronized                       database_mixin.dart:591
#3 PrivateAppDatabase._openStorage.<anonymous closure>         private_app_database.dart:59
#4 SqfliteDatabaseMixin.doOpen                                database_mixin.dart:1128
#5 SqfliteDatabaseOpenHelper.openDatabase                     database.dart:46
#6 SqfliteDatabaseFactoryMixin.openDatabase.<anonymous closure> factory_mixin.dart:116
~~~

### Flutter changes and reproduction

The first in-place correction got past secure_delete. It reached a second exception on the same phone at 02:21:01.391. Tapping Retry at 02:23:45 produced exactly one new keying attempt and the same storage failure with attempt=2. This build showed the storage message. The legacy implementation before e356027 ran the same incompatible PRAGMA in onConfigure before onCreate could set a version.

~~~text
StateError: Unknown private cache format
#0 PrivateAppDatabase.importLegacy       private_app_database.dart:108
#1 PrivateAppDatabase._openStorage       private_app_database.dart:72
#2 AppDependencies.create                app_dependencies.dart:158
#4 _BootstrapGateState._bootstrap         main.dart:158
~~~

The second change inspects sqlite_master read-only for version zero. With no app objects beyond SQLite internals and Android metadata, it leaves the file in place and skips import. Any unknown app object or unsupported newer version still fails closed. The updated focused run passed 18/18, including preservation of a synthetic pending row in an unknown schema. The original versioned path only removes a migrated source after its encrypted transaction commits.

* private_app_database.dart uses rawQuery for the row-producing secure_delete assignment and verifies value 1, cipher availability and memory-only temporary storage. Failed configuration still stops private access. No replacement key, plaintext fallback or data reset. The existing one-time legacy importer uses a transaction and completion marker. Existing SecureStorage refuses missing keys for existing files and malformed keys for any installation.
* main.dart keeps Flutter binding and runApp in one guarded zone. The first frame precedes plugin initialization. StartupTask retains pending native work across caller timeouts and reuses completed work. A real failure releases it. Duplicate retry taps are ignored. A permanently hung native future still needs a process restart. Firebase initialization and session identity remain required.
* App Check activation overlaps local storage. Proof retrieval joins activation before requesting the token. The server still owns verification. Monitoring starts after Firebase. A synchronous background-handler registration failure no longer aborts the app. The catalog check is scheduled only after the dependency graph has been constructed and awaits no network response on the startup path. Optional failure leaves the existing synchronization recovery path intact.
* startup_shell.dart and l10n.dart distinguish storage failures in English and Arabic. General and timeout messages no longer diagnose a network fault. StartupTrace records fixed stage timings in the development flavor. Failure logs include only kind, stage, attempt, runtime type and bounded package frames.
* Run flutter test --no-pub test/startup_recovery_test.dart test/security_storage_test.dart test/startup_shell_test.dart test/catalog_startup_test.dart. **PASS** 18 tests including the row-producing Android fixture, failed security setting, missing cipher, malformed key preservation, migration replay, retained outbox, late completion, concurrent retry, real failure retry, bilingual error action and catalog recovery. The first pre-fix host run passed 474 with three skipped and missed the Android defect.

### Physical Android acceptance

**FIXED** on the authorized SM-A566B. Build with pnpm build:apk:device --arm64, install the device release with adb install -r, then cold-launch with am start -W -S. ADB reported legacy_empty_unversioned on every repaired launch, confirming version zero and no application objects. No data was cleared, app uninstalled or key reset. The file remains on the device. No emulator was used.

The backend listener was absent during these runs. This isolates API unavailability, not radio-off behavior or the effect of losing all Firebase connectivity. Home was confirmed by both the stage trace and UI automation. The first column measures Android activity launch. Remaining timing columns are milliseconds elapsed since Dart main. The first app frame follows the intentional splash animation.

|Release run|Android cold|Splash frame|Firebase ready|Private data ready|App frame|Home interactive|Android hot resume|PSS KiB|
|---|---:|---:|---:|---:|---:|---:|---:|---:|
|Upgrade|1627|8|598|1260|2511|2600|NOT TESTED|493136|
|Repeat 1|592|6|240|504|2437|2496|222|456753|
|Repeat 2|445|7|207|431|2398|2457|131|458042|
|Repeat 3|413|5|176|438|2368|2424|143|456880|

Repeat median time to Home was 2,457 ms. The original failed process never reached that stage. The splash accounts for most of the time after dependency creation. No claim of faster first render follows from these observations. The physical UI selected Groups, Outings, Discover, Settings and Home in sequence in one process. All three rounds selected the five tabs without a fatal, unhandled, bootstrap or database exception. PSS rose from 456,880 KiB cold to 592,462 idle and 676,626, 671,867 and 671,014 after successive rounds. This is substantial memory use. Three rounds cannot establish a leak. Android gfxinfo flagged 27 of 73 host frames as janky with p90/p95/p99 at 20/27/57 ms. On the Flutter surface, 94 positive presentation gaps included 78 at 8–9 ms, six at 17 ms, one at 33 ms, two at 50 ms and seven at least 1,041 ms. Idle pauses confound the latter samples. Flutter raster attribution remains NOT TESTED. The map host regression verifies no repeated GeoJSON writes on identical frames and re-population after reset. All ten map tests passed.

## Backend measurements

Run pnpm dev:device with the shared-services guard. Automatic mutation, retention, account cleanup and catalog publication are disabled. The read-only catalog listener still starts. The local test preload strips provider credentials and restricts database tests to disposable loopback yalla_test databases. No production migration was applied.

|Measurement|Before|After|
|---|---:|---:|
|Startup readiness SQL calls per successful attempt|2|1|
|Median paired readiness workload, ms|277.53|139.36|
|Observed startup readiness, ms|553.09|304.26|
|Observed database initialization, ms|1,863.30|1,396.62|
|Observed total startup, ms|2,941.37|2,602.37|
|Startup RSS, MiB|55.4|92.2|

Only the paired workload controls for connection reuse. Twelve consecutive rounds on one warmed Prisma client ran SELECT 1, ledger check plus account key projection, then combined readiness. The SELECT 1 median was 136.085 ms. Two sequential calls cost about two network round trips. The merged median saved 138.17 ms. The individual banners compare initial process startup with a watcher restart under different loads. They cannot establish a cold-start or memory improvement. Prisma connection samples were 1,715 and 1,014 ms. Separate direct pg sessions took 1,200 and 1,105 ms. These include establishment and negotiation. Four additional direct connections measured separate DNS lookups of 51.53/0.80/0.89/0.86 ms. From connect, cumulative TCP times were 137.82/133.45/133.26/133.20 ms, verified TLS 434.77/408.07/407.02/404.79 ms and PostgreSQL ready 847.39/812.43/805.71/807.42 ms. The following SELECT 1 took 133.88/132.42/130.68/131.67 ms. Pool wait and Neon wake time were not independently measured.

The final device server started in 3,510.71 ms including 2,305.09 ms DB initialization and 353.75 ms readiness. Its scoped raw query took 344.19 ms. Startup RSS was 45.7 MiB. The worker guard remained enabled and a single catalog listener started. The A56 received HTTP 200 on /health/ready via the configured LAN origin. The app was left closed after offline navigation to avoid exercising live account synchronization.

### Query ownership and plans

* **FIXED** in backend/src/server.ts, config/database.ts and jobs/account-deletion.job.ts. connectDatabase previously awaited assertDatabaseV2 (raw.$queryRaw, 273.23 ms) and loadDeletedAccounts (account_deletions.findMany, 269.12 ms) before listening. Both run once per successful startup and again on a transient retry. The second call populates the process denial set for historical accounts. It is independent of the scheduled deletion processor. UNION ALL reads the completed ledger, table markers and every account key in one snapshot. Validation precedes publication. Existing per-session status and durable tombstone checks remain. No account key enters logs. CLI readiness still reads only the ledger.
* **FIXED** the required list had stopped at 21 migrations. The three subsequent migrations cover suppression optimization, reverse verification and outing phone invitations. The configured V2 ledger had 24 completed entries. The isolated startup test rejects an incomplete WhatsApp entry and accepts an empty deletion journal. The account deletion test validates a populated denial set in a fresh process. Run the three suites database-v2-startup.database, account-deletion and whatsapp-reverse under the isolated preload. The focused run passed 12/12.
* The runtime normalizes the Neon pooled input to a direct host in AWS us-east-1. Prisma is process-scoped with default connection limit five. LISTEN requires a separate session. Two activity samples each showed three sessions and zero lock waits. pg_stat_statements was unavailable. Shared EXPLAIN chose sequential scans for both small all-row reads. Statistics estimated 24 ledger rows and zero live account deletion rows, with 239/34 and 1,420/0 sequential/index scan counts respectively. These are cumulative statistics. The account key already has a primary key for point checks. Adding an index for loading all keys has no demonstrated benefit.
* Isolated EXPLAIN ANALYZE on the merged read returned 24 migrations and four fixture keys with 17 shared buffer hits, 6.819 ms planning and 0.490 ms execution. This is a local server measurement. Shared server execution time remains unknown. The full denial set still scales with journal size.
* Startup retry is bounded to three attempts for transient database errors with exponential delay and jitter. Readiness seeds the existing health cache. A later /health/ready refresh took 470.54 ms including one 454.28 ms DB call. Warm hits reused the result. The 100 ms default warning threshold is unchanged. monitoring/prisma.ts scopes the merged operation to startup, connectDatabase and schema_and_deleted_accounts. Existing HTTP completion records aggregate DB operations by request. Unscoped slow queries outside HTTP can still emit individual warnings.

### HTTP evidence

Independent post-change local fixture, synthetic user, mocked Firebase, seeded PostGIS, Express and Socket.IO in the same Node process. One warm-up plus 120 measured sequential iterations each. Authenticated GET /api/groups/cuser p50/p95/p99 was 4.75/7.99/9.57 ms. Socket.IO explicit reconnect through server-confirmed disconnect was 4.19/6.46/10.84 ms. Each series made 121 token verification calls and the server retained zero connected sockets. CPU consumed 1,172 ms user and 265 ms system over 1,291 ms wall time including client workload. Final RSS was 127 MiB and p95 event-loop delay was 12.96 ms at 10 ms sampling resolution. This short fixture cannot rule out memory leaks or measure real Firebase latency.

For each route, discard one warm-up GET then sort 120 sequential loopback samples and use nearest ranks 60, 114 and 119. Initial p50/p95/p99 in ms were 2.70/16.16/48.38 for /health/live (200), 2.38/4.87/17.07 for /health/ready (200) and 2.69/4.11/6.01 for /api/groups (401). Final p50/p95/p99 under the same protocol were 2.35/4.95/8.36, 2.08/3.47/7.80 and 2.88/4.76/7.02 ms respectively, with unchanged status codes. This measures local handling and denial only. Tail latency moved in both directions. Authenticated Firebase, remote queries and sustained concurrent workloads need separate measurements.

**PASS** for registration. The initial shared banner reported 205 API routes. After restoring the missing endpoint, the shared banner reported 206 registered, 206 documented and zero mismatches. The isolated app registers two additional mock media helpers. [Per-operation evidence](STARTUP_API_MATRIX.md) covers 206 plus eight other documented HTTP operations. All 214 observed statuses matched, 199 example bodies passed and 15 were NOT TESTED. Of 214 requests, 194 used zero Prisma operations, 18 used one, geography used three and changes used four. No label repeated three times in an anonymous request. The initial isolated samples were 143.17 ms for geography and 187.31 ms with five calls for changes. The latest samples were 76.51 and 39.44 ms. Single observations do not establish a latency trend. Reproduce from backend with a disposable seeded YALLA_TEST_DATABASE_URL and node --import tsx scripts/audit-anonymous.mjs. The script checks local references, status, applicable response shapes, Prisma counts and repeated labels. A denial response cannot establish success, cross-account authorization or pagination.

**FIXED** the disabled WhatsApp POST webhook returned 503 without an OpenAPI entry. config/whatsapp-openapi.ts declares this result. tests/whatsapp-reverse.test.ts exercises the unconfigured handler and the documented response. Signature and single-use proof checks remain intact.

## Integration defects and reruns

* **FIXED** location setup requests. The location request button and API constant still called POST /api/smart-meetups/{sessionId}/location-requests after 8ca6a8e removed the server implementation. That omission was invisible to route parity because the corresponding OpenAPI entry was gone too. Restored the group-only route, session policy, OpenAPI entry, request use case, authorization and cooldown services, participant target ID and push-time eligibility check. The resolver now uses the current group and outing context. Only eligible peers needing setup get a target identifier. An anonymous request returns 401 before database access. The isolated smart-meetup.test.ts rerun passed 3/3 including outsider and self refusal, concurrent request deduplication, membership removal, expiration and inbox privacy. tests/observability-contract.test.ts also passed after the new policy was registered. The final isolated inventory is **206 API operations** plus two mock helpers. The linked matrix now contains 214 documented requests including eight outside /api.
* **FIXED** stale fixture expectations in meetup-results.test.ts. Saving a location and changing consent invalidate the previous recommendation. The test now asserts 409, refreshes, checks a distinct calculation and exercises creation. It also checks invalidation before publishing a replacement and checks the old ID afterward. The targeted test passed. smart-meetup.test.ts additionally verifies the precise expected approximate cell and 4,000-meter accuracy before rejecting any other coordinates or private fields.
* **PASS** all 24 migrations and reference seed on disposable PostgreSQL/PostGIS. The interrupted first run included voting timeouts. A fresh serialized backend run had 557 passes, four failures and five skips out of 566. Voting passed. Two discovery cases exceeded existing deadlines under concurrent build load. Both passed on targeted rerun without changing timeouts. The other two failures were the stale handoff and roster cases above. The final serialized run against a fresh fixture passed 561 of 567 tests with zero failures and six opt-in skips in 473.04 seconds. Run pnpm exec tsx --test --test-concurrency=1 --import ./tests/support/isolated-database.ts tests/*.test.ts from backend with YALLA_TEST_DATABASE_URL pointing only at the prepared local fixture.
* **PASS** separate coverage of the six skipped cases across runs including V2 catalog, reviews and curator media (1), reviewed geography (4), publisher delta (1), Flutter social through Express (1), synthetic RLS (1) and local sidecar matrix/contour integration. The live routing HTTP fixture first produced a partial walking estimate and later missed a cross-region distance assertion under load. It subsequently passed with a 3,781 m, 276.131 s preview and two personal car distances of 3,977 m and 221,752 m for four identically ranked branches. Intermittent routing under resource pressure remains a risk. No timeout was increased.

### Flutter verification and local catalog

* **PASS** flutter analyze --no-pub --no-fatal-infos with zero errors, zero warnings and 39 informational findings. Removed unused test imports and stale fixtures in meetup_discovery_map_test.dart and added the duplicate rendering regression. The final flutter test --no-pub --concurrency=3 run passed 482 with three opt-in skips. The external OBS_CLOUD_SMOKE case remains BLOCKED. The three native integration suites remain NOT TESTED to avoid replacing the retained install with a test harness or writing to shared services.
* **PASS** Windows SQLite synthetic catalog of 11,306 places. Import took 16,414 ms for 368,849 gzip bytes and 51,081,216 database bytes, including 45,514,752 index bytes. Six first samples and 36 warm samples used no API calls. Warm viewport, search, fuzzy and filter p50 were 24.890/42.479/42.695/27.730 ms and p95 were 36.677/72.414/140.885/41.299 ms. Plans used RTree and primary key lookups, covering token and vibe indexes and temporary ranking sorts.

Run flutter test --no-pub --concurrency=1 --reporter=expanded --dart-define=DISCOVER_BENCHMARK=true --dart-define=DISCOVER_VIEWPORT_BENCHMARK=true test/discover_catalog_benchmark_test.dart test/discover_viewport_benchmark_test.dart from flutter. The viewport harness compares two existing paths on synthetic fixtures with 24 samples per size. Columns are p95 milliseconds. Only the first timing uses the reference path. These results do not measure a change made by this audit.

|Places|Reference initial|Current initial|Page|Filter|Viewport|Search|Fuzzy|
|---:|---:|---:|---:|---:|---:|---:|---:|
|10,000|32.89|7.63|7.96|29.07|12.49|75.33|70.16|
|50,000|112.34|28.23|34.75|124.42|14.29|131.40|279.73|
|100,000|175.49|50.90|48.06|29.74|14.60|223.23|384.07|
|250,000|315.35|83.21|83.70|54.32|13.67|39.17|317.31|
|500,000|632.52|168.54|179.85|121.49|12.61|73.03|571.96|

**PASS** both opt-in catalog tests completed in 12 minutes 26 seconds.

Large fuzzy searches and index storage remain expensive on this host. No ranking changes, extra index or result cache were introduced from these synthetic results.

## Permission follow-up

The A56 reported both coarse and fine grants while the device service was disabled. The old Discover banner had no action in this state. Reopening the tab with an existing fix skipped the check. A previous launch denial could also suppress an explicit retry for the rest of the session.

* **FIXED** discover_location_message.dart and discover_map_overlays.dart provide a localized settings, Allow or Retry button. Device services and permanently denied permission open different system screens through AppPermissions. discover_page.dart observes service status while active. discover_map_provider.dart invalidates stale results and clears the marker and accuracy on revocation. map_location.dart keeps concurrent prompts single-flight and allows another explicit request. Passive activation never triggers a prompt. The starting location editor now offers the settings action for disabled services or a permanent denial.
* **FIXED** settings_preferences_section.dart links to per-app permissions and phone location settings. The system requires the user to make the final choice. notification_master_switch.dart refreshes after a return from system settings without changing the saved account preference. Existing contact selection already asks for access and offers a retry. image_source_sheet.dart handles camera and gallery permission failures after selection and offers Settings or Not now. No broad media permission is requested on launch.
* **PASS** flutter test --no-pub test/discover_location_access_test.dart test/app_preferences_test.dart test/media_permission_test.dart passed 10/10. Includes English and Arabic button routing, explicit re-request, passive resume, pending fix invalidation, denied and restored notification access, canceling a gallery request and opening settings after camera denial. The permission channels and media picker were mocked. Native switch changes, contacts and actual photo capture remain NOT TESTED.

**PASS** the final permission-inclusive run supersedes the earlier 482-test baseline. Flutter test --no-pub --concurrency=2 completed 488 tests with three opt-in skips in 162 seconds. Both catalog opt-ins passed separately. Analyzer returned 39 informational findings and no warnings or errors. The ARM64 release build completed in 419.9 seconds. The 84.6 MB APK upgraded in place on the SM-A566B using adb install -r. Android cold activity launch took 802 ms and the release trace reached Home in 2,494 ms from Dart main. API access was isolated during this run. The empty legacy marker appeared at 810 ms.

**BLOCKED** native button round trip. The A56 service was disabled before launch. After navigating to Discover the automated check did not find the expected banner text. Follow-up observations found another foreground activity and the service enabled. The test did not tap Open settings or change the switch. Native rendering and return still require an uninterrupted device check. The background test instance was closed before restarting pnpm dev:device. The restored server reported 206/206 operations, 0 mismatches, jobs disabled except the listener and startup of 3,264.62 ms. A probe during startup failed. After readiness both local probes and the A56 LAN readiness call returned HTTP 200.

## Feature verification matrix

PASS in the middle column is limited to the named test boundary. A mock delivery, host widget or anonymous response is insufficient for live acceptance.

|Area|Evidence|Unverified scope|
|---|---|---|
|Registration, sign-in, session, account changes|PASS account sync, UID matching, login and group identity, Firebase middleware and revocation tests|BLOCKED live accounts, expired phone session, real password recovery, logout and phone changes|
|Reverse WhatsApp, hidden numbers and ownership|PASS signature, channel and single-use PostgreSQL proof tests, no legacy proof exchange|BLOCKED real sender, username and contact sharing, recovery and verification delivery|
|Account deletion and isolation|PASS deletion journal, group transfer, provider retry mock, denied sessions, synthetic RLS and revocation|BLOCKED production grants, actual Firebase and object erasure|
|Storage and migration|PASS secure storage, atomic migration replay, outbox and key refusal fixtures|NOT TESTED actual damaged Keystore, iOS Keychain and populated native upgrade fixtures|
|Group management and invitations|PASS creation, membership, permissions, signup claims, deep links, invite lifecycle and activity receipts|BLOCKED external invitation delivery and live app links|
|Outings, drafts, special events, attendance, confirmation and lifecycle|PASS HTTP and realtime fixture, RSVP/GPS separation, tie-breaks and concurrent vote replacement on fresh run|NOT TESTED live multi-device scheduling, location proof and reminders|
|Messages, read receipts and offline sends|PASS chat deduplication, revoked membership, persisted queue, group activity and Flutter social smoke through Express|NOT TESTED long disconnect, multi-phone convergence and attachment recovery|
|Realtime access and updates|PASS established socket revocation, expiration, room cleanup, requester-only discovery and scoped group events|NOT TESTED real-network reconnect latency, connection churn and leak soak|
|Discover, place details, search, filters, reviews and geography|PASS local search and pagination, catalog recovery, snapshot publication delta, curator and reviewed geography fixtures|NOT TESTED full-size device catalog benchmark, long offline resync and live provider changes|
|Maps, saved places, saved locations and privacy|PASS map selection, layers, pin scale and conditional visibility tests including approximate, hidden and authorized exact access|NOT TESTED native GPS, gestures, clustering and animation frame pacing|
|Smart Meetup, ranking and search|PASS scoped stale handoff, publication, geographic filters, incremental search and result cap on rerun|NOT TESTED full end-to-end cancellation and recovery across app suspension|
|Valhalla and transportation|PASS local sidecar Cairo/Giza contours and multimode matrices, live route preview rerun, mock caching and typed failures|FAIL intermittent HTTP estimates under concurrent workload|
|Notifications and replies|PASS dispatcher, preferences, inbox synchronization, read state, FCM provider and storage fixtures|BLOCKED live delivery, OS permission and background actions on multiple accounts|
|Media, R2 and CDN|PASS signed URL boundary, visibility, conditional publication and mock adapters|BLOCKED shared-bucket upload and deletion, live CDN consistency|
|Home, onboarding, navigation and settings|PASS host animation, reduced motion, Skip, locale, theme, Home, settings and layout tests|NOT TESTED complete physical RTL, large text, dark mode and navigation walkthrough|
|Loading, empty, offline and retry states|PASS host error handling, cached browsing, retry, recovery and account isolation tests|NOT TESTED exhaustive screen state permutations and network transitions|
|Deployment, diagnostics and infrastructure|PASS migration rehearsal, Prisma validation, TypeScript, audit:routes and contract inventory|BLOCKED hosted alerts, production build, iOS, sustained CPU, heap and event-loop profiles|

## Verification boundaries

All shared database work used reads. Disposable tests used local PostGIS, mocks and synthetic users. No real WhatsApp or push delivery was requested. The original Android installation was retained. No signing or environment secrets are in the report. No deployment, commit or push was performed. No new production migration or index is proposed.
