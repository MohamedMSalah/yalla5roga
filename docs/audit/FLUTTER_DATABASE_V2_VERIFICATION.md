# Flutter and Database V2 integration verification

**Production application rollout remains NO-GO.** Step 9 device and emulator testing was excluded at the user's request. Hosted integration acceptance is outstanding. The configured production build needs its public API origin. The code and additive Neon taxonomy migration were published separately as recorded below.

[API operation coverage](FLUTTER_DATABASE_V2_API_COVERAGE.md) · [Database-to-client coverage](../database-v2/flutter-data-coverage.md) · [Release runbook](../development/PRODUCTION_DEPLOYMENT.md)

## My Locations redesign verification (2026-12-05)

- The physical Samsung Galaxy A56 passed four integration tests for saved-location management, English light mode, Arabic RTL dark mode, pending-save recovery, the fixed-pin MapLibre picker, and foreground GPS. The device suite used fixture responses for saved-location storage and geocoding. The normal debug app was reinstalled, launched, and hot-reloaded on the same phone.
- Nineteen Flutter regression tests and eleven backend checks passed. The backend fixtures covered saved-location ownership, transport preferences, default replacement, retry conflict handling, location privacy, Smart Meetup overrides, and geocoding. The database-backed fixtures ran on disposable PostgreSQL/PostGIS.
- The approved `20261205010000_saved_location_parents_house` migration was rehearsed locally and on an isolated Neon branch. The pre-migration recovery branch covers the snapshot quota limit. Production `yalla5roga_database_v2` reported all twelve migrations current, with matching checksums and an empty Prisma schema diff. The hosted backend release and end-to-end hosted acceptance remain pending.

## Environment and prerequisites

- Windows checkout based on `fc95a2a` on `main`, with concurrent catalog work already present when verification started. Changes from that work are preserved.
- Backend compiled with the generated Prisma Client and no TypeScript diagnostics. Prisma validated the schema.
- The configured Neon target is `yalla5roga_database_v2`. The compute does not contain a database named `yalla_v2_final`. At the start of verification, read-only inspection confirmed seven applied, unrolled-back migrations with matching checksums. The eighth migration, `20261203010000_catalog_outdoor_and_learning_categories`, was pending at that point.
- Disposable loopback PostgreSQL 18.7 replayed all eight migrations with PostGIS. A separate rehearsal reproduced the seven-migration baseline and its original reference seed, then applied the exact eighth migration. Prisma status was current, the database-to-Prisma diff was empty, and the active Egyptian policy allowed all six new categories. The SQL metadata fingerprints matched hosted Neon across relations, column definitions, indexes, constraints, triggers, views, application routines and enums.
- Neon reads accessed schema and aggregate public catalog counts. All fixture writes used isolated loopback databases. Hosted Firebase accounts and Cloudflare R2 objects were outside the fixture environment.
- The baseline needed `database/03_seed_reference_data.sql` after migration replay. An initial unseeded suite could not resolve fixture geography. The seeded test databases used the repository reference seed.

## Implemented fixes and causes

| Area | Root cause | Change and regression coverage |
| --- | --- | --- |
| Dio token refresh | The retry handler returned the original 401 when the refreshed request got a definitive API error. Requests without an explicit caller guard could complete after an identity change. | Return the retry response or failure. Bind the originating account and cancel a response after an account switch. Network tests exercised 401 to 403 and an in-flight account switch. |
| Auth restoration | A legacy token could survive a preference-only restart or come back from an older cached profile. The online profile refresh treated a definitive authorization denial like a cache fallback. | Remove legacy credentials while reading the profile and rewrite the sanitized display profile. Propagate session denials. Regressions seed legacy preferences and assert the actual 401. |
| HTTP 429 feedback | Flutter treated rate limiting as an unexpected failure. | Map HTTP 429 to the translated retry-later message in English and Arabic. |
| Public catalog synchronization | Version polling invalidated viewport coverage without consuming the changes feed. Delayed responses or old cache generations could restore withdrawn records. | Exchange the version head cursor, reconcile only cached rows, apply a bounded reset, and fence old async results. Preserve local pins and native basemap downloads. |
| Places and geography | Discovery omitted canonical hierarchy filtering and some place identity fields. Missing price was represented as a price tier. Previously displayed detail could survive a definitive catalog denial. | Expose and validate verified V2 geography, intersect scoped map filters, preserve canonical DTO IDs and safe pin references, distinguish unknown price, and clear withdrawn detail. |
| Voting | A tap mapped a displayed option index through refreshed provider state. | Submit the option IDs and round from the displayed ballot. Verify persistence and independent RSVP in the loopback smoke. |
| Chat | The provider required a ready socket before making a canonical REST read-receipt write. | Open chat via authenticated REST and reconcile while the socket reconnects. Verify the persisted receipt in PostgreSQL. |
| Notifications | A prior refresh or account could finish a newer inbox operation. | Fence refresh and read reconciliation to the current request and account. |
| Smart Meetup | The client required the legacy governorate alias, rendered an empty compatibility payload and used an outer version for batch responses. | Use canonical optional hierarchy filters and nationwide Balanced defaults. Animate authorized graph edges or render the available contours, and show safe progress and partial states. Preserve earlier eligible selections and fence stale batch and overlay responses. |
| Smart Meetup timeouts | A PostgreSQL statement cancellation reached the compatibility API as a generic 500. The incremental test's 20 ms polling could also exceed the API rate limit. | Map spatial query cancellation to the documented 504 and incremental deadline stage. Keep fixture polling within the request budget while retaining terminal-state assertions. |

