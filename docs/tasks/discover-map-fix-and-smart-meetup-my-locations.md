# Task: Discover Map Fix & Smart Meetup My Locations Refactor (v1.0.8+10)

- **Branch**: `feature/discover-map-smart-meetup`
- **Base**: `origin/main` (`08218b02c25097e0d023169cd05656d05480cc7f`)
- **Worktree**: `D:\Work space\My projects\Yalla5roga\.discover-meetup-release`

## Objective
1. Fix missing places and cluster-count rendering on the Discover map (verified live on physical Samsung Galaxy A56 `RKGYA00YY1W`).
2. Refactor Smart Meetup to use each member's default **My Locations** (`saved_locations`) entry automatically as the single source of truth, eliminating separate Starting Location and consent-gate dependencies while strictly preserving group exclusions and per-location privacy modes.
3. Bump release version to `1.0.8+10`, merge to `main`, apply the additive SQL migration and deploy backend via Blue-Green on Oracle Cloud (`193.122.55.127`), build all 3 production split APKs, verify on physical device, and publish to GitHub Releases & Google Drive (in-place update).

## Changes

### Phase 1 — Discover Map (`flutter/`)
- `lib/features/discover/presentation/providers/discover_map_provider.dart`:
  - `restore()` restores camera position & bounds only (never stale persisted filters, search text, or region locks that silently hide places across the visible map).
  - `activate()` seeds initial bounds whenever `_visibleBounds == null` (no longer gated on `hasLocalCatalog`).
  - `update()` and `load()` (`_nearby` branch) clear `ratingRankingAvailable = null` so stale rating banners never persist after clearing the Rating filter.
  - `update()` clears `mapRegion = null` when `!value.hasGeography`.
  - `load()` frames the map camera onto off-viewport text-search results once per search epoch (`_maybeFrameSearchResults`).
  - `locate(recenter: true)` clears active `filters.geography` and `mapRegion` before recentering to the user's location.
  - `viewportChanged()` automatically clears a casual `mapRegion` geography filter when the user manually pans/zooms outside the region bounds.
  - `_savePreferences()` persists camera position and bounds only.
- `lib/features/discover/presentation/widgets/discover_filter_chips.dart`:
  - Pins active filter chips immediately after `All` so off-screen filters (e.g., `Location`, `Vibes`, `Brand`, `Distance`) are immediately visible and clearable.
- `lib/core/maps/yalla_map_clusters.dart`:
  - Scales cluster teardrop pin icon size and count label size/offset for Android high-DPI rendering (`spriteRatio > 1`) with a dark purple halo (`#4C1D95` / `#2E1065`) so cluster counts sit centered inside the pin face. Exact `spriteRatio == 1` values preserved.

### Phase 2 — Smart Meetup My Locations Single Source of Truth (`backend/` + `flutter/`)
- **Database Migration (additive, backward-compatible)**:
  - `backend/prisma/migrations/20261231000000_smart_meetup_default_location_routing/migration.sql`: updates `v2_routing_allowed(participant uuid)` via `CREATE OR REPLACE FUNCTION` to authorize routing from the member's My Locations entry (`default_starting_locations` -> `saved_locations`, recovering the earliest valid non-private saved location if default is missing/invalid) while strictly honoring `group_location_privacy_overrides.routing_usage_override`, `saved_locations.privacy_mode`, and `saved_location_group_permissions.privacy_mode`.
  - Registered in `requiredV2Migrations` in `backend/src/config/database.ts`.
- **Backend**:
  - `src/repositories/users/starting-location-override.repository.ts`: `defaults()` validates coordinates and recovers earliest valid non-private saved location (matching `v2_routing_allowed` SQL order; explicit private default still fails closed).
  - `src/repositories/users/saved-location.repository.ts`: `getDefault()` and `listWithDefault()` share the same valid-coordinate recovery logic.
  - `src/repositories/users/location-privacy.repository.ts`: `getStartingPoint(tx, userId, groupId?)` aligns with explicit-default + non-private recovery and checks per-group `private` permissions.
  - `src/services/users/context-starting-location-resolver.ts`: for `context.kind === "meetup"`, automatically resolves every non-excluded member's My Locations default without requiring `hasValidConsent` or `starting_location_overrides`, while keeping `context.kind === "outing"` intact and strictly enforcing `GROUP_EXCLUDED` / `private` / `HIDDEN` / `APPROXIMATE` / `EXACT`.
  - `src/services/meetups/location-request-authorization.policy.ts`: `canRequestLocation()` only allows requests when `status === "STARTING_LOCATION_REQUIRED"`.
  - `src/services/users/location-usage-authorization.service.ts`: removes separate `CONSENT_REQUIRED` gate and passes `groupId` to `getStartingPoint`.
  - `src/realtime/data-changes.ts`: `publishMeetupLocationChange()` also matches active group meetup sessions via `group_members_via_group_id` so every active group session receives `READINESS_CHANGED` on My Locations updates.
- **Flutter**:
  - `lib/features/smart_meetup/presentation/pages/smart_meetup_map_page.dart`: removes `StartingLocationRepository` dependency; reads and listens to `SavedLocationsProvider` directly for the current user's default My Locations point and refreshes on return from `MyLocationsPage`.
  - `lib/features/smart_meetup/presentation/providers/meetup_map_state.dart`: `updateOrigins()` accepts `LatLng? ownDefault` directly instead of `StartingLocationRepository`.
  - `lib/features/notifications/presentation/navigation/push_notification_navigator.dart` & `lib/features/notifications/presentation/pages/location_request_setup_page.dart`: route `NotificationDestination.meetupStartingLocation` directly to `MyLocationsPage` instead of `StartingLocationEditor`.

### Release Metadata
- Bumped `flutter/pubspec.yaml` to `1.0.8+10`.
- Updated `README.md` Android download links to `v1.0.8` (preserving existing Google Drive file IDs).
- Updated `docs/MAP_DISCOVERY.md`.

## API & Database Impact
- **Schema DDL**: None. Only `CREATE OR REPLACE FUNCTION v2_routing_allowed(uuid)`.
- **Backward Compatibility**: 100% compatible with previous backend image (`b50b44aa`) during rollback.
- **OpenAPI / REST Contracts**: Preserved unchanged; no endpoints removed or renamed.
