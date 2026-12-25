# Yalla 5roga — Release Delta Report (`2b60d50` → Release Candidate)

**Date:** 2026-12-25  
**Currently Deployed VPS Revision:** `2b60d50` (`linux/amd64`, built `2026-12-25T01:58:25Z`, 28 applied migrations)  
**Release Candidate Base Commit:** `a7c83dc40bf90edcce9e9517a3707e8977ef8d97` (`dirtyWorkingTree: true` — uncommitted feature & audit changes listed below)

---

## 1. Release Metadata Fingerprints (`scripts/release-metadata.mjs`)

| Field | Backend RC | Flutter RC |
|---|---|---|
| `gitCommitSha` | `a7c83dc40bf90edcce9e9517a3707e8977ef8d97` | `a7c83dc40bf90edcce9e9517a3707e8977ef8d97` |
| `dirtyWorkingTree` | `true` (must commit before final build) | `true` (must commit before final build) |
| `sourceTreeFingerprint` | `b176026409b25d8c495e2652ddf0279d9b60eaa9bda9bc09123da560b48d8135` | `9971fcb047d1d6407ba9bdc440776893d28239c110e11c08e0cba9de139903e1` |
| `appVersion` | `1.0.0` | `1.0.0+1` |
| `targetArchitecture` | `linux/amd64` *(also supports `linux/arm64`)* | `armeabi-v7a`, `arm64-v8a`, `x86_64` |
| `requiredDatabaseMigration` | `20261225000000_require_saved_location_onboarding` | `20261225000000_require_saved_location_onboarding` |
| Migration SHA-256 | `4855cc17b0574b5f11a9df387f8bffc58405351a40228cc5933568efcc72eea0` | — |
| `previousCompatibleRelease` | `2b60d50` | `2b60d50` |

---

## 2. Commits Between Live VPS (`2b60d50`) and `HEAD` (`a7c83dc`)

- `c3e0e25` — AMD64 Dockerfile/slim-runtime support, Flutter timing summaries, readiness report
- `8d00ea8` — Hardened `.gitignore`, CI secret scanning, pre-commit checks
- `5225272` — Egyptian `01x`/`1x` phone number normalization across backend and Flutter
- `a7c83dc` — Flutter legacy auth token clearing, local datetime formatting, mobile QA layout polish

**Committed diff stats (`2b60d50..HEAD`):**
- `backend/`: 18 files changed, +353 / -26 lines
- `flutter/`: 27 files changed, +927 / -848 lines

## 3. Uncommitted Working-Tree Changes (Above `a7c83dc`)

- `backend/` (9 modified + migration #29 + 1 new unit test, +51 / -8 lines):
  - Mandatory saved location onboarding derivation (`user.datasource.ts`, `location-privacy.usecases.ts`, `saved-location.datasource.ts`, `swagger.ts`)
  - Migration #29 (`20261225000000_require_saved_location_onboarding/migration.sql`)
  - Required migration guard #29 (`backend/src/config/database.ts`, `backend/tests/database-v2-startup.database.test.ts`)
  - Updated/new tests (`saved-locations.test.ts`, `cuser-location-settings.test.ts`, `group-membership.database.test.ts`, `location-onboarding-derivation.test.ts`)
- `flutter/` (26 modified/deleted + 5 new files, +1,660 / -1,497 lines):
  - Mandatory saved location gate & last-location deletion enforcement (`saved_locations_provider.dart`, `location_onboarding_gate.dart`, `app_dependencies.dart`, `auth_provider.dart`, `location_privacy_provider.dart`, `add_edit_location_page.dart`, `saved_locations_design.dart`, `l10n.dart`)
  - Outing Details UI/UX redesign (`event_page.dart`, `outing_info_*`, `outing_chat_bar.dart`, `outing_participants_row.dart`, `route_preview/*`, `DESIGN.md`)
  - Departure reminder consolidation exclusively into Notification Settings (removed `departure_reminder_card.dart` & `StartingLocationEditor` from `EventPage`)
  - New/updated tests (`location_onboarding_gate_test.dart`, `saved_location_editor_test.dart`, `outing_details_and_departure_reminders_test.dart`, `outing_details_redesign_test.dart`)
- Deployment & Release Tooling:
  - `scripts/release-metadata.mjs`, `scripts/ops/r2-backup.mjs`, `scripts/build-production.mjs`, `scripts/flutter-android.mjs`
  - `.github/workflows/production-backend.yml`, `.github/workflows/production-valhalla.yml`
  - `.gitignore`d `deploy/` runtime files: `compose.production.yaml`, `compose.postgres.yaml`, `vps/control`, `vps/production.env.example`, `db/manage`, `db/database.conf.example`, `db/r2-backup.mjs`
  - Docs & audit reports: `VPS_DEPLOYMENT.md`, `docs/development/PRODUCTION_DEPLOYMENT.md`, `docs/API_CONTRACTS.md`, `docs/PRODUCT_SCENARIOS.md`, and 8 `docs/audit/*.md` reports.

---

## 4. Service Rebuild / Redeploy Matrix

| Component | Rebuild Required? | Redeploy Required? | Rationale |
|---|---|---|---|
| `backend` (`yalla5roga-backend:production-amd64`) | **YES** | **YES (Blue-Green)** | Live container (`2b60d50`) lacks phone normalization, saved location onboarding enforcement, and migration #29 guard. |
| `migration` (`yalla5roga-migration:production-amd64`) | **YES (new build)** | Run once via `manage migrate-deploy` | Official Prisma CLI runner for migration #29 via ephemeral `yalla_migrator` role. |
| `postgres` (`yalla5roga-postgis:18.7-3.6.4-amd64`) | **NO** | **NO** | Already PG `18.7` / PostGIS `3.6.4` on `amd64`; only receives additive migration #29. |
| `valhalla` (`yalla5roga-valhalla:production-amd64`) | **NO** | **NO** | Already `3.9.3` on `amd64` with verified 5/5 `egypt.sha256` graph; zero changes since `2b60d50`. |
| Host `nginx` | **NO** | Automatic reload only | Already configured for atomic `yalla-upstream.inc` switching and `127.0.0.1:3080` probing. |
| Flutter Android APK | **YES** | Distribute after backend cutover | Contains mandatory location gate, Outing Details redesign, departure reminders consolidation, phone normalization, and QA fixes. |
