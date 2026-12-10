# My Locations, Location Privacy and Smart Meetup

Implementation and verification record for the December 10, 2026 checkout. The reference informed the Location Privacy, Group Info and group privacy sheet styling. The written brief defines behavior and scope.

## User flows

| Entry point | Behavior | Owning implementation |
| --- | --- | --- |
| Settings → My Locations | Saved locations appear first. The page highlights the default and provides a default picker, Location Privacy, inline transportation and Add Location. | [My Locations](../../flutter/lib/features/saved_locations/presentation/pages/my_locations_page.dart), [SavedLocationCard](../../flutter/lib/features/saved_locations/presentation/widgets/saved_location_card.dart), [DefaultLocationSelectionSheet](../../flutter/lib/features/saved_locations/presentation/widgets/default_location_selection_sheet.dart), [TransportationSelector](../../flutter/lib/features/saved_locations/presentation/widgets/transportation_selector.dart) |
| My Locations → Add Location or a saved card | One editor covers creation and editing, six location types, editable names, search, MapLibre point selection, foreground GPS, default assignment, and confirmed deletion. Search checks the installed Discover catalog and uses the existing geocoder for addresses and missing places. | [Add/Edit Location](../../flutter/lib/features/saved_locations/presentation/pages/add_edit_location_page.dart), [MapLibre editor](../../flutter/lib/features/saved_locations/presentation/widgets/saved_location_editor_map.dart), [Saved location provider](../../flutter/lib/features/saved_locations/presentation/providers/saved_locations_provider.dart) |
| Settings → My Locations → Location Privacy | The account owner can set Exact, Approximate or Hidden, manage routing consent and open any active group's settings. | [Location Privacy](../../flutter/lib/features/location_privacy/presentation/pages/location_privacy_page.dart), [Privacy provider](../../flutter/lib/features/location_privacy/presentation/providers/location_privacy_provider.dart) |
| Group Details → Group Info → My Location Privacy | Active members can change their own policy. Both entry points use the same group sheet and state. Group Info also links to the existing account notification settings. | [Group Info](../../flutter/lib/features/groups/presentation/pages/group_info_page.dart), [Group privacy sheet](../../flutter/lib/features/location_privacy/presentation/widgets/group_location_privacy_sheet.dart), [Group privacy card](../../flutter/lib/features/location_privacy/presentation/widgets/group_privacy_card.dart) |
| Registration → Add Location | The first server-confirmed personal location completes new-account setup. Existing accounts are grandfathered. Deleting the last location leaves the completion flag set. | [Location onboarding gate](../../flutter/lib/features/saved_locations/presentation/widgets/location_onboarding_gate.dart) |

## Database and API

The forward migration adds Exact to the existing visibility enum and allows a null group visibility override to inherit the current account preference. It retains historical explicit overrides and routing exclusions. The existing one-row-per-owner primary key and composite foreign keys enforce the ownership of the selected personal location. The migration adds first-save and deferred invariant checks without creating parallel settings tables. A transaction replaces a deleted default with the oldest remaining personal location, ordered by creation time and ID. The migration preserves saved records and leaves legacy bookmark defaults available for accounts without personal locations. The existing DB V2 startup guard checks the migration without applying it. [Prisma schema](../../backend/prisma/schema.prisma) · [Migration](../../backend/prisma/migrations/20261210000000_current_user_location_settings/migration.sql) · [Startup guard](../../backend/src/config/database.ts) · [Database architecture](../DATABASE_ARCHITECTURE.md)

| Methods | Current-user paths | Behavior |
| --- | --- | --- |
| GET, POST | `/api/users/cuser/locations` | Read the collection and default together, or create an owned location. |
| GET, PATCH, DELETE | `/api/users/cuser/locations/{locationId}` | Read, edit or delete an owned location. Delete returns the resulting default. |
| PUT | `/api/users/cuser/locations/default` | Select an owned personal starting location. |
| GET, PATCH | `/api/users/cuser/location-preferences` | Read the preference summary or update supplied preferences atomically. |
| PUT | `/api/users/cuser/location-preferences/{transportation,privacy,private-routing}` | Update one preference, including a comparison value for replayable changes or the current consent policy when granting routing use. |
| GET | `/api/users/cuser/group-location-privacy` | Load current member groups and effective privacy in one response. |
| GET, PUT, DELETE | `/api/groups/{groupId}/cuser/location-privacy` | Read, set or remove the caller's override. Removing it restores inheritance. |
| GET, PUT, DELETE | `/api/users/cuser/location-preferences/private-routing/excluded-groups` and its `/{groupId}` child | Manage the caller's existing routing exclusions independently of marker visibility. |

