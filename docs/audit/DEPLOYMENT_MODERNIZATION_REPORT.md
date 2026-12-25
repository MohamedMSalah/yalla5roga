# Yalla 5roga — Production Deployment Modernization Report

**Date:** 2026-12-25  
**Mode:** Local modernization & isolated rehearsal only (zero production mutations, zero commits/pushes)  
**Authoritative Baseline:** Live production VPS (`VM.Standard.E5.Flex`, `linux/amd64`, 4 vCPUs, ~11 GiB RAM, Ubuntu 24.04, self-hosted PostgreSQL `18.7` + PostGIS `3.6.4`, Valhalla `3.9.3`, host Nginx, `rev=2b60d50`).

---

## 1. Executive Summary

The existing deployment stack (`deploy/vps/control`, `deploy/db/manage`, `deploy/compose.production.yaml`, `deploy/compose.postgres.yaml`, `scripts/build-production.mjs`, and `.github/workflows/production-*.yml`) was **reused and modernized** — no competing deployment system was introduced. Both `linux/amd64` (current Frankfurt production) and `linux/arm64` (future Oracle Always Free migration target) are now first-class supported architectures, and all legacy Neon production assumptions were removed from active deployment, rollback, and CI tooling.

---

## 2. Legacy Infrastructure Assumptions Removed

| File | Previous Assumption | Modernized State |
|---|---|---|
| `deploy/vps/control` | Single-file `compose.production.yaml`, hardcoded `linux/arm64`, `EXPECTED_DATABASE_HOST=*.neon.tech$`, hardcoded `https://api.yalla5roga.com`, unquoted `grep -qx`, `/etc/yalla5roga/production.env`, `/srv/yalla5roga/worker.lock` | Always merges `compose.production.yaml` + `compose.postgres.yaml`; allowlisted non-executing `env_get()` parser supporting quoted values; dynamic `detect_arch()` (`linux/amd64` or `linux/arm64`) with fail-closed arch verification; rejects `.neon.tech` and `-pooler` hosts unconditionally; validates `API_BASE_URL` against Nginx `server_name` or `YALLA_EXPECTED_API_BASE_URL`; verifies internal Docker networks and shared `worker.lock` inode; disables automatic in-place replacement (requires explicit `replace --allow-downtime`); adds candidate HTTP smoke checks, 5s post-switch monitor loop, and structured release log. |
| `deploy/compose.production.yaml` | `platform: ${YALLA_PLATFORM:-linux/arm64}`, `YALLA_NEON_IDLE: "1"`, fixed `:production` image tags | Dynamic `platform: ${YALLA_PLATFORM:-}`, `YALLA_NEON_IDLE: "0"`, parameterized `${YALLA_BACKEND_IMAGE}` / `${YALLA_VALHALLA_IMAGE}` tags. |
| `deploy/compose.postgres.yaml` | `-arm64` and `linux/arm64` defaults | Strict required image vars (`${YALLA_PG_IMAGE:?}`, `${YALLA_BACKEND_IMAGE:?}`, `${YALLA_VALHALLA_IMAGE:?}`), dynamic `platform: ${YALLA_PG_PLATFORM:-}`, identical TLS cert, internal DB network, and shared `worker.lock` inode for both `backend-blue` and `backend-green`. |
| `deploy/db/manage` | Hardcoded `-arm64` defaults, `backup` mounted legacy `/etc/yalla5roga/production.env`, `rollback` launched standalone `compose.production.yaml` (reconnecting to **Neon**!), `>= 28` migration floor | Dynamic `detect_arch()`, `backup` mounts `${YALLA_STATE}/backend.env` and `r2-backup.mjs`, Neon rollback removed and disabled (`exit 64`), added `migrate-status` / `migrate-deploy` using ephemeral `yalla_migrator` role (`IN ROLE yalla_owner`, fixed UTC timestamp literal for `VALID UNTIL`, temporary HBA entry with `trap` cleanup), migration floor raised to `>= 29`. |
| `deploy/vps/production.env.example` & `deploy/db/database.conf.example` | Neon direct URL instructions and hardcoded `api.yalla5roga.com` | Self-hosted `postgres:5432` TLS configuration, `EXPECTED_DATABASE_HOST=postgres`, multi-arch `database.conf.example` fields, `R2_BACKUP_PREFIX` / `R2_RETENTION_DAYS`. |
| `scripts/build-production.mjs` | Hardcoded `--platform linux/arm64`, `backend`/`valhalla` only, minimal labels | Supports `backend`, `valhalla`, `postgres`, and `migration` targets; `--platform linux/amd64|linux/arm64` (defaults to native host arch); tags arch-specific + `:production` tags; embeds OCI & `io.yalla5roga.*` labels (`revision`, `version`, `created`, `arch`, `source_tree_sha256`, `dirty`, `required_migration`, `previous_release`); optional JSON build manifest (`--manifest`). |
| `.github/workflows/production-backend.yml` & `production-valhalla.yml` | ARM64-only runners (`ubuntu-24.04-arm`), hardcoded `aarch64` checks | Multi-arch `arch` choice input (`amd64` / `arm64`), native runner selection (`ubuntu-24.04` / `ubuntu-24.04-arm`), arch-specific tags, Compose overlay & bash validation when `deploy/` is present. |
| `scripts/flutter-android.mjs` | No release metadata sidecar | Emits `flutter/build/app/outputs/flutter-apk/release-metadata-<mode>.json` with SHA-256 checksums, Git SHA, dirty flag, source fingerprint, app version, and required DB migration. |
| `backend/src/config/database.ts` | `requiredV2Migrations` listed 28 migrations | Added `20261225000000_require_saved_location_onboarding` (29 required migrations); verified by updated `backend/tests/database-v2-startup.database.test.ts`. |

