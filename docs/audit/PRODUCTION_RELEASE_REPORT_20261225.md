# Yalla 5roga — Controlled Production Release Report

**Date:** 2026-12-25  
**Environment:** Oracle Cloud Frankfurt (`VM.Standard.E5.Flex`, `linux/amd64`, 4 vCPUs, `11 GiB` RAM)  
**Public HTTPS Endpoint:** `https://<production-api-host>`  
**Final Decision (Backend Production Release):** **`GO` (Deployed & Verified)**  
**Final Decision (Public App Distribution / Play Store):** **`HOLD`** *(awaiting authorized two-device physical QA and Firebase Console Google Sign-In decision)*

---

## 1. Revisions, Architecture & Docker Image Digests

| Artifact | Previous | New Deployed | Architecture | Digest / Checksum |
|---|---|---|---|---|
| Git Release Commit (local, **not pushed**) | `a7c83dc` (VPS ran `2b60d50`) | `a39a8f34301137b36e990ef1683fbd1d778c5c39` (`a39a8f3`, `dirtyWorkingTree: false`) | — | Source tree FP (backend): `b176026409b25d8c495e2652ddf0279d9b60eaa9bda9bc09123da560b48d8135` |
| Backend Container (`backend-green`, `:3001`) | `sha256:d378a097559e...` (`rev=2b60d50`, `backend-blue` `:3000`) | `yalla5roga-backend:production-amd64` (`user=1000:1000`, `622 MB`) | `linux/amd64` | `sha256:d0e0bdcbab8c7370de6551e21a5520ace4171b7202877f73edc8b31a94a67a32` |
| Migration Runner Image (temporary) | — | `yalla5roga-migration:production-amd64` (`user=node`, Prisma `6.19.1`, `1.61 GB`) | `linux/amd64` | `sha256:11420abeac2662c1f05fa69dd778c5e5e232725d96834b0e351a0e7bea461026` |
| PostgreSQL / PostGIS (`postgres`) | `4d78d5bb1165` | **UNTOUCHED** (`b5a43a08f9fb`, started `2026-12-25T02:02:44.028629316Z`) | `linux/amd64` | `sha256:4d78d5bb1165db13ec57e0b978d63b78a800375610e03de0131c22743fbe95ae` |
| Valhalla 3.9.3 (`valhalla`) | `a0fb41a52266` | **UNTOUCHED** (`2c16612ad314`, started `2026-12-25T02:06:36.425828204Z`) | `linux/amd64` | `sha256:a0fb41a5226679bdab7de501b9490ce40ed89914756eb44d65c80e5f2c77d1e4` |

> **Build note:** Local Docker Desktop did not initialize within 90 s, so the exact minimal build context (`639,827` B, SHA-256 `351857d1a55008dc5ccb126156b1e8c312f08ee787a2e391ab910e8ec60190ff`) was verified and built natively on the `linux/amd64` VPS with identical OCI and `io.yalla5roga.*` labels, then cleaned up.

---

## 2. Deployment Tooling Updates & Live Hardening Fixes

Existing VPS tooling was backed up to `/var/backups/yalla5roga/tooling-pre-release-20261225T200257Z` before installing the modernized bundle (`control`, `promote`, `manage`, `compose.production.yaml`, `compose.postgres.yaml`, `r2-backup.mjs`). Real-world issues caught and fixed cleanly before/during rollout:

1. **`deploy/vps/control` — `VALHALLA_BASE_URL` optionality:** Live `backend.env` omits `VALHALLA_BASE_URL` (enforced internally by `backend-environment.mjs`); updated check to permit absence (`rc=3`) while still rejecting non-matching or duplicate entries.
2. **`deploy/vps/control` — Docker Compose v5.8.1 profiles:** `--profile '*'` omitted `backend-blue`/`backend-green` in Compose config expansion; switched to explicit `--profile blue --profile green` and verified both slots share identical RO mounts (`backend.env`, `server.crt`, `worker.lock`) and internal networks (`database`, `routing`).
3. **`deploy/db/manage` — `drill` migration threshold:** Parameterized `YALLA_MIN_MIGRATIONS` (default `28` for pre-migration drills, `start` stays `>= 29`).
4. **`deploy/db/manage` — `/run/dbtls/hba` permissions:** Added `pg_root()` for atomic `root`-owned HBA edits (`chmod 644`) and cleanup inside sticky `/run/dbtls`.
5. **`deploy/db/manage` — `yalla_migrator` database ACL:** Added `GRANT CONNECT, TEMP ON DATABASE yalla5roga_database_v2 TO yalla_migrator;` and `REVOKE ALL ON DATABASE ... FROM yalla_migrator;` before `DROP ROLE` because `PUBLIC` has `CONNECT` revoked in production.

Verification: `sudo yalla5roga-status` **PASS**, `manage rollback` exits **`64`** (legacy Neon fallback disabled).

---

## 3. Pre-Migration Backup, R2 Verification & Migration #29

| Check | Result |
|---|---|
| Fresh encrypted backup (`yalla-backup.service`) | **PASS** — `20261225T201002Z.dump` (`19,687,012` B, local SHA-256 `abc09f7a126ea9edad6937824a0d7b35c1049ece1d46e517ab22def457da4fc7`) |
| Cloudflare R2 upload & remote listing (`r2-backup.mjs list`) | **PASS** — `backups/postgres/20261225T201002Z.dump.age` (`19,692,012` B) and `.age.sha256` (`92` B) confirmed in `<private-r2-bucket>` (`count: 6`) |
| Scratch-DB restore drill (`manage drill`, `YALLA_MIN_MIGRATIONS=28`) | **PASS** — `20261225T201002Z.dump: OK`, `BACKUP_DRILL_OK` |
| `prisma migrate status` (pre-apply) | **PASS** — 29 migrations found, 28 applied, 1 pending (`20261225000000_require_saved_location_onboarding`) |
| Official `prisma migrate deploy` via ephemeral `yalla_migrator` | **PASS** — zero manual `_prisma_migrations` edits |
| Applied ledger count & SHA-256 checksum | **`29`**, `4855cc17b0574b5f11a9df387f8bffc58405351a40228cc5933568efcc72eea0` (exact match) |
| Active user onboarding mismatches | **`0`** |
| Trigger `sync_location_onboarding_on_delete` / owner | **`1` trigger**, function owner **`yalla_owner`** |
| Ephemeral `yalla_migrator` cleanup & HBA | **`0` leftover roles**; `/run/dbtls/hba` restored to `local` + `hostssl yalla_app` + `reject` |
| Runtime `yalla_app` privileges (`rolsuper,rolcreatedb,rolcreaterole`) | **`false,false,false`** |

---

## 4. Blue-Green Cutover & Measured Production Telemetry

- **Cutover window:** `2026-12-25T20:14:56Z` → `2026-12-25T20:15:19Z` (**`22.87 s`** total)
- **External HTTPS monitor (`monitor-cutover.mjs`, 250 ms polling over Egypt→Frankfurt HTTPS):**
  - Total requests: **`111`** | HTTP 200: **`111`** | Failures: **`0`** (**`0.00%` error rate**)
  - Latency: `min=127.24 ms`, **`p50=182.11 ms`**, **`p95=365.10 ms`**, **`p99=602.99 ms`**, `max=719.86 ms`
- **Upstream switch:** `/etc/nginx/yalla-upstream.inc` atomically switched from `127.0.0.1:3000` (`backend-blue`) → **`127.0.0.1:3001` (`backend-green`)**; verified `11/11` consecutive probes before retiring `backend-blue`.
- **Worker ownership:** Shared lock inode **`1624268`** matched host and `backend-green`; `/tmp/worker-owner` populated (`owner_pid=7`).
- **Release audit log:** Recorded in `/srv/yalla5roga/releases` (`status=ok`, `arch=linux/amd64`, `rev=a39a8f34301137b36e990ef1683fbd1d778c5c39`, `migration=20261225000000_require_saved_location_onboarding`).
- **Measured Socket.IO reconnect (live WSS smoke test):** **`1,417 ms`** clean client disconnect→reconnect over public Internet HTTPS/WSS.