The current-user routes use verified Firebase identity, standard success envelopes and private no-store responses. Released routes retain compatibility. The API reference and Swagger describe request bodies, response schemas and status codes. [API contracts](../API_CONTRACTS.md) · [Saved locations routes](../../backend/src/routes/users/user.saved-location.routes.ts) · [Preferences routes](../../backend/src/routes/users/user.location-privacy.routes.ts) · [Locations Swagger](../../backend/src/config/saved-locations-openapi.ts) · [Privacy Swagger](../../backend/src/config/location-privacy-openapi.ts)

## Smart Meetup and authorization

The server resolves current participants and starts with session inputs, then linked outing inputs, then saved defaults. Transportation follows explicit input, saved-location preference, account preference and Car. The active graph decides whether the mode can be used. An unsupported mode remains distinct from Car. The session policy and effective location policy run before readiness serialization. [Session workflow](../../backend/src/usecases/meetups/meetup-session.usecases.ts) · [Participant resolver](../../backend/src/services/meetups/meetup-participant-resolver.ts) · [Context resolver](../../backend/src/services/users/context-starting-location-resolver.ts) · [Visibility policy](../../backend/src/services/users/location-privacy-policy.ts)

| Effective visibility | Another authorized session participant receives | Internal routing |
| --- | --- | --- |
| Exact | An allowed precise point, with the saved label and address omitted | A precise origin only with current consent and context access |
| Approximate | A stable 0.05-degree cell center and an approximate accuracy value | A precise origin only with current consent and context access |
| Hidden | No origin | A consented origin can be used privately, subject to existing saved-location and group restrictions |

The global policy applies when a group has no override. Existing location-specific restrictions can narrow either selection. Area labels come from matching catalog geography. The stable area cell prevents repeated reads from averaging random offsets. Caller-only travel estimates, route geometry and road expansion stay on their existing authorized paths. Find More reveals committed ranked recommendations ten at a time and requests continuation only after the current result set is visible. Ranking and fairness remain in the existing engine. [Authorization reference](../AUTHENTICATION_AND_AUTHORIZATION.md) · [Flutter search paging](../../flutter/lib/features/smart_meetup/presentation/providers/meetup_search_provider.dart)

The DB input-version triggers invalidate calculations, searches and departure reminders when relevant inputs change. The authenticated user room receives `personal_locations` with metadata only. Affected Meetup rooms receive versioned `READINESS_CHANGED` messages after commit. The socket layer checks access before delivery. The app clears stale origin markers and route previews before reloading the latest authorized inputs. [Realtime publisher](../../backend/src/realtime/data-changes.ts) · [Meetup delivery policy](../../backend/src/services/meetups/smart-meetup-realtime.service.ts) · [Flutter AppSync](../../flutter/lib/core/network/app_sync_provider.dart)

## Offline storage and synchronization

A private SQLite store keeps confirmed locations, default, transportation, privacy and supported pending work by API origin and signed-in UID. The public Discover database has its own storage. The app migrates existing saved-location snapshots and pending edits on use, excludes the new cache directory from Android and iOS backup, and clears account rows on logout. Storage protection relies on the operating system's private app storage and SQLite secure deletion. [SQLite cache](../../flutter/lib/core/cache/personal_location_cache.dart) · [Flutter architecture](../FLUTTER_ARCHITECTURE.md)

Supported offline adds and edits retain client operation IDs. Edits also retain a server base timestamp. Transportation and restrictive privacy drafts use compare-and-set on reconnect, with explicit pending status. Privacy broadening, changes to a saved location's sharing permissions and actions such as deletion require confirmation from the server. A pending restrictive change takes effect for local settings immediately, and other devices can retain the last confirmed server preference until reconciliation.

## Verification and release

