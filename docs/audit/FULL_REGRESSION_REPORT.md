# Yalla 5roga — Full Regression Test Report

**Date:** 2026-12-25  
**Infrastructure:** Isolated loopback PostgreSQL `18.7` / PostGIS `3.6.4` (`127.0.0.1:55433`), persistent isolated WSL2 Valhalla `3.9.3` (`127.0.0.1:8002`, verified healthy before and after run).  
**Test Integrity:** Zero assertions weakened, zero tests disabled, zero rate limits increased.

---

## 1. Backend Verification Summary

| Suite / Check | Target DB / Mode | Tests | Pass | Fail | Skip | Duration | Exit |
|---|---|---:|---:|---:|---:|---:|---:|
| `prisma validate` | `yalla_test_main` (29 migrations) | — | PASS | 0 | — | — | `0` |
| `pnpm typecheck` (`tsc --noEmit`) | Backend TS source | — | PASS | 0 | — | — | `0` |
| `pnpm audit:routes` | Express vs Swagger vs Flutter | 214 routes | 212 Swagger-doc'd | 0 | 2 dev helpers | — | `0` |
| Full backend suite (`tests/*.test.ts`) | `yalla_test_main` + live Valhalla `3.9.3` | **605** | **597** | **0** | **8** | `461.7 s` | `0` |
| `catalog-v2.database.test.ts` | `yalla_test_v2_catalog` | 1 | **1** | 0 | 0 | `8.0 s` | `0` |
| `rls-rehearsal.test.ts` | `yalla_test_rls` (`YALLA_RLS_FIXTURE=1`) | 1 | **1** | 0 | 0 | `1.2 s` | `0` |
| `reviewed-geography.test.ts` (incl. DB) | `yalla_test_geography` (`YALLA_RUN_GEOGRAPHY_DATABASE_TEST=1`) | 4 | **4** | 0 | 0 | `1.9 s` | `0` |
| `compact-history.database.test.ts` | `yalla_test_api_retention` (synthetic fixture) | 1 | **1** | 0 | 0 | ~`2.0 s` | `0` |
| `compact-delta.database.test.ts` | `yalla_test_api_retention` (synthetic fixture w/ `brand_markets`) | 1 | **1** | 0 | 0 | `0.4 s` | `0` |
| `place-contributions.database.test.ts` | `yalla_test_contributions` (synthetic fixture) | 1 | **1** | 0 | 0 | `4.1 s` | `0` |
| `nationwide-staging.database.test.ts` | `yalla_test_nationwide` (synthetic fixture: 1 run + 1,000 `place_sources`) | 1 | **1** | 0 | 0 | `1.9 s` | `0` |
| `flutter-social-v2-smoke.test.ts` | `yalla_test_flutter_smoke` (`RUN_FLUTTER_V2_SMOKE=1`) | 1 | **1** | 0 | 0 | `13.2 s` | `0` |

**Unexplained backend failures:** **`0`**  
**All 8 skipped tests inside `yalla_test_main`** were explicitly executed against their required dedicated isolated databases and **ALL 8/8 PASSED**.

*Includes updated `database-v2-startup.database.test.ts` verifying rejection when migration #29 (`20261225000000_require_saved_location_onboarding`) is missing/unfinished, plus `saved-locations.test.ts`, `routing-swagger.test.ts`, `valhalla.test.ts`, `location-onboarding-derivation.test.ts`, and `phone-normalization.test.ts`.*

---

## 2. Flutter Verification Summary

| Check | Command | Result | Exit |
|---|---|---|---:|
| Static analysis | `flutter analyze --no-pub --no-fatal-infos` | **0 errors, 0 warnings**, `55` pre-existing `info` hints (`175.8 s`) | `0` |
| Full test suite | `flutter test --no-pub --reporter compact` | **`519` passed, `3` opt-in skipped, `0` failed** (`186 s`) | `0` |

### Remaining Legitimate Opt-In Skipped Flutter Tests (3)
1. `flutter/test/core/network/monitoring_cloud_test.dart` (`OBS_CLOUD_SMOKE` — requires live cloud monitoring credentials).
2. `flutter/test/discover_viewport_benchmark_test.dart` (`!run` — opt-in performance benchmark).
3. `flutter/test/nearby_discovery_test.dart` (`NEARBY_FIXTURE` — requires external large catalog SQLite fixture).

*Verified count matches expected combined total (`516` previous + `3` newly added tests in `location_onboarding_gate_test.dart` = **`519` passed**). Includes mandatory onboarding gate, saved location editor, Outing Details redesign, notification settings / departure reminders, Egyptian phone normalization, offline/sync, and API contract compatibility tests.*

---

## 3. Infrastructure & Script Verification Summary

| Check | Result |
|---|---|
| `node --check` on `scripts/ops/r2-backup.mjs`, `deploy/db/r2-backup.mjs`, `scripts/release-metadata.mjs`, `scripts/build-production.mjs`, `scripts/flutter-android.mjs`, `scripts/container/*.{mjs,cjs}` | **PASS** |
| `bash -n` on `deploy/vps/control`, `deploy/vps/promote`, `deploy/vps/init.sh`, `deploy/vps/secure.sh`, `deploy/db/manage` | **PASS** |
| `docker compose -f deploy/compose.production.yaml -f deploy/compose.postgres.yaml --profile '*' config --quiet` (`linux/amd64` & `linux/arm64`) | **PASS** (`exit 0` both) |
| `deploy/vps/control` fail-closed tests (`rehearse-control-validation.sh`) | **14/14 PASS** |
| `r2-backup.mjs` mock S3/R2 verification (`verify-r2-backup.mjs`) | **PASS** |
| Official Prisma `yalla_migrator` migration + `pg_dump`/`pg_restore` drill | **PASS** |
| Live isolated Blue-Green rehearsal (`rehearse-blue-green-live.mts`) | **PASS** |

*Note: Zero emulators or physical devices were launched during testing.*
