# Yalla 5roga Production Readiness Report — 25 December 2026

**Environment:** Oracle Cloud Free Trial (`Germany Central (Frankfurt)`, `AD-3`)  
**Public API Origin:** `https://<production-api-host>` (Let's Encrypt TLS, expires `2027-03-25`, auto-renewal via `certbot.timer`)  
**Database:** Self-hosted PostgreSQL `18.7` + PostGIS `3.6.4` on the VM (internal-only Docker network). Original Neon database was **never modified**.

---

## 1. Executive Summary

| Area | Status | Evidence |
|---|---|---|
| VM Provisioning & Cost Guard | **VERIFIED** | `VM.Standard.E5.Flex` (2 OCPUs, 12 GB RAM, 100 GB Balanced 10 VPU), Free Trial active (`€250.00` credit, expires `Jan 19, 2027`), no PAYG upgrade |
| Self-Hosted DB Migration | **VERIFIED** | `PASS 109 relations 28 migration records` (108 tables + `catalog_changes_id_seq`, exact SHA-256 match) |
| Valhalla 3.9.3 (Egypt graph) | **VERIFIED** | 5/5 `egypt.sha256` match, internal-only, 0% errors across core/profiles/batch benchmarks |
| Swagger REST API Audit | **VERIFIED** | `212/212` API routes documented (`undocumented: []`, `unregistered: []`, `duplicated: 0`), `0` HTTP 500s, `0` unexpected auth leaks |
| Security Boundaries | **VERIFIED** | `5432`, `8002`, `/api-docs`, `/api-docs/openapi.json`, `/health*`, `/metrics` all blocked publicly (HTTP `404` / not bound); UFW + SSH hardening + Fail2Ban active |
| Encrypted Off-Host Backups | **VERIFIED** | Daily `systemd` timer (`02:30 UTC`), `age` asymmetric encryption (private key off-host only), uploaded to Cloudflare R2 `<private-r2-bucket>/backups/postgres/`, full download + decrypt + scratch-DB restore drill **PASSED** |
| Flutter End-to-End Timing | **VERIFIED** | Added nearest-rank P50/P95/P99, avg client/server/overhead, and error rate to `RequestDiagnosticsSummary`; `API_TELEMETRY_SAMPLE="0.1"`, `OBS_MOBILE_TELEMETRY="1"`; 23/23 tests pass |
| Release Keystore & APK | **VERIFIED** | `scripts/flutter-android.mjs` filename bug fixed; release SHA-1 & SHA-256 registered on Firebase `com.example.yalla_5roga` |
| Firebase Google Sign-In | **BLOCKER** | Toggle is currently **Disabled** in Firebase Authentication (Phone Auth is **Enabled** with Play Integrity, Egypt SMS policy, 10/day Spark quota) |
| Post-Trial Hosting Plan | **DECISION NEEDED** | `VM.Standard.E5.Flex` is **not** Always Free (estimated `€58.12–€62.07/mo` after `Jan 19, 2027` only if upgraded to PAYG) |

---

## 2. Oracle Cloud Infrastructure & Cost Verification (Read-Only)

- **Verified (from OCI Console):**
  - Instance: `yalla5roga-trial` (`Running`, launched `2026-12-25T01:28:30Z`)
  - Region / AD: `Germany Central (Frankfurt)`, `AD-3`
  - Shape: `VM.Standard.E5.Flex`, **2 OCPUs**, **12 GB RAM**
  - Boot volume: **100 GB**, `Balanced (10 VPU)`, Backup policy: `None` (displays `Always Free` badge in OCI Console)
  - Subscription: **Free Trial** (`Universal Credits`, total commitment `€250.00`, expires **`Jan 19, 2027`**)
  - Usage reported so far (`Dec 21 – Dec 25 UTC`): `€0.00` (Cost Analysis notes ~24-hour reporting lag; VM launched ~1 hour before check). Budget `Yalla5rogaCostWatch`: `$0.00` spent/forecast.
- **Estimated (from OCI Cost Estimator — NOT yet billed):**
  - Compute (`VM.Standard.E5.Flex`, 2 OCPUs, 12 GB): `€58.12/month`
  - Boot volume (100 GB Balanced 10 VPU): `€3.95/month` *(console shows `Always Free` badge, so may be `€0.00` within the 200 GB Always Free storage envelope)*
  - Total estimator figure: **`€62.07/month`**
  - **Post-trial note:** Without upgrading to Pay As You Go, Free Trial resources stop / are restricted to Always Free after `Jan 19, 2027`. `VM.Standard.E5.Flex` is not Always Free. No PAYG upgrade was performed.

---

## 3. Firebase Configuration Verification

- **Android App:** `com.example.yalla_5roga` (`<android-app-id>`)
- **Verified SHA Fingerprints Present (all 4 kept):**
  - Existing SHA-1: `91:1b:c1:75:48:b1:2d:ca:da:18:9f:65:89:52:97:78:f3:f0:02:43`
  - **Added Release SHA-1:** `87:98:d7:92:47:24:b8:ee:e4:a9:f2:7c:9b:52:ef:ce:15:69:44:31`
  - Existing SHA-256: `e4:d7:4c:96:f2:3c:64:ea:d2:a9:2d:fb:56:d1:96:22:00:b5:08:ef:45:0d:11:9f:95:9b:e9:47:63:ba:09:9f`
  - **Added Release SHA-256:** `3c:a5:42:c2:98:19:d8:cc:76:4f:92:50:23:99:25:21:c6:42:64:a3:cd:b9:51:ef:7e:9c:60:f6:dd:3f:66:12`
- **Google Sign-In:** **Disabled** in Firebase Authentication (support email `<configured-support-email>` and Web client ID `<configured-web-client-id>` are already configured, so enabling the toggle is the only remaining step).
- **Phone Authentication:** **Enabled** (Play Integrity API active, SMS region policy restricted to Egypt `EG`, 3 test phone numbers configured, Spark daily quota `10 SMS/day`).
- **Authorized Domains:** `localhost`, `yalla-5roga.firebaseapp.com`, `yalla-5roga.web.app` (`<production-api-host>` not added).
- **App Check:** Not initialized / unenforced (matches backend `APP_CHECK_MODE=monitor`).

---

## 4. Internal Swagger REST API Verification

Executed inside `yalla5roga-production-backend-blue-1` via `tmpfs` (Swagger UI/JSON never exposed publicly):
- Express routes: `223` | Swagger operations: `220` | API route coverage: **`212/212`** (`undocumented: []`, `unregistered: []`, `duplicated: 0`)
- HTTP 5xx server errors: **`0`**
- Unexpected auth opens (`2xx` on protected route without token): **`0`**
- Public `GET` returned `200`: `18/24` (remaining 6 were expected `400` missing query params, `404` dummy UUID, or `403` WhatsApp webhook verify token check)
- Protected routes denied `401`: `183/186` (remaining 3 returned expected `400`/`404` validation responses)
- `POST /monitoring/mobile` unauthenticated: HTTP **`401`**

---

## 5. Measured API Latency (Verified)

### Local Windows → `https://<production-api-host>` (30 samples, 120 ms spacing)

| Endpoint | Client P50 (ms) | Client P95 (ms) | Client P99 (ms) | Client Avg (ms) | Server P50 (ms) | 429s | Error % |
|---|---:|---:|---:|---:|---:|---:|---:|
| `GET /` | 71.39 | 197.22 | 200.45 | 107.95 | 0.37 | 0 | 0% |
| `GET /api/places?limit=20` | 141.65 | 223.55 | 234.57 | 156.54 | 60.34 | 0 | 0% |
| `GET /api/places/categories` | 74.83 | 79.99 | 82.30 | 75.49 | 2.52 | 2 | 0% |
| `GET /api/places/vibes` | 71.36 | 223.59 | 223.59 | 85.80 | 1.98 | 18 | 0% |
| `GET /api/places/geography` | 274.92 | 350.16 | 395.60 | 277.03 | 8.05 | 9 | 0% |
| `GET /api/places/:id` | 100.39 | 203.47 | 203.47 | 114.72 | 32.24 | 17 | 0% |
| `GET /api/groups` (unauth 401) | 67.56 | 74.69 | 77.11 | 68.44 | 0.42 | 0 | 0% |
| `GET /socket.io/` polling | 166.45 | 208.87 | 634.64 | 151.82 | — | 0 | 0% |

### On-VPS Loopback & HTTPS

| Mode / Endpoint | Client P50 (ms) | Client P95 (ms) | Client P99 (ms) | Client Avg (ms) | Server P50 (ms) | Error % |
|---|---:|---:|---:|---:|---:|---:|
| Loopback `GET /` (n=50) | 0.74 | 1.46 | 2.65 | 0.86 | 0.15 | 0% |
| Loopback `GET /api/places?limit=20` (n=35) | 60.75 | 70.69 | 103.14 | 62.58 | 59.70 | 0% |
| Loopback `GET /socket.io/` polling (n=50) | 0.54 | 0.89 | 2.51 | 0.60 | — | 0% |
| VPS HTTPS `GET /` (n=30) | 2.27 | 2.78 | 6.09 | 2.40 | 0.29 | 0% |
| VPS HTTPS `GET /api/places?limit=20` (n=30) | 62.33 | 67.40 | 68.11 | 62.87 | 59.80 | 0% |
| VPS HTTPS `GET /socket.io/` polling (n=30) | 1.93 | 2.17 | 2.47 | 1.95 | — | 0% |

*Note: HTTP `429` counts reflect per-IP rate limiting (`DISCOVERY` burst 30/min) engaging as designed during rapid back-to-back probing.*

---

## 6. Component Benchmarks (Native AMD64)

### Valhalla 3.9.3 (Private Network Only — 0.0% Errors Across All 28 Cases)

| Workload | Median (ms) | P95 (ms) | RPS |
|---|---:|---:|---:|
| Urban route (Cairo–Giza, 3.78 km) | 13.26 | 14.87 | 75.61 |
| Medium route (Cairo–Pyramids, 16.2 km) | 39.10 | 46.23 | 26.32 |
| Long route (Cairo–Alexandria, 221.8 km) | 51.33 | 52.69 | 20.27 |
| Local matrix (1×1) | 6.74 | 8.88 | 139.10 |
| Long matrix (Alexandria) | 44.03 | 48.33 | 23.07 |
| 10-min isochrone (default / exact) | 300.47 / 274.61 | 318.41 / 311.61 | 3.34 / 3.42 |
| Pedestrian / Bicycle / Motorcycle / Taxi / Scooter route | 6.01–8.35 | 6.37–8.52 | 121.8–164.3 |
| Matrix `10×10` (100 pairs) | 76.91 | 90.01 | 12.42 |
| Matrix `20×15` (300 pairs, Smart Meetup max) | 190.62 | 192.41 | 5.28 |
| Cross-city pedestrian / bicycle matrix (Alex–Cairo) | 902.88 / 728.53 | — | 1.11 / 1.37 |

### Smart Meetup / Infrastructure (`GET /health/infrastructure`, n=10)
- **P50:** `19.39 ms` | **P95:** `115.87 ms` | **P99:** `115.87 ms` | **Avg:** `41.62 ms` | **Errors:** `0%`

### PostgreSQL 18.7 / PostGIS 3.6.4 (Read-Only)
- Database size: **`153 MB`**
- `SELECT 1`: `0.03–0.19 ms`
- `SELECT count(*) FROM places` (`26,335` rows): `2.515 ms`
- Brand/branch join (`1,176` branches × `106` brands): `0.507 ms`
- Cairo 1 km `ST_DWithin` (ad-hoc `(location)::geography` cast): `65.179 ms` *(Parallel Seq Scan — index optimization opportunity noted)*
- Cairo 5 km `ST_DWithin`: `48.676 ms`

### Socket.IO Real WebSocket (`Upgrade: websocket`)
- **VPS loopback:** P50 `1.66 ms` | P95 `2.28 ms` | P99 `33.97 ms` | Avg `3.33 ms` | Errors `0%` | Concurrent: `10/10` (`6.0 ms`), `25/25` (`11.5 ms`), `50/50` (`25.8 ms`)
- **Windows → WSS:** P50 `218.64 ms` | P95 `353.98 ms` | P99 `480.28 ms` | Avg `251.12 ms` | Errors `0%` | Concurrent: `10/10` (`2.36 s`), `25/25` (`7.48 s`), `43/50` (`7` throttled/timed out during instant 50-socket burst)

---

## 7. Incremental Load Testing & Resource Telemetry

Loopback mixed read-only ramp (`15 s` per step; stop conditions: non-429 err `>2%`, P95 `>2000 ms`, CPU `>85%`, container Mem `>85%`, `MemAvailable <1500 MiB`, or any restart):

| Concurrency | Total Req | `200` OK | `429` Limited | Non-429 Errors | Total RPS | P50 (ms) | P95 (ms) | P99 (ms) | Peak CPU | Min Free RAM |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 5 | 52,041 | 10,440 | 41,601 | 0 (0%) | 3,469 | 1.09 | 1.81 | 15.90 | 52.4% | 8,767 MiB |
| 10 | 63,316 | 12,664 | 50,652 | 0 (0%) | 4,221 | 1.59 | 3.47 | 16.50 | 55.8% | 8,745 MiB |
| 20 | 60,114 | 12,023 | 48,091 | 0 (0%) | 4,008 | 3.60 | 12.49 | 21.56 | 79.2% | 8,651 MiB |
| 40 | 60,791 | 12,189 | 48,602 | 0 (0%) | 4,053 | 7.68 | 22.76 | 33.45 | 57.9% | 8,683 MiB |
| 60 | 60,137 | 12,028 | 48,109 | 0 (0%) | 4,009 | 11.77 | 28.76 | 48.95 | 61.2% | 8,670 MiB |

- **Total requests:** `296,399` | **Errors:** `0` | **Stop conditions triggered:** `None`
- **Container snapshot during peak load:** `backend-blue` `86.87%` CPU / `217.3 MiB` (`14.15%`), `valhalla` `0.08%` CPU / `1.471 GiB` (`49.03%`), `postgres` `0.00%` CPU / `299.4 MiB` (`9.74%`).
- **Windows external HTTPS ramp (`5 s`/step):** c=2 (`130` OK, `4` 429, P50 `67.73 ms`), c=5 (`77` OK, `270` 429, P50 `67.42 ms`), c=10 (`76` OK, `570` 429, P50 `66.93 ms`).

---

## 8. Encrypted Off-Host Backups & Restoration Drill

- **Encryption:** `age` `1.1.1` asymmetric encryption. Public recipient stored in `/etc/yalla5roga/database.conf`; **private key saved solely off-host** at `<off-host-keys-dir>/yalla-backup.age.key` (restricted ACL, shredded from VM).
- **Off-host destination:** Cloudflare R2 private bucket `<private-r2-bucket>` under `backups/postgres/` (retention: `7` days local, `14` days R2).
- **Schedule:** `yalla-backup.timer` enabled (`daily 02:30 UTC`).
- **First live encrypted backup:** `backups/postgres/20261225T022621Z.dump.age` (`19,690,096` bytes) + `20261225T022621Z.age.sha256` (`92` bytes).
- **Tested restoration drill:** Downloaded both files back from R2 → ciphertext SHA-256 `OK` → decrypted via stdin using off-host private key → plaintext SHA-256 exact match (`b94bdcef5c9a8a1354eceb7acec77ee5e68d932017210a6712a90bf588b401b0`) → restored into scratch DB `drill_restore_20261225` (`108` TABLE DATA entries, `28` `_prisma_migrations`, `26,335` places, `1,176` branches, `74,865` catalog_changes) → dropped scratch DB and shredded temporary decrypted file.

---

## 9. Remaining Blockers & Follow-Up Recommendations

1. **Enable Google Sign-In toggle** in Firebase Console (`Build → Authentication → Sign-in method`) if Google login is required for launch (Web client ID and release SHA-1/SHA-256 are already in place).
2. **Download fresh `google-services.json`** locally if needed after enabling Google Sign-In (confirm OAuth client entries match `flutter/android/app/google-services.json`).
3. **Firebase Phone Auth quota:** Currently on Spark free tier (`10 SMS/day`, Egypt only). Plan Blaze or WhatsApp OTP fallback before public traffic.
4. **App Check:** Currently uninitialized (`APP_CHECK_MODE=monitor`). Register `com.example.yalla_5roga` with Play Integrity before enforcing App Check.
5. **Post-trial hosting decision before `Jan 19, 2027`:** Decide whether to upgrade to PAYG (`~€58.12–€62.07/mo` estimated) or migrate to an Always Free shape (e.g., `VM.Standard.A1.Flex` ARM64 if capacity opens).
6. **Back up off-host secrets securely:** Keep offline copies of `<off-host-keys-dir>/yalla5roga-release.jks`, `flutter/android/key.properties`, and `<off-host-keys-dir>/yalla-backup.age.key`.
7. **PostGIS cast optimization:** Ensure spatial queries use the indexed geometry/geography column expression rather than ad-hoc `(location)::geography` casts.
8. **Domain:** Using temporary `sslip.io` HTTPS hostname tied to the ephemeral IPv4 (`<production-api-host>`). Migrate to an owned custom domain (e.g., `api.yalla5roga.com`) when available and add it to Firebase Authorized Domains.

---

## 10. Final Signed `arm64-v8a` Production APK (Verified)

- **Build command:** `node scripts/flutter-android.mjs production apk` (**exit code `0`**)
- **APK path:** `flutter/build/app/outputs/flutter-apk/app-production-arm64-v8a-release.apk`
- **Size:** `49,966,099` bytes (`47.7 MB`)
- **APK SHA-256:** `d6ad562248e35abcac69f7f7722a950ba7598a7f0641aff342ce7974290c9e37`
- **Signer DN:** `CN=Yalla 5roga, O=Yalla 5roga, L=Cairo, C=EG`
- **Cert SHA-1 (registered in Firebase):** `87:98:d7:92:47:24:b8:ee:e4:a9:f2:7c:9b:52:ef:ce:15:69:44:31`
- **Cert SHA-256 (registered in Firebase):** `3c:a5:42:c2:98:19:d8:cc:76:4f:92:50:23:99:25:21:c6:42:64:a3:cd:b9:51:ef:7e:9c:60:f6:dd:3f:66:12`
- **Obfuscated symbols:** `<symbols-vault>/android/<build-id>`
- **Baked API origin:** `https://<production-api-host>` (`APP_ENV=production`, `API_TELEMETRY_SAMPLE=0.1`)
- **Graphify:** Incremental code graph updated (`17,688` nodes, `32,337` edges, `384` communities).
