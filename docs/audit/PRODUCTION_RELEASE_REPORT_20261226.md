# Yalla 5roga — Production Release Report (2026-12-26)

**Date:** 2026-12-26  
**Environment:** Oracle Cloud Frankfurt (`VM.Standard.E5.Flex`, `linux/amd64`, 4 vCPUs, `11 GiB` RAM, Ubuntu 24.04)  
**Public HTTPS Endpoint:** `https://<production-api-host>` *(unchanged)*  
**Backend Production Decision:** **`GO` (Deployed, Verified & Soaked 16m 22s)**  
**Mobile Public Distribution Decision:** **`HOLD`** *(signed APK & AAB ready locally; Google Drive upload, Play Store submission, and physical-device QA await explicit authorization)*

---

## 1. Revisions, Deployment Slots & Docker Image Digests

| Artifact | Previous | New Deployed | Architecture | Digest / Fingerprint |
|---|---|---|---|---|
| Git Release Commit (local, **not pushed**) | `a39a8f34301137b36e990ef1683fbd1d778c5c39` (`a39a8f3`) | `3e6e7ecbe9e68d3c6d6dd283723353dce7a86340` (`3e6e7ec`, `dirtyWorkingTree: false`) | — | Backend FP: `a9e44b6322ec31dba279f7bf834b4b4b9ab8a60e214ab4db607cc7f1e4797765`<br>Migration FP: `46f2e7961430f1c64740af406c655ba09ea12e0eb58912314e7cc1282d906c5d` |
| Active Backend Slot | `backend-green` (`5826fd0cc99d`, `127.0.0.1:3001`) | **`backend-blue`** (`2ccf609e2581`, `127.0.0.1:3000`, `user=1000:1000`, `622 MB`) | `linux/amd64` | `sha256:cc5c27fe5adea9bc5074e7620867427a1ed072b05eb42a5c1b35b7adb9a4e257` |
| Migration Runner Image (temporary) | `sha256:11420abeac26...` | `yalla5roga-migration:production-amd64` (`user=node`, `1.60 GB`) | `linux/amd64` | `sha256:3fcf7e1cc06c8402b852a458286fb1819ae3b06fc6f9a25e1627ca8b49a95446` |
| PostgreSQL 18.7 / PostGIS 3.6.4 (`postgres`) | `b5a43a08f9fb` | **UNTOUCHED** (`b5a43a08f9fb`, started `2026-12-25T02:02:44Z`, `restarts=0`) | `linux/amd64` | `sha256:4d78d5bb1165db13ec57e0b978d63b78a800375610e03de0131c22743fbe95ae` |
| Valhalla 3.9.3 (`valhalla`) | `2c16612ad314` | **UNTOUCHED** (`2c16612ad314`, started `2026-12-25T02:06:36Z`, `restarts=0`) | `linux/amd64` | `sha256:a0fb41a5226679bdab7de501b9490ce40ed89914756eb44d65c80e5f2c77d1e4` |

**Tags on VPS:**
- `yalla5roga-backend:production`, `:production-amd64`, `:rc-3e6e7ec-amd64` → `sha256:cc5c27fe5adea9bc...`
- `yalla5roga-backend:recover`, `:recover-amd64`, `:recover-a39a8f3-amd64`, `:rc-a39a8f3-amd64` → `sha256:d0e0bdcbab8c7370...` (`a39a8f3`)

**Build context:** Minimal tarball (`648,648` B, SHA-256 `e19f3cfe51ad1d54ddc8787a7a05931f5fb63e29fddf490186eb39a4856b4736`) transferred and built natively on the `linux/amd64` VPS, then deleted from `/tmp`.

---

## 2. Scope & Tooling Updates

- **Feature release (`3e6e7ec`):** Phone-based group invitations (privacy-preserving `POST /api/groups/invitees/lookup`, transactional idempotent `POST /api/groups`, privacy-masked roster, localized AR/EN WhatsApp share sheet & `wa.me` links using centralized Google Drive URL, pending invitation reconciliation & signup-before-FCM push recovery). Outing invitations, auth login/Google Sign-In, and Neon isolation were preserved untouched.
- **Deployment tooling parity:**
  - Updated `deploy/vps/control` (`YALLA_KEEP_RETIRED_CONTAINER=1` support in `retire()`), backed up old versions to `/var/backups/yalla5roga/control-pre-group-invites-20261226` and `/var/backups/yalla5roga/opt-control-pre-3e6e7ec`, and synced both `/opt/yalla5roga/deploy/vps/control` and `/opt/yalla5roga/control` (`SHA-256: 06d302aa7519f0252b85dc5cb5ff6a32aa397f476bb5fd89ad0cd48a7c95fe6b`).
  - *Note:* During cutover, `/usr/local/bin/yalla5roga-update` still symlinked to `/opt/yalla5roga/control` (pre-update copy), so `backend-green` was stopped and removed after verified cutover; `/opt/yalla5roga/control` is now synced for future releases. Recovery image `a39a8f3` remains intact on `recover` / `recover-amd64` / `recover-a39a8f3-amd64`.
  - Updated `scripts/flutter-android.mjs` to support signed `production aab` bundle builds alongside `apk --universal` and `run`.
  - Updated `APP_DOWNLOAD_URL` in `/etc/yalla5roga/selfhosted/backend.env` (backup: `/var/backups/yalla5roga/backend.env.pre-3e6e7ec`, mode `0:1000:440`) to `https://drive.google.com/drive/folders/19yohCMPJr9UcoA8UvzYYcxw2-g-euy-W`.

