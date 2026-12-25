# Yalla 5roga — Release Readiness Report

**Date:** 2026-12-25  
**Final Decision (Direct Production Cutover):** **`HOLD`** *(pending authorized commit, image build, VPS tooling install, physical-device QA, and Firebase Google Sign-In toggle decision)*  
**Automated Verification Gate:** **`GO`** *(100% of backend, opt-in DB, Flutter, migration, backup, cross-version, and Blue-Green rehearsal checks passed with zero unexplained failures)*

---

## 1. Gate Summary

| Gate | Status | Evidence |
|---|---|---|
| Multi-arch self-hosted deployment modernization (`amd64` + `arm64`) | **PASS** | [DEPLOYMENT_MODERNIZATION_REPORT.md](DEPLOYMENT_MODERNIZATION_REPORT.md) |
| Legacy Neon production assumptions removed | **PASS** | `control`, `manage`, Compose overlays, templates, CI workflows hardened; live `/etc/yalla5roga/production.env` untouched with retirement plan documented |
| Fail-closed `deploy/vps/control` validation (14 checks) | **PASS** | `14/14` passed in WSL2 (incl. shell injection non-execution, arch mismatch, Neon rejection) |
| Official Prisma `yalla_migrator` migration rehearsal | **PASS** | [DATABASE_MIGRATION_RUNBOOK.md](DATABASE_MIGRATION_RUNBOOK.md) (`2,878 ms`, checksum exact match, `0` mismatches, `yalla_app` trigger verified, `yalla_migrator` dropped) |
| Backup & restore verification (`r2-backup.mjs` + `pg_dump`/`pg_restore`) | **PASS** | [BACKUP_RESTORE_VERIFICATION.md](BACKUP_RESTORE_VERIFICATION.md) |
| Full backend regression (`tests/*.test.ts` + live Valhalla + 8 DB suites) | **PASS** | [FULL_REGRESSION_REPORT.md](FULL_REGRESSION_REPORT.md) (`597 pass / 0 fail / 8 skipped` main + `8/8` dedicated DB suites PASS incl. `flutter-social-v2-smoke`) |
| Full Flutter regression (`analyze` + `test`) | **PASS** | `0 errors / 0 warnings / 55 info`; `519 pass / 3 opt-in skipped / 0 fail` |
| Cross-version compatibility (all 6 combinations) | **PASS** | [CROSS_VERSION_COMPATIBILITY.md](CROSS_VERSION_COMPATIBILITY.md) |
| Isolated Blue-Green rehearsal & rollback | **PASS** | [BLUE_GREEN_REHEARSAL_REPORT.md](BLUE_GREEN_REHEARSAL_REPORT.md) (`0` HTTP errors, `90 ms` WS reconnect, `0` lost/dup durable msgs, `154 ms` worker handoff, `1,172 ms` auto-rollback, `6 ms` manual rollback) |
| Clean committed release revision | **BLOCKER** | Working tree currently dirty (`dirtyWorkingTree: true`); requires user authorization to commit clean release branch (exclude `release-metadata/`) |
| Built & verified `linux/amd64` `backend` + `migration` images | **BLOCKER** | Not yet built/transferred to VPS (`docker` Desktop daemon not running on workstation) |
| Updated `control` + `manage` installed on VPS | **BLOCKER** | Live VPS still runs old ARM64/Neon-hardcoded `control` (not mutated during read-only audit) |
| Physical-device QA checklist | **BLOCKER** | Not executed (emulators/devices strictly disallowed during this phase) |
| Firebase Google Sign-In toggle | **DECISION NEEDED** | Reported Disabled in Firebase Console ([PRODUCTION_READINESS_20261225.md](PRODUCTION_READINESS_20261225.md#1-executive-summary)); enable if Google login is required for launch |
| Post-trial OCI hosting decision (`Jan 19, 2027`) | **FOLLOW-UP** | `VM.Standard.E5.Flex` is Free Trial only; decide PAYG vs Always Free `VM.Standard.A1.Flex` (`linux/arm64`) migration before expiry |

---

## 2. Security & Integrity Findings

1. **No secrets recovered in `r2-backup.mjs`:** Verified clean (`0` embedded credentials, tokens, or bucket names).
2. **Safe env parsing in `deploy/vps/control`:** Replaced unquoted `grep` assumptions with non-executing Python `env_get()` parser; verified shell injection payloads are never executed.
3. **Zero runtime DDL / TCP superuser:** Official Prisma migrations run via ephemeral `yalla_migrator` (`IN ROLE yalla_owner`, 15-min UTC literal expiry, temporary HBA line, `trap`-guaranteed cleanup).
4. **No silent Neon fallback:** `deploy/vps/control` rejects `.neon.tech` and `-pooler`; `deploy/db/manage rollback` disabled Neon fallback (`exit 64`).
5. **Minor future hardening:** Add `requestChecksumCalculation: "WHEN_REQUIRED"` to `r2-backup.mjs` for broader S3 proxy compatibility; resolve `APP_CHECK_MODE=monitor` → enforcement after registering Play Integrity.

---

## 3. Production Resource Headroom (Live VPS Verified)

- **Host:** `VM.Standard.E5.Flex`, `linux/amd64`, **4 vCPUs**, **`11 GiB` RAM** (`8.8 GiB` available), **`96 GiB` disk** (`85 GiB` free).
- **Steady-state caps:** `postgres` (`3 GiB` / `1.25` CPU) + `valhalla` (`3 GiB` / `1.85` CPU) + 1 API slot (`1.5 GiB` / `0.85` CPU) = `7.5 GiB` max.
- **Blue-Green overlap caps:** +1 API slot (`1.5 GiB` / `0.85` CPU) = `9.0 GiB` max (real measured RSS ~`2.2 GiB` total across running containers). DB connections during overlap: ~`12–14` / `yalla_app` limit `24` / PG `max_connections=40`.

---

## 4. Authorized Production Rollout Sequence (STOP — Awaiting Explicit Approval)

1. Review and commit clean release candidate changes (separating/excluding `release-metadata/` and confirming zero secrets).
2. Build `linux/amd64` `yalla5roga-backend:production-amd64` and `yalla5roga-migration:production-amd64` (with `--manifest`) and transfer checksummed archives to VPS. Leave `valhalla` and `postgres` images untouched.
3. Install updated `/opt/yalla5roga/deploy/*` (including `control`, `manage`, `r2-backup.mjs`, `compose.*.yaml`) and symlink `/opt/yalla5roga/control` → `/opt/yalla5roga/deploy/vps/control`. Verify `sudo yalla5roga-status` passes read-only.
4. Run `sudo systemctl start yalla-backup.service` and confirm fresh encrypted R2 backup + SHA-256.
5. Run `sudo -E bash /opt/yalla5roga/deploy/db/manage migrate-status`, then `migrate-deploy` to apply migration #29 (`20261225000000_require_saved_location_onboarding`). Verify `29`, `0` mismatches, `0` leftover `yalla_migrator` roles.
6. Tag current `2b60d50` backend image as `yalla5roga-backend:recover` and `yalla5roga-backend:recover-amd64`, load new `linux/amd64` backend image, run `sudo yalla5roga-update backend local`.
7. Confirm Blue-Green cutover: Nginx switches to `backend-green` (`:3001`), `valhalla` & `postgres` container IDs unchanged, `/tmp/worker-owner` populated on green, `/srv/yalla5roga/releases` updated.
8. Verify HTTPS ingress, Socket.IO reconnect, `/api/users/cuser` & `/api/users/cuser/locations` onboarding derivation, and retain `:recover` tags for instant rollback (`sudo yalla5roga-rollback backend recover`).
9. Build signed production APK (`node scripts/flutter-android.mjs production apk` emits `release-metadata-production.json`), execute physical-device QA checklist (Android back navigation, push/deep links during mandatory onboarding, multi-device Socket.IO lock, offline airplane mode, EN/AR RTL dark/light), and distribute.
10. After 30 days of clean operation, execute the safe retirement plan for `/etc/yalla5roga/production.env` in [DEPLOYMENT_MODERNIZATION_REPORT.md](DEPLOYMENT_MODERNIZATION_REPORT.md#5-safe-retirement-plan-for-obsolete-vps-configuration).