## Feature verification matrix

The PASS rows are limited to the executed scenario named in the row. PARTIALLY VERIFIED describes observed layer or fixture evidence with an outstanding end-to-end step. BLOCKED indicates a required environment or resource was unavailable.

| Feature or scenario | Status | Evidence and limit |
| --- | --- | --- |
| Authenticated Firebase phone/password sign-in, signup, logout and legacy UID | PARTIALLY VERIFIED | Backend and Flutter adapter fixtures exercise the contracts. Hosted SMS, session restoration after process death and real identity acceptance need staging. |
| OTP, password recovery and reset | PARTIALLY VERIFIED | Backend recovery tests exercise proof, expiry and persistence with synthetic identity. No hosted SMS was sent. |
| Expired credential, Dio refresh and account fencing | PASS | Focused tests exercised one retry, actual post-refresh denial and account switch during an in-flight response. |
| Device token persistence and secure session restoration | PARTIALLY VERIFIED | Reviewed Firebase-owned credential path and tested cached profile cleanup. Native keystore storage and cold session restore are BLOCKED. |
| Profile, profile media and account deletion | PARTIALLY VERIFIED | Synthetic backend suites and Flutter profile/restore paths. Hosted Firebase, signed R2 delivery and deletion-worker completion require isolated staging resources. |
| Country, governorate and area selection | PARTIALLY VERIFIED | Canonical hierarchy, scoped query and selection code. Native selector/rendering still requires device acceptance. |
| Cairo, Giza and Alexandria | PASS | Read-only V2 catalog counts by verified governorate were 5,201, 1,472 and 1,355, respectively. |
| Place eligibility and publication | PARTIALLY VERIFIED | Public reads use the V2 publication view. Catalog HTTP fixtures assert visible and withdrawn rows. Full native UI revalidation remains open. |
| Category, vibe, pin, brand, branch and detail | PARTIALLY VERIFIED | Catalog DTO, HTTP and Flutter tests. Native pins/labels and verified public photo/logo delivery are open. |
| Images, prices, budgets and opening hours | PARTIALLY VERIFIED | Catalog and rating/routing fixtures cover approved projection, price precision and evidenced hours. Native gallery and complete special-date display are open. |
| Search, nearby, category filters, sorting and pagination | PARTIALLY VERIFIED | Backend filters and scoped pagination, Flutter controller/viewport tests. No native interaction with the deployed catalog. |
| MapLibre native viewport, selection and clustering | NOT TESTED | Step 9 was excluded by request. |
| Viewport debounce, stale responses and generation reset | PARTIALLY VERIFIED | Flutter provider/SQLite and contract regressions. Native upgrade from a populated legacy installation is open. |
| Saved venues, synchronized personal locations and local-only pins | PARTIALLY VERIFIED | Server bookmark and owned location contracts, data models and SQLite isolation. Native persistence and OS-level offline behaviors are open. |
| Offline maps download, pause, retry, resume and delete | BLOCKED | Requires MapLibre native installation and a controlled connectivity run. Interrupted downloads, low disk space and OS restart remain open. |
| Group membership and roster through Flutter and PostgreSQL | PASS | Loopback Flutter smoke read the group and membership roster via Dio and the live test API. |
| Group creation, edit, deletion, role and removal | PARTIALLY VERIFIED | Backend DB fixtures and Flutter contracts. Full native owner/member/removed-member journey is open. |
| Group and outing invitation states and privileges | PARTIALLY VERIFIED | Isolated authorization, decision and messaging tests. Native deep links, pending/expired/revoked interactions and WhatsApp delivery need staging. |
| Group outings, standalone events, drafts and direct/map selection | PARTIALLY VERIFIED | Backend/Flutter automated suites cover service and DTO paths. Complete wizard, draft reopen, guest invitation and map selection require device acceptance. |
| Edit, cancel, upcoming, history and saved outings | PARTIALLY VERIFIED | Existing backend and client cases. No rendered native acceptance of the whole lifecycle. |
| Ballot and independent RSVP through Flutter and PostgreSQL | PASS | Flutter submitted an option and `Maybe` through the real API. DB readback verified both persisted, with no implicit arrival. |
| Vote modification, deadline, automatic closure, ties, revote, dice and confirmation | PARTIALLY VERIFIED | Backend fixtures cover concurrent ballots and resolution, restriction by role and server authority. Realtime native voting and tie display are open. |
| Going, Maybe and Not Going transitions and realtime GPS | PARTIALLY VERIFIED | Scoped RSVP and arrival fixtures. Android GPS disabled, permission denied, distance/accuracy at actual OS level and live updates need device testing. |
| Smart Meetup groups, standalone, participation, consent and override versions | PARTIALLY VERIFIED | Authoritative backend/Flutter contracts and fixture tests. Full device routing journey and hosted access remain open. |
| Smart Meetup reachability, expansions, matrix, fairness, rating and initial/continued results | PARTIALLY VERIFIED | Isolated PostGIS, routing doubles, Swagger and Flutter model/provider tests. Live private Valhalla composition requires a reachable test graph. |
| Smart Meetup public or authorized map results, previous selections, nullable and failure states | PARTIALLY VERIFIED | Client and backend tests cover privacy, stale results and continuation. Native rendering and visual road geometry are open. |
| Personal locations, default, per-location transportation and temporary start | PARTIALLY VERIFIED | Server and Flutter DTO/permission/expiry tests. Native forms, account switch and operating-system location permissions need staging. |
| Exclusions, approximate and hidden availability, requests and consent revocation | PARTIALLY VERIFIED | Isolated relationship and authorization cases and UI controller evidence. Multi-device acceptance pending. |
| Chat send and receipt through Flutter and PostgreSQL | PASS | Issued real HTTP calls and checked message and receipt rows in PostgreSQL. |
| Chat pagination, edit/delete limits, dedupe, receipt counters and reconnect | PARTIALLY VERIFIED | Backend REST/Socket.IO, Flutter provider and queue tests. Mobile network transitions and receipt delivery require native devices. |
| In-app inbox, read/unread, invite and route navigation | PARTIALLY VERIFIED | Real read in loopback smoke, inbox reconciliation and navigation tests. Native cold-start actions remain open. |
| FCM, voting/outing/location/departure pushes and WhatsApp delivery | BLOCKED | Isolated token/preference and outbox fixtures do not establish hosted delivery or native rendering. |
| Reviews, edits/deletes, reports/blocks and weighted ratings | PARTIALLY VERIFIED | Isolated catalog/review HTTP and DB checks. Native review workflow, account-erasure effect in a hosted staging environment and gallery UI remain open. |
| Offline and HTTP error handling | PARTIALLY VERIFIED | Tests cover account/cache fallback, selected 4xx/5xx, authorization and routing failures. Real carrier instability, insufficient storage, restart mid-operation and device background recovery remain open. |
| Physical Galaxy A56, Pixel 6a and iOS acceptance | NOT TESTED | Step 9 was excluded by request. The disposable emulator was shut down before app installation or testing. |