---

## 5. Production Smoke Testing (11/11 PASS)

Executed against live `https://<production-api-host>` using two ephemeral QA accounts (`qa-smoke-a`, `qa-smoke-b`, starting with `0` saved locations), followed by complete database + Firebase Auth cleanup (`users=2, saved_locations=2, FB_CLEAN_OK`):

| # | Category | Result | Time | Evidence |
|---|---|---|---:|---|
| 1 | Authentication (`+201x` login & `401` boundary) | **PASS** | 1,693 ms | `unauth=401 loginA=200 loginB=200` |
| 2 | Egyptian phone normalization (`01x` & `1x`) | **PASS** | 1,100 ms | Both normalized to canonical `+201099900001` |
| 3 | Mandatory saved location onboarding | **PASS** | 212 ms | Initial 0-location state returned `location_onboarding_completed=false` |
| 4 | Saved location CRUD & delete-last trigger | **PASS** | 1,934 ms | `false -> true -> (del default) true -> (del last) false -> re-added` |
| 5 | Groups & invitations (`01x` normalized invite) | **PASS** | 1,333 ms | Created, invited by `01x`, accepted, `members=2` |
| 6 | Outings & RSVP | **PASS** | 698 ms | Created with `vote_deadline_hours=12`, fetched by B, RSVP `200` |
| 7 | Chat & Socket.IO real-time + reconnect | **PASS** | 3,325 ms | `ws_events=2, rest_persisted=true, ws_reconnect_ms=1417` |
| 8 | Notifications & departure reminder settings | **PASS** | 1,032 ms | `inbox=200`, `prefs_patch=200` |
| 9 | Smart Meetup session & filter options | **PASS** | 1,240 ms | Session initialized, `readiness=200` |
| 10 | Places catalog & Valhalla routing | **PASS** | 1,197 ms | `places=10`, `caps=200`, `my_route=200` |
| 11 | Legacy Flutter `1.0.0+1` compatibility | **PASS** | 1,157 ms | `cuser=200`, `me/saved-locations=200(1)`, `groups=200`, `outings=200` |

---

## 6. Post-Release Soak (16 Minutes: `20:15:19Z` → `20:31:02Z`)

| Checkpoint | `backend-green` CPU / RAM | `valhalla` CPU / RAM | `postgres` CPU / RAM | Public HTTPS | 5xx / Errors |
|---|---|---|---|---|---|
| `T0` (`20:15:19Z`) | `0.44%` / `111.0 MiB` | `0.07%` / `1.462 GiB` | `0.00%` / `364.2 MiB` | `200` | `0` |
| `T0+5m` (`20:20:07Z`) | `0.63%` / `123.5 MiB` | `0.08%` / `1.462 GiB` | `0.00%` / `376.7 MiB` | `200` (`20.6 ms`) | `0` |
| `T0+10m` (`20:24:15Z`) | `0.09%` / `125.6 MiB` | `0.07%` / `1.462 GiB` | `0.01%` / `380.7 MiB` | `200` (`42.6 ms`) | `0` |
| **`T0+16m` (`20:31:02Z`)** | **`0.09%` / `125.1 MiB`** | **`0.07%` / `1.462 GiB`** | **`0.01%` / `367.0 MiB`** | **`200` (`19.8 ms`)** | **`0`** |

- **Host resources at `T0+16m`:** Load avg `0.08, 0.10, 0.13`, RAM `8.7 GiB` available / `11 GiB`, disk `84 GiB` free / `96 GiB` (`13%` used), DB connections `yalla_app|idle|6` (limit `24`).
- **Nginx error log:** Zero errors since startup.
- **Unchanged infrastructure:** `postgres` (`b5a43a08f9fb`) and `valhalla` (`2c16612ad314`) IDs and start timestamps untouched.
- **Rollback readiness:** `yalla5roga-backend:recover` and `yalla5roga-backend:recover-amd64` both verified pointing to `sha256:d378a097559e...` (`2b60d50`). Instant rollback command: `sudo yalla5roga-rollback backend recover`. All 3 backups (`57 MB`) under `/var/backups/yalla` and legacy `/etc/yalla5roga/production.env` preserved untouched.