The fresh PostgreSQL 18.7 and PostGIS 3.7.0 rehearsal applied all 15 migrations and loaded the repository reference data. A separate upgrade from the preceding schema preserved four synthetic saved locations and their existing selection, filled a missing default and grandfathered an existing account without a saved location. All 11 focused backend tests passed against the migrated database. They cover canonical route authorization and Swagger, ownership, concurrent default selection, group privacy inheritance, transportation conflict handling, contextual precedence, location projection and a live Socket.IO privacy update. The socket test checks that pending invitees cannot join, only the affected user receives the personal metadata event, and authorized peers get an updated version with the hidden marker removed on the next read. [Current-user API and realtime tests](../../backend/tests/cuser-location-settings.test.ts) · [Context and visibility tests](../../backend/tests/starting-location-overrides.test.ts)

Backend TypeScript checking passed. The read-only DB V2 startup guard accepted the migrated schema. Flutter completed 389 host tests with one skipped, and the analyzer reported 48 informational findings. The device-flavor Android debug build completed successfully. [Android APK](../../flutter/build/app/outputs/flutter-apk/app-device-debug.apk)

The broader backend host run reported 485 passed, 52 skipped and four failures, including the parent boundary suite and its three failing cases for signed media upload URLs, media reads and place reviews. Historical database-backed fixtures still reference standalone Quick Meetup and location-request routes absent from the active group-only API. The focused group and location suites provide the verification for the current settings flow. [API boundary tests](../../backend/tests/observability-contract.test.ts) · [Historical Meetup fixtures](../../backend/tests/smart-meetup.test.ts)

The screenshots come from Flutter host widget rendering with synthetic data. No supported mobile device was connected, so native map interactions, GPS behavior, mobile frame timing and iOS runtime acceptance remain open. The debug APK is a build artifact. Run the configured device workflow with staging settings for runtime acceptance.

- [My Locations](screenshots/locations-redesign/my-locations-dark.png)
- [Default picker](screenshots/locations-redesign/default-location-sheet-dark.png)
- [Location editor in initial setup, with MapLibre stubbed on the host](screenshots/locations-redesign/saved-location-editor-host-no-map.png)
- [Location Privacy](screenshots/locations-redesign/location-privacy-dark.png)
- [Group Info](screenshots/locations-redesign/group-info-location-privacy-dark.png)
- [Group privacy sheet](screenshots/locations-redesign/group-location-privacy-sheet-dark.png)

### Performance

The API benchmark alternated 20 warm, paired loopback reads for each case on PostgreSQL 18.7 and PostGIS 3.7.0, with two saved locations and synthetic Firebase authentication. HTTP wall time includes response consumption. Database time and statement count come from Prisma engine events. The aggregate includes account preferences that the two narrow saved-location routes omit.

| Read path | HTTP requests | Wall p50 | Wall p95 | Mean DB statements | Mean DB engine time |
| --- | ---: | ---: | ---: | ---: | ---: |
| Legacy saved locations and default in parallel | 2 | 10.90 ms | 23.41 ms | 6 | 0.45 ms |
| Legacy saved locations, default, privacy and transportation in parallel | 4 | 33.32 ms | 100.89 ms | 13 | 19.45 ms |
| Current-user aggregate | 1 | 21.64 ms | 64.86 ms | 7 | 9.70 ms |

The Flutter host test recorded one request for concurrent privacy and transportation consumers of the shared preferences endpoint. The Find More test recorded zero search commands while exposing already ranked pages. The schema guard initially logged a 10.50-second Prisma operation during parallel verification. A repeat with explicit connection timing recorded 94.90 ms to connect, 13.32 ms for the first guard query and 1.88 ms for the next query. Mobile frame time, widget rebuild counts, production response times and live Valhalla preparation and calculation times remain unmeasured. Run the API comparison by setting `YALLA_BENCHMARK_LOCATION_SETTINGS=1` and using the isolated test harness with [the current-user API tests](../../backend/tests/cuser-location-settings.test.ts).

The router excludes origins without the required consent and reports unavailable inputs when it cannot calculate. Estimated routing from a generalized origin remains open. The local rehearsals left production data and deployments untouched.

Production rollout requires separate approval. Rehearse the migration on restored disposable PostGIS, take the normal rollback backup, deploy the forward database change before starting the updated API, and verify the startup guard and both generations of REST clients. Stage two test accounts with different privacy choices and verify marker revocation while both clients are connected and after reconnect. Use the private routing sidecar to verify supported modes, routing consent and calculation timing. Verify English, Arabic, light and dark Android flows on the supported physical device and repeat platform-specific behavior on iOS. [Testing guide](../development/TESTING.md) · [Deployment runbook](../development/PRODUCTION_DEPLOYMENT.md)