## Verification evidence

- **Backend and Swagger.** The final build and TypeScript check passed. The complete seeded backend run recorded 502 passes, two failures, one cancellation and five skips. The three failed or cancelled cases passed in a nine-test focused rerun after the deadline and polling fixes. A subsequent broad repeat was stopped after local resource contention caused a timeout in a previously passing case. The catalog/curator/media scenario passed separately, the reviewed geography suite passed four tests against its dedicated database, and the Python importer suite passed all 12. The route inventory documents 189 application operations.
- **Flutter.** `flutter pub get` succeeded. All 251 tests in the host Flutter suite passed. `flutter analyze` found zero errors and warnings and 34 informational lints. The focused Smart Meetup suite passed 25 tests, and the auth/error regression run passed 28. The focused road HTTP/Swagger run passed 9. These focused counts overlap the larger regression suites.
- **Flutter through the live API.** The opt-in `flutter-social-v2-smoke.test.ts` passed with synthetic Firebase verification. It checked member role and roster state through the actual Flutter Groups provider, repository and Dio, plus outing, ballot, RSVP, chat and inbox behavior through the Flutter API adapters. Prisma readback confirmed the ballot, RSVP, chat and receipt rows. The listener and fixture records were cleaned up.
- **Security and authorization.** Local coverage checks Firebase verification seams, active-account gates, resource authorization, Socket.IO audience, signed media capability scope and catalog publication. Sensitive data and worker metadata stay outside ordinary DTOs. The hosted Firebase Admin token exchange and phone-sign-in configuration read succeeded. The local production profile has no complete R2 configuration. Hosted signature delivery, ingress behavior, OS credential persistence and provider retention remain staging gates.
- **HTTP and DTOs.** The API matrix shows Swagger request and response definitions. Automated cases cover selected validation, unauthenticated, forbidden, missing, conflicting, rate-limit and server failure responses. Test evidence is scoped to the operations actually exercised. UUIDs and Firebase UIDs use separate types. Prices and catalog revisions have string-safe wire representations. GeoJSON uses longitude then latitude.
- **Android and iOS.** The debug Android APK built successfully. The device-flavor release attempt lost its Gradle daemon, and a slower retry did not finish. The Flutter SDK integration suite exists for later native acceptance. Step 9 was excluded from this run. The production release configuration check rejected the missing `API_BASE_URL`.