---

## 7. Signed Universal Production Android APK

- **Path:** `flutter/build/app/outputs/flutter-apk/app-production-release.apk` *(single APK artifact; no duplicate split-ABI APKs)*
- **Metadata:** `flutter/build/app/outputs/flutter-apk/release-metadata-production.json`
- **Version / Build Number:** **`1.0.0+2`** (`versionCode: 2`, universal ABIs: `armeabi-v7a`, `arm64-v8a`, `x86_64`)
- **Size:** `130,676,795` bytes (`124.6 MB`)
- **APK SHA-256:** `734243a15620ee0eafd99816e5d7386fb031100401e50494a8253e2c776de6d5`
- **Source Tree Fingerprint:** `983e403f97ec3742ca7667b0b1f9f3ffbff65e7c6d3af687a452685d89108c0d` (exact match to clean commit `a39a8f3`)
- **Signing Verification (`apksigner verify --print-certs -v`):** **`Verifies`** (APK Signature Scheme v2: `true`, RSA 4096-bit)
  - DN: `CN=Yalla 5roga, O=Yalla 5roga, L=Cairo, C=EG`
  - SHA-1: `87:98:D7:92:47:24:B8:EE:E4:A9:F2:7C:9B:52:EF:CE:15:69:44:31`
  - SHA-256: `3C:A5:42:C2:98:19:D8:CC:76:4F:92:50:23:99:25:21:C6:42:64:A3:CD:B9:51:EF:7E:9C:60:F6:DD:3F:66:12`
- **Obfuscated symbols:** Stored in private release vault (`<symbols-vault>/android/1798229797798`).

---

## 8. Firebase Console Actions Requiring User Authorization & Remaining Items

1. **Google Sign-In Provider (Decision Needed):** Currently **Disabled** in Firebase Authentication; enable if Google Sign-In is required for launch.
2. **Refresh `google-services.json`:** Local `flutter/android/app/google-services.json` currently lists only the debug `certificate_hash` (`911bc17548b12dcada189f6589529778f3f00243`). After finalizing Google Sign-In settings, download a fresh `google-services.json` containing the release SHA-1 (`8798d7924724b8eee4a9f27c9b52efce15694431`).
3. **Firebase Phone Auth Quota:** Spark tier allows `10 SMS/day` (Egypt only); plan Blaze or WhatsApp OTP fallback before public launch.
4. **App Check Enforcement:** Currently `APP_CHECK_MODE=monitor`; register `com.example.yalla_5roga` with Play Integrity before enabling enforcement.
5. **Custom Domain & Authorized Domains:** Currently on temporary `sslip.io` HTTPS origin; migrate to owned domain and add to Firebase Authorized Domains when ready.
6. **OCI Hosting Expiry (`Jan 19, 2027`):** `VM.Standard.E5.Flex` is Free Trial only; decide PAYG vs Always Free `VM.Standard.A1.Flex` (`linux/arm64`) before expiry.
7. **Git Push:** Clean release commit `a39a8f3` is **local only** (not pushed to any remote). Note `deploy/` fixes (`control` Compose v5 profiles & `manage` `yalla_migrator` ACL/HBA) live in `.gitignore`d `/deploy/` and on the VPS — keep synced in future host copies.

---

## 9. Physical Device QA Readiness

Comprehensive two-device end-to-end test plan prepared at [PHYSICAL_DEVICE_QA_PLAN.md](PHYSICAL_DEVICE_QA_PLAN.md). **No physical devices or emulators have been launched.** Ready to execute upon connecting both Android phones and receiving explicit authorization.