---

## 3. Pre-Migration Backup, Cloudflare R2 Verification & Scratch Restore Drill

| Check | Result |
|---|---|
| Encrypted backup (`manage backup`) | **PASS** — `20261226T002244Z.dump` (`19,688,550` B, SHA-256 `1d257204cf3b28d0f902bc120423f08573daff059f43e62c14f873563ec8b51f`) |
| Cloudflare R2 upload & remote listing | **PASS** — `backups/postgres/20261226T002244Z.dump.age` (`19,693,550` B, ETag `"4e8c136ac7cd9e2b55b64f9a0d55bed8"`) + `.age.sha256` (`92` B) verified in `<private-r2-bucket>` (`count: 8`) |
| Scratch-DB restore drill (`manage drill`, `YALLA_MIN_MIGRATIONS=29`) | **PASS** — `20261226T002244Z.dump: OK`, `BACKUP_DRILL_OK` |

---

## 4. Database Migration #30 Verification

- **Migration:** `20261226000000_group_creation_idempotency_and_invitation_timestamps` (additive, expand-only, backward-compatible with `a39a8f3` and `v1.0.0+2`).
- **Pre-apply `prisma migrate status`:** 30 found, 29 applied, 1 pending.
- **Execution:** Official `prisma migrate deploy` via ephemeral `yalla_migrator` role (`manage migrate-deploy`); zero manual `_prisma_migrations` edits.
- **Post-apply checks:**
  - `applied_count = 30`
  - `mig30_checksum = 69006791357af753863a5aa413d315ff92b78798e754a83b7413f415d6035181` (exact match to local `migration.sql` SHA-256)
  - `groups.create_request_key` column: **1** | `groups_owner_create_request_key_idx` partial unique index: **1**
  - `group_invitations.{accepted_at, declined_at, revoked_at}` columns: **3** | `v2_invitation_acceptance()` updated: **true**
  - `leftover_migrator = 0` | `yalla_app` (`rolsuper,rolcreatedb,rolcreaterole`): `false,false,false`
  - `/run/dbtls/hba` restored (`local all all trust`, `hostssl all yalla_app all scram-sha-256`, `host all all all reject`)
  - Live data preserved: `users=2, groups=2, group_invitations=2`

---

## 5. Pre-Cutover Validation (15/15 PASS on Standby `backend-blue:3000`)

Executed directly against standby `backend-blue:3000` via ephemeral SSH local port forward (`127.0.0.1:13000`, never exposing `:3000` publicly) using isolated QA accounts (`qa-precut-*`), followed by full DB + Firebase Auth cleanup (`FB_CLEAN_OK | users=2,groups=2,invites=2`):