## Performance

The loopback HTTP benchmark collected 45 measured calls per route after warmup. The six routes returned their expected statuses on all 270 calls. These are local backend measurements.

| Endpoint or probe | p50 | p95 | p99 |
| --- | ---: | ---: | ---: |
| Root | 2.416 ms | 6.635 ms | 7.002 ms |
| Liveness | 2.040 ms | 7.051 ms | 28.646 ms |
| Place license metadata | 6.015 ms | 17.095 ms | 19.138 ms |
| GeoJSON validation response | 2.579 ms | 7.975 ms | 18.319 ms |
| Group unauthenticated response | 2.319 ms | 6.337 ms | 6.830 ms |
| Notification unauthenticated response | 2.504 ms | 8.867 ms | 12.174 ms |

The isolated outing detail benchmark ran 200 samples per approach. The current direct projection used two Prisma operations per read and measured 7.525 ms p50, 12.708 ms p95 and 22.810 ms p99. The refetch baseline used three operations and measured 10.308 ms p50, 20.263 ms p95 and 27.440 ms p99. Node RSS samples ranged from 256.90 to 327.85 MiB. These figures do not represent production or Flutter device performance.

A read-only Neon query for a 50-place Cairo viewport used the public eligibility view, coordinate bounds and the same spatial predicate as the catalog. One observation took 493.630 ms execution and 30.655 ms planning. An equivalent materialized candidate probe used the spatial index and took 493.605 ms execution. The comparison did not demonstrate a query improvement.

Flutter startup, frames, map rendering, image caching, app memory, Socket.IO stability on mobile and on-disk map storage were outside the requested device run. Live Smart Meetup time requires the isolated private routing graph. The bounded viewport and catalog-delta strategy avoids bootstrap downloads of the whole catalog.

## Release gates

The application rollout requires a validated public origin and production build, native acceptance, and staging evidence for Firebase, FCM, R2 and Valhalla. Use the release runbook for exact fixtures and acceptance commands.

## GitHub and Neon rollout on 2026-12-04

- Published the implementation, catalog synchronization work and verification documents to GitHub main at `226d5267e934afc127dfedd8721115fb77580a64` before updating Neon.
- Took a read-only backup of the affected reference rows and migration ledger outside the checkout, then used the target-checked production Prisma workflow to apply `20261203010000_catalog_outdoor_and_learning_categories` to `yalla5roga_database_v2`.
- Post-deployment verification matched all eight migration checksums to the checkout. Prisma reported zero pending migrations and no schema difference. The ledger had no unfinished migrations. All six new category rows and their parent groups were active, and Egypt's active eligibility policy allowed each category.
- Stopped the disposable PostgreSQL server and removed its data directory and the temporary Python dependencies. Shared user and venue records stayed outside the fixture writes.

