# Startup, API, Prisma and local-sync optimization — 7 December 2026

## Scope and evidence limits

This pass covered the authenticated startup path, the Home feed requests, the
Prisma reads behind startup/Home endpoints, draft persistence, and the FCM token
lifecycle. It did not change API contracts, UI behavior, the database schema, or
production data.

Evidence is source inspection at commit `8ca6a8e` plus the working-tree changes
listed below. No authorized Neon session or physical device was available, so
no request timings, query plans, or device measurements were produced. Runtime
latency claims are deliberately absent; the counts in this report are derived
from the call graph and are labeled accordingly.

The working tree also contained unrelated in-progress saved-location privacy
edits. They were left untouched; see [Verification](#verification).

## Startup request trace

For a restored, online account the startup path is:

1. `AppDependencies.create` starts one catalog version check and restores the
   cached session.
2. `AppSyncProvider.start` previews local snapshots, then `_recoverData` runs
   account synchronization, notification-action recovery, saved-location
   recovery, draft reconciliation, and the socket handshake.
3. `_sync('initial_load')` loads notifications, groups, and outings in parallel.
   Outings in `voting` state are hydrated with one voting-state read and one
   attendance read each.
4. `MainShell._loadShell` loads saved outings.
5. `HomeNearbySection` loads recommendations, category definitions, saved
   places, and (when location is available) nearby recommendations.

The only sequential duplicate found on this path was the drafts list.

## Before and after

| Item | Before | After | Basis |
| --- | --- | --- | --- |
| Drafts list at startup | 2 × `GET /api/outings/drafts`: `AppSyncProvider._reconcile` then `MainShell._loadShell` | 1 × `GET /api/outings/drafts` from `AppSyncProvider`; the shell loads bookmarks only | Source trace; unit test asserts the shell load skips drafts |
| Saved outings at startup | 1 × `GET /api/outings/saved` | 1 × `GET /api/outings/saved` | Unchanged |
| Notification inbox | 1 endpoint; page query then summary query sequentially | 1 endpoint; page and summary queries run concurrently | Source; query count unchanged at 2 |
| FCM provider token reads during startup | Up to 3 concurrent `FcmProvider.refreshToken` call sites (auth restore, AppSync foreground callback, push bootstrap) | 1 in-flight refresh shared by those callers | Source; Firebase `getToken()` is cached, so this removes platform-channel and rebuild churn rather than token minting |
| Draft local persistence for server-row reconciliation | One full-list JSON rewrite for every server draft, plus one per removal | At most one batched upsert write and one batched removal write after the pending-write loop | Source |
| Catalog version check | 1, coalesced | 1, coalesced | Unchanged |
| Groups / outings lists | 1 each | 1 each | Unchanged |
| Voting-outing hydration | 2 requests per voting outing | 2 requests per voting outing | Unchanged; already limited to open votes and bounded concurrency |

## Implemented changes

### 1. Removed the duplicate startup drafts read

`SavedOutingsProvider.load` now accepts `includeDrafts` (default `true`).
`MainShell` passes `false` because `AppSyncProvider` has already reconciled
drafts during startup. Opening the saved screen still calls `load()` with the
default, so drafts are refreshed when the user actually opens that screen.

- `flutter/lib/features/outings/presentation/providers/saved_outings_provider.dart`
- `flutter/lib/features/shell/presentation/pages/main_shell.dart`
- `flutter/test/saved_outings_provider_test.dart` (new)

### 2. Batched draft writes to local storage

`SavedOutingsLocalDataSource` gained `saveDrafts` and `removeDrafts`.
`SavedOutingsRepositoryImpl._syncDrafts` now builds the merged server state in
memory and persists it with at most two writes after the pending-write loop,
instead of rewriting the complete SharedPreferences JSON list once per server
row. The stale-id lookup also uses a map instead of a linear scan per row, and
drafts committed by the sync stay at the front of the saved list.

- `flutter/lib/features/outings/data/datasources/saved_outings_local_datasource.dart`
- `flutter/lib/features/outings/data/repositories/saved_outings_repository_impl.dart`

### 3. Coalesced FCM refresh work

`FcmProvider.refreshToken` is single-flight and only notifies listeners when the
token value actually changes. Concurrent startup callers now share one platform
read and one registration attempt. The repository already deduplicated
registration by `uid|token|language`; this change removes the remaining
duplicate platform calls and provider rebuilds. Forced Firebase ID-token
refreshes remain confined to explicit authentication flows, not ordinary
startup.

- `flutter/lib/features/notifications/presentation/providers/fcm_provider.dart`

### 4. Parallelized the notification page and summary reads

The inbox endpoint returned a page and an unread/preferences summary in two
sequential Prisma calls. They are independent, so the controller now awaits
them with `Promise.all`. The response contract and query count are unchanged;
the endpoint no longer serializes two Neon round trips.

- `backend/src/controllers/notifications/notification.controller.ts`

## Prisma audit findings

The inspected startup/Home reads are already batch-oriented:

- Outings: one `findMany` with `outingRelations` for the current user.
- Drafts: one `findMany` with `draftRelations` for the current user.
- Saved outings: one `findMany` with the outing relation selected inline.
- Saved places: one `saved_places` read plus one batched catalog lookup by IDs.
- Groups: one `groups.findMany` plus one batched raw activity query for all
  returned group IDs.
- Notifications: one keyset page query plus one summary query, now concurrent.
- Users: profile/list lookups select in batch; no per-user query loop.

No new N+1 was found in these paths. Two existing limits remain, but changing
them requires an API contract and client work rather than a safe local edit:

- Outing, group, saved-outing, and draft lists are unbounded. They are cheap on
  an empty database but will grow with account history.
- Saved places still performs two sequential queries because the catalog
  projection (rating statistics, media, category groups) depends on the saved
  place IDs.

### API payload audit

Response projections were checked for unnecessary columns; no safe payload
reduction was identified:

- Outing lists select the compatibility projection (identity, schedule,
  destination, status, ballot summary) plus one resolved cover image. Round
  state is joined but only the deadline/closure fields are exposed. Full media
  rows and user profiles are not returned.
- Saved outings select the display fields (title, occasion, name, area,
  coordinates) plus one cover image; the full outing row is not returned.
- Drafts return guest IDs and at most five selected places, each with display
  fields and one image; they do not return raw place or media rows.
- Groups return group columns, member count, one image, and the caller's role;
  no member list is embedded in the list response.
- Notifications use a keyset page (default 20) and return the stored row plus
  derived `is_read` and `image_url`; the `data` JSON is the navigation payload.
- Saved places embed the catalog projection, which is the intended display
  contract; the two-query dependency is a database round-trip issue, not
  response bloat.

The actionable payload risk is therefore list growth, not per-row
over-fetching. Pagination would change response envelopes and every client
adapter, so it is left as a reviewed follow-up.

The connection configuration was not changed. The existing direct-host,
`connection_limit=5` setup is intentional; the earlier
[Prisma and Neon audit](PRISMA_NEON_PERFORMANCE_2026-12-05.md) found transport
and compute latency dominated trivial queries, so pool or index changes without
a reachable benchmark would be speculative.

## Verification

| Check | Result |
| --- | --- |
| `flutter test test/saved_outings_provider_test.dart test/app_sync_provider_test.dart test/outings_hydrate_optimization_test.dart` | 18 tests passed |
| Targeted `flutter analyze` on the six changed Dart files | No errors; 2 pre-existing infos in `fcm_provider.dart` (`prefer_initializing_formals`, `curly_braces_in_flow_control_structures`) |
| Full `flutter analyze --no-fatal-infos` (final run) | No errors or warnings; 44 infos, including the 2 pre-existing `fcm_provider.dart` infos |
| `pnpm typecheck` (backend, final run) | Clean |
| Backend database tests | Not run; they require an authorized disposable PostGIS database |
| Device/startup timing | Not run; no physical device session was authorized |

The full-project checks were run twice. During the first run the concurrent
saved-location work was mid-edit and produced unrelated analyzer and typecheck
errors (`_transportationExpanded`, missing `savedLocationPrivacy*` getters, and
`saved-location.repository.ts` type mismatches). After that work settled, both
full-project checks passed; none of the earlier errors were in this task's
files.

## Remaining opportunities

1. Measure the startup path with `RequestDiagnostics` on the Galaxy A56 and
   compare the drafts count before/after. This is the missing runtime proof for
   the static request-count change.
2. Measure `GET /api/notifications` latency before/after the parallel queries on
   a reachable Neon target.
3. If list payloads become a problem, add pagination to outings/groups/saved
   lists in one reviewed API change and update the Flutter adapters together.
4. If voting-outing hydration dominates startup, consider one authorized batch
   endpoint for voting state and attendance. That is a contract change and was
   not attempted here.

## Documentation updates

- Added this report.
- Added it to the [audit evidence index](README.md).
- No Mermaid diagrams changed; no API contract, schema, or product behavior
  changed.