*Note: Files under `/deploy/` remain `.gitignore`d per commit `6afd531`. Version-controlled operational copies live in `scripts/ops/r2-backup.mjs`, `scripts/release-metadata.mjs`, `scripts/build-production.mjs`, and `scripts/flutter-android.mjs`.*

---

## 3. Verification of Hardened `deploy/vps/control`

All **14 fail-closed tests** executed in WSL2 Ubuntu passed (`rehearse-control-validation.sh`):
1. `YALLA_PLATFORM` mismatch rejected
2. Candidate image wrong architecture rejected
3. Neon `EXPECTED_DATABASE_HOST` rejected
4. Neon `DATABASE_URL` rejected
5. Wrong database name rejected
6. Mismatched `API_BASE_URL` (vs Nginx `server_name`) rejected
7. Conflicting duplicate env key rejected
8. Shell injection payload inside env value rejected and **not executed**
9. Symlinked `worker.lock` rejected
10. Invalid `nginx -t` rejected
11. Insufficient memory blocks Blue-Green overlap (refuses automatic in-place fallback)
12. `replace` without `--allow-downtime` rejected
13. Non-internal Docker network rejected
14. Quoted env parsing passed all `check()` assertions

All 5 bash scripts (`control`, `promote`, `init.sh`, `secure.sh`, `manage`) passed `bash -n`. Merged Compose YAML (`compose.production.yaml` + `compose.postgres.yaml`) validated cleanly (`config --quiet`, exit `0`) for both `linux/amd64` and `linux/arm64`.

---

## 4. Bug Caught During Rehearsal

- **`deploy/db/manage` `VALID UNTIL` syntax error:** Initial rehearsal of `yalla_migrator` failed in PostgreSQL because `CREATE ROLE ... VALID UNTIL now() + interval '15 minutes'` is invalid — PostgreSQL requires a string literal timestamp. Fixed in `deploy/db/manage` using `date -u -d '+15 minutes' +%Y-%m-%dT%H:%M:%SZ`, re-verified with `bash -n`, and passed full official Prisma migration rehearsal.

---

## 5. Safe Retirement Plan for Obsolete VPS Configuration

**Status:** NOT executed (read-only audit only). Live VPS file `/etc/yalla5roga/production.env` still points to `<legacy-neon-host>` and is NOT mounted by any running container (`backend-blue-1` mounts `/etc/yalla5roga/selfhosted/backend.env`).

After authorized cutover to the modernized `control` and `manage`:
1. Confirm zero running containers, systemd units, or cron jobs reference `/etc/yalla5roga/production.env` or `/srv/yalla5roga/worker.lock`.
2. Verify `r2-backup.mjs` uses `/etc/yalla5roga/selfhosted/backend.env` (via `R2_ENV_FILE`).
3. Move `/etc/yalla5roga/production.env` to an encrypted off-host vault or root-only archive (`/etc/yalla5roga/archive/production.env.neon-retired`, mode `0400`) and wait 30 days before permanent deletion.
4. Keep `/srv/yalla5roga/worker.lock` untouched until all host tooling references `/etc/yalla5roga/selfhosted/worker.lock` exclusively, then retire cleanly.
5. Never reconnect to `<legacy-neon-host>` without explicit separate authorization.

---

## 6. Architectural Decisions & Compatibility Notes

- **`checks.neon` retained in `/health/infrastructure`:** Kept for OpenAPI/test compatibility (`backend/tests/infrastructure-health.test.ts`); reports `status: "postgresql"` for self-hosted PostgreSQL.
- **Zero-downtime deployment strategy:** Reused existing Blue-Green Nginx upstream switching + single-process Socket.IO + PostgreSQL `LISTEN/NOTIFY` rather than introducing Redis (keeps Oracle Always Free memory envelope intact). See [BLUE_GREEN_REHEARSAL_REPORT.md](BLUE_GREEN_REHEARSAL_REPORT.md).
- **Release metadata:** Consistent provenance implemented in `scripts/release-metadata.mjs`; see [RELEASE_DELTA_REPORT.md](RELEASE_DELTA_REPORT.md).