## Modified files

This list covers the integration changes. Several files also include pre-existing catalog work. Git status in the workspace includes those independent changes.

<details>
<summary>File inventory</summary>

### Backend and tooling

- `.gitattributes`
- `backend/prisma/migrations/20261203010000_catalog_outdoor_and_learning_categories/migration.sql`
- `backend/scripts/audit-api-consumers.ts`
- `backend/src/config/meetup-openapi.ts`
- `backend/src/config/places-openapi.ts`
- `backend/src/controllers/meetups/meetup-session.controller.ts`
- `backend/src/controllers/places/catalog.controller.ts`
- `backend/src/datasources/places/catalog.datasource.ts`
- `backend/src/repositories/meetups/meetup-preferences.repository.ts`
- `backend/src/repositories/meetups/meetup-session.repository.ts`
- `backend/src/repositories/places/catalog.repository.ts`
- `backend/src/routes/meetups/meetup.routes.ts`
- `backend/src/routes/places/place.catalog.routes.ts`
- `backend/src/services/routing/road-network-expansion.service.ts`
- `backend/src/usecases/meetups/meetup-discovery.usecases.ts`
- `backend/src/usecases/places/catalog.usecase.ts`
- `backend/src/validators/places/catalog.validator.ts`
- `scripts/production-config-audit.mjs`
- `backend/src/repositories/geography/verified-geography.ts`

### Flutter implementation

- `flutter/lib/core/cache/offline_snapshots.dart`
- `flutter/lib/core/error/error_codes.dart`
- `flutter/lib/core/error/exception_mapper.dart`
- `flutter/lib/core/error/failure_message_mapper.dart`
- `flutter/lib/core/localization/l10n.dart`
- `flutter/lib/core/maps/road_exploration_map_layer.dart` (removed compatibility implementation)
- `flutter/lib/core/maps/yalla_map_markers.dart`
- `flutter/lib/core/network/api_client.dart`
- `flutter/lib/core/network/dio_interceptors.dart`
- `flutter/lib/core/widgets/yalla_map_view.dart`
- `flutter/lib/features/auth/data/datasources/auth_local_datasource.dart`
- `flutter/lib/features/auth/data/repositories/auth_repository_impl.dart`
- `flutter/lib/features/chat/presentation/providers/outing_chat_provider.dart`
- `flutter/lib/features/discover/data/datasources/discover_remote_datasource.dart`
- `flutter/lib/features/discover/data/datasources/places_local_store.dart`
- `flutter/lib/features/discover/data/models/suggested_place_model.dart`
- `flutter/lib/features/discover/data/repositories/discover_repository_impl.dart`
- `flutter/lib/features/discover/domain/entities/place_catalog.dart`
- `flutter/lib/features/discover/domain/entities/suggested_place.dart`
- `flutter/lib/features/discover/domain/repositories/discover_repository.dart`
- `flutter/lib/features/discover/presentation/pages/discover_place_details_page.dart`
- `flutter/lib/features/discover/presentation/providers/discover_provider.dart`
- `flutter/lib/features/discover/presentation/providers/place_catalog_provider.dart`
- `flutter/lib/features/discover/presentation/widgets/cards/suggested_place_tile.dart`
- `flutter/lib/features/discover/presentation/widgets/discover_filter_chips.dart`
- `flutter/lib/features/notifications/presentation/providers/notifications_provider.dart`
- `flutter/lib/features/outings/data/datasources/outings_remote_datasource.dart`
- `flutter/lib/features/outings/data/repositories/outings_repository_impl.dart`
- `flutter/lib/features/outings/domain/entities/place.dart`
- `flutter/lib/features/outings/domain/repositories/outings_repository.dart`
- `flutter/lib/features/outings/presentation/providers/outings_provider.dart`
- `flutter/lib/features/outings/presentation/widgets/smart_meetup_location_source.dart`
- `flutter/lib/features/smart_meetup/data/datasources/smart_meetup_remote_datasource.dart`
- `flutter/lib/features/smart_meetup/data/models/meetup_discovery_model.dart`
- `flutter/lib/features/smart_meetup/data/models/meetup_preferences_model.dart`
- `flutter/lib/features/smart_meetup/data/models/meetup_road_network_model.dart` (removed compatibility implementation)
- `flutter/lib/features/smart_meetup/data/repositories/smart_meetup_repository_impl.dart`
- `flutter/lib/features/smart_meetup/domain/entities/meetup_discovery.dart`
- `flutter/lib/features/smart_meetup/domain/entities/meetup_preferences.dart`
- `flutter/lib/features/smart_meetup/domain/entities/meetup_road_network.dart` (removed compatibility implementation)
- `flutter/lib/features/smart_meetup/domain/entities/smart_meetup_realtime_event.dart`
- `flutter/lib/features/smart_meetup/domain/repositories/meetup_discovery_repository.dart`
- `flutter/lib/features/smart_meetup/presentation/pages/smart_meetup_map_page.dart`
- `flutter/lib/features/smart_meetup/presentation/providers/meetup_map_state.dart`
- `flutter/lib/features/smart_meetup/presentation/providers/meetup_preferences_provider.dart`
- `flutter/lib/features/smart_meetup/presentation/providers/meetup_road_exploration.dart` (removed compatibility implementation)
- `flutter/lib/features/smart_meetup/presentation/providers/meetup_search_provider.dart`
- `flutter/lib/features/smart_meetup/presentation/providers/smart_meetup_provider.dart`
- `flutter/lib/features/smart_meetup/presentation/widgets/applied_preferences_bar.dart`
- `flutter/lib/features/smart_meetup/presentation/widgets/meetup_preference_chips.dart`
- `flutter/lib/features/smart_meetup/presentation/widgets/meetup_preferences_bottom_sheet.dart`
- `flutter/lib/features/smart_meetup/presentation/widgets/meetup_preferences_summary.dart`
- `flutter/lib/features/smart_meetup/presentation/widgets/smart_meetup_map_canvas.dart`
- `flutter/lib/features/smart_meetup/presentation/widgets/smart_meetup_map_controls.dart`
- `flutter/lib/core/maps/reachability_map_layer.dart`
- `flutter/lib/features/discover/presentation/widgets/discover_geography_filter.dart`
- `flutter/lib/features/smart_meetup/data/models/meetup_reachability_model.dart`
- `flutter/lib/features/smart_meetup/domain/entities/meetup_reachability.dart`
- `flutter/lib/features/smart_meetup/presentation/providers/meetup_reachability_overlay.dart`

