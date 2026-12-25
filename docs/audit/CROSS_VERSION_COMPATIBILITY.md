# Yalla 5roga — Cross-Version Compatibility Report

**Date:** 2026-12-25  
**Old Release:** `2b60d50` (currently running on production VPS, 28 applied migrations)  
**New Release Candidate (RC):** `a7c83dc` + uncommitted Mandatory Saved Locations, Outing Details redesign, Departure Reminders consolidation, and Deployment Modernization (29 migrations)

---

## 1. Compatibility Matrix (All 6 Verified Combinations)

| # | Combination | Status | Verified Evidence |
|---|---|---|---|
| **1** | **Old Flutter + old backend (`2b60d50`) + old schema (28)** | **COMPATIBLE (baseline)** | Currently running production stack on VPS (`up 17h`, healthy, 28 applied migrations). |
| **2** | **Old Flutter + old backend (`2b60d50`) + migrated schema (29)** | **COMPATIBLE** | Migration #29 (`20261225000000_require_saved_location_onboarding`) is expand-only (backfill + `AFTER DELETE` trigger). All 28 entries in old backend's `requiredV2Migrations` remain satisfied on the 29-migration schema. |
| **3** | **Old Flutter + new backend (RC) + migrated schema (29)** | **COMPATIBLE *(intentional derivation shift)*** | JSON shape and field types are unchanged (`location_onboarding_completed` / `locationOnboardingCompleted`). Existing users with 0 saved locations now receive `false` (authoritative backend derivation); old clients that honor that flag redirect them to location setup. |
| **4** | **New Flutter + old backend (`2b60d50`)** | **COMPATIBLE** | New `LocationOnboardingGate` reads unchanged `GET /api/users/cuser/locations`. New Flutter normalizes Egyptian `01x`/`1x` numbers to E.164 (`+201xxxxxxxxx`, length `13`), matching old backend validator regex `^\+?[0-9]+$` with `max(13)`. *(Old backend alone rejects raw 10/11-digit Egyptian inputs until backend RC is deployed.)* |
| **5** | **New Flutter + new backend (RC) + migrated schema (29)** | **COMPATIBLE (target release)** | Verified end-to-end across full backend suite (`597 pass, 0 fail`), all 8 opt-in DB suites (incl. `flutter-social-v2-smoke`), and full Flutter suite (`519 pass, 0 fail`). |
| **6** | **Old backend (`2b60d50`) restored after new backend on migrated schema (29)** | **COMPATIBLE (safe rollback)** | Old backend `requiredV2Migrations` (28) passes on 29-migration schema. Verified via `rehearse-cross-version.mts`: simulating old `SavedLocationDataSource.delete()` (no `UPDATE users`) fires PostgreSQL trigger `sync_location_onboarding_on_delete` and resets `location_onboarding_completed = false` automatically. |

---

## 2. Key Behavioral & Contract Notes

### 2.1 Mandatory Saved Locations
- **Backend contract:** `location_onboarding_completed` (`GET /api/users/cuser`) and `locationOnboardingCompleted` (`GET /api/users/cuser/location-preferences`) remain booleans with identical JSON keys. Their values are now derived from actual saved locations count / default saved location.
- **Database trigger safety:** Even if the backend rolls back to `2b60d50`, deleting a user's last saved location resets `users.location_onboarding_completed = false` via `sync_location_onboarding_on_delete`.
- **Safe rollout order:** Apply migration #29 **before** cutting over the backend, then distribute the updated Flutter APK after backend cutover.

### 2.2 Egyptian Phone Normalization (`5225272`)
All verified sample inputs normalize identically to E.164 on both new Flutter and new backend:

| Input | Normalized Output | Length |
|---|---|---:|
| `01012345678` | `+201012345678` | 13 |
| `1012345678` | `+201012345678` | 13 |
| `01123456789` | `+201123456789` | 13 |
| `01234567890` | `+201234567890` | 13 |
| `01555555555` | `+201555555555` | 13 |
| `+201012345678` | `+201012345678` | 13 |

### 2.3 Departure Reminders & Starting Point
- Removed from Flutter `EventPage` (consolidated exclusively into `NotificationSettingsPage`).
- Backend departure reminder & starting location endpoints remain intact (zero breaking API removals for older installed clients).