| # | Area | Result | Time | Evidence |
|---|---|---|---:|---|
| 1 | Authentication & authorization boundary | **PASS** | 1,958 ms | `unauth=401`, `loginA/B/Peer=200` |
| 2 | Egyptian phone normalization (`01x`, `1x`, Arabic-Indic) | **PASS** | 1,071 ms | `01x/1x` login normalized; Arabic-Indic normalized in lookup (#5) |
| 3 | Mandatory saved location onboarding | **PASS** | 225 ms | Initial `location_onboarding_completed=false` |
| 4 | Saved locations CRUD & delete-last trigger | **PASS** | 2,008 ms | `false -> true -> true -> false -> true` |
| 5 | **Phone-based group invitations, lookup, idempotency, privacy & FCM recovery** | **PASS** | 8,154 ms | `lookup=3(1reg/2unreg)`, `replay=200`, `privacy=masked`, `C_recovered=true`, `fcm=200`, `timestamps=ok` |
| 6 | Outings & outing invitations (regression) | **PASS** | 426 ms | Created & read by peer |
| 7 | RSVP & voting | **PASS** | 436 ms | `rsvp=200`, `vote_options=200` |
| 8 | Chat & Socket.IO real-time on blue slot | **PASS** | 1,915 ms | `ws_connected=true`, `ws_events=2`, `rest_persisted=true` |
| 9 | Notifications & departure reminder preferences | **PASS** | 495 ms | `inbox=200`, `prefs=200` |
| 10 | Places catalog & search | **PASS** | 234 ms | `version=200`, `places=10` |
| 11 | Smart Meetup session & readiness | **PASS** | 857 ms | Session initialized, `readiness=200` |
| 12 | Valhalla routing capabilities & `my-route` | **PASS** | 292 ms | `caps=200`, `my_route=200` |
| 13 | Database read/write consistency | **PASS** | 1,187 ms | `deep_health=ok` |
| 14 | Legacy mobile client (`v1.0.0+2`) compatibility | **PASS** | 624 ms | Plain `POST /api/groups=201`, `cuser=200`, `saved=200` |
| 15 | Worker lock ownership (dual-slot isolation) | **PASS** | 1,102 ms | `backend-green-1=HELD`, `backend-blue-1=EMPTY` (inode `1624268`) |

*(Note: auth login endpoints intentionally require ASCII digits and were untouched; Arabic-Indic/Persian digit normalization is active in the new group invitee lookup and invitation workflow.)*

---

## 6. Atomic Blue-Green Cutover & Post-Cutover Metrics

- **Cutover window:** `2026-12-26T00:35:45Z` → `2026-12-26T00:36:10Z` (**`25 s`** total)
- **External 250 ms HTTPS monitor (`00:35:25Z` → `00:36:26Z`):**
  - Total requests: **`183`** | HTTP 200: **`183`** | Failures: **`0`** (**`0.000%` error rate**)
  - Latency: `min=63.54 ms`, **`P50=65.5 ms`**, **`P95=115.65 ms`**, **`P99=409.02 ms`**, `max=510.61 ms`
- **Upstream switch:** `/etc/nginx/yalla-upstream.inc` atomically updated to `server 127.0.0.1:3000;` (`backend-blue`).
- **Live post-cutover WSS reconnect test:** **`408 ms`** disconnect→reconnect; public `POST /api/groups/invitees/lookup` returned **`200`** with `app_download_url="https://drive.google.com/drive/folders/19yohCMPJr9UcoA8UvzYYcxw2-g-euy-W"`.
- **Worker handoff:** `backend-blue` holds `/run/yalla-worker.lock` (inode `1624268`, `/tmp/worker-owner = 7`); `notif_dupes = 0`.
- **Release audit log (`/srv/yalla5roga/releases`):** `2026-12-26T00:36:10Z component=backend ref=local digest=sha256:cc5c27fe5adea9bc5074e7620867427a1ed072b05eb42a5c1b35b7adb9a4e257 arch=linux/amd64 rev=3e6e7ecbe9e68d3c6d6dd283723353dce7a86340 migration=20261226000000_group_creation_idempotency_and_invitation_timestamps slot=backend-blue status=ok`.

---

## 7. 15-Minute Post-Deployment Soak (`00:36:10Z` → `00:52:32Z`, 16m 22s)

| Checkpoint | UTC | `HTTPS /` | `backend-blue` CPU / RAM | `valhalla` CPU / RAM | `postgres` CPU / RAM | `db_conns` | `notif_dupes` | `BLUE_ERRORS` / `5xx` / `NGINX_ERR` | Restarts |
|---|---|---|---|---|---|---:|---:|---|---:|
| `T0` | `00:36:35Z` | `200` (`177.9 ms`) | `0.09%` / `111.9 MiB` | `0.07%` / `1.462 GiB` | `0.01%` / `369.6 MiB` | `6` | `0` | `0` / `0` / `0` | `0` |
| `T0+2m` | `00:38:49Z` | `200` (`20.7 ms`) | `0.09%` / `116.7 MiB` | `0.08%` / `1.462 GiB` | `0.00%` / `371.4 MiB` | `6` | `0` | `0` / `0` / `0` | `0` |
| `T0+5m` | `00:42:15Z` | `200` (`42.4 ms`) | `0.09%` / `117.4 MiB` | `0.08%` / `1.462 GiB` | `0.00%` / `369.5 MiB` | `6` | `0` | `0` / `0` / `0` | `0` |
| `T0+10m` | `00:47:51Z` | `200` (`178.0 ms`) | `0.09%` / `118.8 MiB` | `0.08%` / `1.462 GiB` | `0.00%` / `369.7 MiB` | `6` | `0` | `0` / `0` / `0` | `0` |
| **`T0+16m`** | **`00:52:32Z`** | **`200` (`42.5 ms`)** | **`0.10%` / `120.9 MiB`** | **`10.37%` / `1.463 GiB`** | **`0.00%` / `367.7 MiB`** | **`6`** | **`0`** | **`0` / `0` / `0`** | **`0`** |

- **Host resources at `T0+16m`:** RAM available **`8.7 GiB` / `11 GiB`**, disk free **`82 GiB` / `96 GiB` (`15%` used)**.
- **4xx counter:** `20` at `T0+2m` / `T0+5m`, `21` at `T0+10m` / `T0+16m` (the +1 was our own public probe of internal-only `/health/ready` returning `404`).
- **Rollback readiness:** `sudo yalla5roga-rollback backend recover` switches immediately back to `a39a8f3` (`sha256:d0e0bdcbab8c...`, schema-compatible with migration #30). Never restore an old DB backup over live production data.

---

## 8. Signed Production Android Artifacts (`3e6e7ec`, `dirtyWorkingTree: false`)

Previous local APK outputs were archived to `flutter/build/app/outputs/archive/pre-release-20261226/`. Exactly **one** APK and **one** AAB exist in their release output directories:

| Artifact | Path | Version | Size (bytes) | SHA-256 | Signing Verification |
|---|---|---|---:|---|---|
| **Universal APK** | `flutter/build/app/outputs/flutter-apk/Yalla5roga-v1.0.1.apk` | `1.0.1+3` (`versionCode=3`) | `130,857,191` (`124.8 MB`) | `d07d5475c77092fc337a89d9fbb78a5eace9c1291996984fcaf62e3170daf9ff` | **`apksigner` v2 verified** (RSA 4096, `CN=Yalla 5roga, O=Yalla 5roga, L=Cairo, C=EG`, cert SHA-1 `8798d7924724b8eee4a9f27c9b52efce15694431`) |
| **Android App Bundle (AAB)** | `flutter/build/app/outputs/bundle/productionRelease/Yalla5roga-v1.0.1.aab` | `1.0.1+3` (`versionCode=3`) | `100,197,529` (`95.6 MB`) | `1b15a7f35ff5dc5fdf4593e653de2a7d7cf78dc8fdadbb1106d4e45aeadfe934` | **`jarsigner` verified** (standard self-signed Play upload key, valid until `2054-05-12`) |

- **Package metadata (`aapt2`):** `com.example.yalla_5roga`, `minSdkVersion=24`, `targetSdkVersion=36`, `compileSdkVersion=37`.
- **Source tree fingerprint:** `9875bc559c58f7b3c3c798cc747b130b7c169575db62c0ac1d2c0f336dba9a6c`.
- **Metadata files:** `release-metadata-production.json` (APK) and `release-metadata-production-aab.json` (AAB).
- **Obfuscated symbols:** Stored in private vault (`<symbols-vault>/android/1798245458249`).
- **Not published:** No Google Drive upload, no Google Play submission, no emulator/device installs performed.

---

## 9. Remaining Issues, Risks & Next Steps

1. **Google Drive APK upload & two-device physical QA (HOLD gate):** Ready to upload `Yalla5roga-v1.0.1.apk` to `https://drive.google.com/drive/folders/19yohCMPJr9UcoA8UvzYYcxw2-g-euy-W` once explicitly authorized, then execute physical-device QA.
2. **Google Sign-In:** Intentionally untouched and not enabled/required for this release.
3. **Firebase Phone Auth Spark quota & App Check:** Spark tier allows `10 SMS/day` (Egypt only); App Check remains in `monitor` mode.
4. **Custom domain & OCI trial expiry (`Jan 19, 2027`):** Still on temporary `sslip.io` HTTPS origin and Free Trial `VM.Standard.E5.Flex` (`linux/amd64`); decide PAYG vs Always Free `linux/arm64` migration before expiry.
5. **Local-only Git commits:** Release commit `3e6e7ec` and this report commit are **not pushed** to GitHub.
6. **Graphify status:** Consulted prior to release (`graphify-out/GRAPH_REPORT.md`); refreshed via `graphify update .` after writing this report.

---

## 10. Final Decisions

- **Backend Production (`3e6e7ec` on `backend-blue`):** **`GO` — Live, healthy, verified over 16m 22s soak with 0% cutover errors and intact rollback path to `a39a8f3`.**
- **Mobile Public Distribution (`Yalla5roga-v1.0.1.apk` / `.aab`):** **`HOLD` — Artifacts built, signed, and verified locally; awaiting authorization for Google Drive upload, physical-device QA, and Play Store rollout.**
