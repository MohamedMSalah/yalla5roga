# Cairo Nightlife v2, Socket.IO Voice Notes & Foreground Notifications · Android 1.0.7 (9)

## Integrated Source

- **Release SHA:** `b50b44aa03ab3f793092777e614d5745e62504b5` (`origin/main`)
- **Merged work:**
  - `origin/main` (`d894322a`): PR #2 (README download links) and PR #3 (`709867e5`, Android 7–16 high-priority foreground notifications + `20261230120000_fcm_renderer_v3`).
  - `feature/cairo-nightlife-redesign` (`3ff321d5`): Cairo Nightlife v1 foundation, modular page widgets, outing name in chat header, and Socket.IO voice notes (`20261230000000_chat_voice_messages`).
  - `feature/cairo-nightlife-ui-structure` (`d946faf8`): Cairo Nightlife v2 design & structure alignment, unified `AddEditLocationPage` → `FirstLocationPage`, Step-1 `EditOutingPage` with locked outing name, redesigned Group Chats & Group Info, and removal of standalone `QuickMeetupPage`, `CatalogStatusPage`, and `OfflinePlacesPage`.
- **Machine-readable manifest:** [RELEASE_MANIFEST.json](RELEASE_MANIFEST.json)

## Oracle Cloud Production (`193.122.55.127`, `linux/amd64`)

- **SSH access:** Updated OCI NSG rule `A7D4EA` to `102.46.205.52/32` on TCP port 22 (ports 80/443 and egress unchanged).
- **Pre-change backup:** Encrypted PostgreSQL dump verified and uploaded to R2 (`backups/postgres/20261229T123439Z.dump.age`, 19,752,430 bytes, etag `aba7c3476af0cdc811f2614856a7d337`).
- **Rollback image:** `yalla5roga-backend:before-b50b44aa` / `recover-amd64` / `recover` → `sha256:68af54ffc302aa7e43978e5d31882a5edaac66fc45d87d44291fd5bbde388e7a`.
- **Images built natively on VPS from verified Git archive (`f961976e...3d8a`):**
  - Backend: `sha256:ab926a96320629348ac51e7d881143a9ada51dfe78b812e7253059aff2cd558e`
  - Migration: `sha256:361f48d219a076b263a9262015cfe14e0f2ca483614c61fd744f3538e87a1819`
- **Migrations:** Applied additive `20261230000000_chat_voice_messages` and `20261230120000_fcm_renderer_v3` via `/opt/yalla5roga/deploy/db/manage migrate-deploy` (**35/35** applied, 0 pending). Verified `chat_messages` columns and `ck_user_fcm_tokens_renderer_version CHECK (1, 2, 3)`.
- **Blue-Green cutover:** Promoted to `backend-green` (`:3001`, `WORKER_OWNER=OK`, `nginx -t` OK). PostgreSQL 18.7/PostGIS 3.6.4 and Valhalla 3.9.3 containers remained untouched (uptime since `2026-12-25`).
- **Live verification:** `/health/dependencies` HTTP 200 (all 13 dependencies `ready`/`configured`, all 8 jobs `failed: false`); Valhalla route (`200`, `248.819s`), matrix (`200`, `248s`), isochrone (`200`, 1 feature); HTTPS `/` `200`; Socket.IO polling `200`; anonymous `/api/users/cuser`, `/api/outings`, `/api/users/cuser/feedback` all `401`; `/api-docs` `404`; zero error/fatal log lines.

## Distribution (Existing Links & File IDs Preserved)

All 3 production split APKs (`1.0.7+9`) were built from `b50b44aa` and verified with signing cert `CN=Yalla 5roga, O=Yalla 5roga, L=Cairo, C=EG` (`3ca542c29819d8cc764f925023992521c64264a3cdb951ef7e9c60f6dd3f6612`).

| ABI | `versionCode` | Bytes | SHA-256 | Google Drive ID | GitHub Release Asset |
| --- | ---: | ---: | --- | --- | --- |
| `arm64-v8a` | 2009 | 50538571 | `453aae51f11d312c36b8f4c658d7faaf0062582dfd41f520812cd167f8962996` | `1r9LNRtlkiM_rpcy2_HDhlowlunHD-8IB` | [v1.0.7 arm64-v8a](https://github.com/MohamedMSalah/yalla5roga/releases/download/v1.0.7/Yalla5roga-v1.0.7-arm64-v8a.apk) |
| `armeabi-v7a` | 1009 | 43911347 | `451062f1a91b7abecb3abf310fd9fcb95ecb8bf0f549d06ef5d5ba07a7204a0a` | `1oAMwfyjjlwTKdTIQ-QMB5CcC59ZR23Jm` | [v1.0.7 armeabi-v7a](https://github.com/MohamedMSalah/yalla5roga/releases/download/v1.0.7/Yalla5roga-v1.0.7-armeabi-v7a.apk) |
| `x86_64` | 4009 | 53177795 | `e4e01c89b5147cbbed4c945b6da6ec838b7bd336274d64c1b57563e2ddcbecfc` | `1PJStBYmNUqsqE6_i013-Szdu3zOPQnWl` | [v1.0.7 x86_64](https://github.com/MohamedMSalah/yalla5roga/releases/download/v1.0.7/Yalla5roga-v1.0.7-x86_64.apk) |

All 3 Google Drive files kept `anyone:reader,user:owner` permissions, matching byte sizes, and anonymous HTTP `200` view links (folder HTTP `200`). All 3 GitHub Release `v1.0.7` assets matched exact byte sizes and SHA-256 digests.

## Documentation & Graphify

- Updated `DESIGN.md`, `README.md`, `docs/FLUTTER_ARCHITECTURE.md`, `docs/API_CONTRACTS.md`, `docs/BACKEND_ARCHITECTURE.md`, `docs/DATABASE_ARCHITECTURE.md`, `docs/USER_SCENARIOS.md`, and created `docs/tasks/cairo-nightlife-voice-and-v2.md`.
- Refreshed Graphify via `graphify update .`: **1,180 files, 18,246 nodes, 33,120 edges, 422 communities**. Verified `OutingChatVoiceController`, `AppAvatarStack`, and `GroupManagementCard` exist; `QuickMeetupPage`, `OfflinePlacesPage`, and `CatalogStatusPage` are absent.

## Verification & Remaining Gaps

- Backend: `tsc --noEmit` PASS, `prisma generate && tsc` PASS (410 JS modules), `prisma validate` PASS (placeholder URL), offline unit tests **30 pass / 0 fail / 1 skipped** (live DB test).
- Flutter: `flutter analyze --no-pub --no-fatal-infos` 0 errors/warnings in `lib/` (3 errors only in ignored legacy `test/` files); 10-file regression suite **112/112 PASS**.
- **Unverified:** Physical device runtime checks (live OTP, FCM delivery, voice recording/playback, map gestures, Light/Dark/RTL hardware inspection). Note: the APK installed on the connected Samsung phone earlier in this session was built before PR #3 foreground notifications were merged onto `main`.