### Tests and test configuration

- `backend/tests/catalog-v2.database.test.ts`
- `backend/tests/meetup-network-contract.test.ts`
- `backend/tests/meetup-incremental-swagger.test.ts`
- `backend/tests/observability-contract.test.ts`
- `backend/tests/places-catalog.test.ts`
- `backend/tests/road-network-expansion.test.ts`
- `flutter/pubspec.lock`
- `flutter/pubspec.yaml`
- `flutter/test/core/network/request_monitoring_test.dart`
- `flutter/test/error_handling_test.dart`
- `flutter/test/group_account_linking_test.dart`
- `flutter/test/map_selection_test.dart`
- `flutter/test/meetup_discovery_map_test.dart`
- `flutter/test/meetup_preferences_test.dart`
- `flutter/test/motion_test.dart`
- `flutter/test/offline_snapshots_test.dart`
- `flutter/test/outings_hydrate_optimization_test.dart`
- `flutter/test/viewport_storage_test.dart`
- `backend/tests/flutter-social-v2-smoke.test.ts`
- `flutter/integration_test/auth_entry_test.dart`
- `flutter/test/social_reconciliation_test.dart`
- `flutter/tool/social_v2_smoke_test.dart`

### Documentation

- `AGENTS.md`
- `README.md`
- `docs/API_CONTRACTS.md`
- `docs/AUTHENTICATION_AND_AUTHORIZATION.md`
- `docs/DATABASE_ARCHITECTURE.md`
- `docs/FLUTTER_ARCHITECTURE.md`
- `docs/SYSTEM_ARCHITECTURE.md`
- `docs/SYSTEM_DESIGN.md`
- `docs/audit/README.md`
- `docs/database-v2/application-impact-report.md`
- `docs/development/PLACE_CATALOG.md`
- `docs/development/PRODUCTION_DEPLOYMENT.md`
- `docs/development/SMART_MEETUP_SEARCH.md`
- `docs/development/TESTING.md`
- `docs/development/VALHALLA_ROUTING.md`
- `docs/audit/FLUTTER_DATABASE_V2_API_COVERAGE.md`
- `docs/audit/FLUTTER_DATABASE_V2_VERIFICATION.md`
- `docs/database-v2/flutter-data-coverage.md`

</details>
