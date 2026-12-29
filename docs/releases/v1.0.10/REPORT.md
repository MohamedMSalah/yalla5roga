# Yalla5roga v1.0.10 (Build 12) — Voice Notes Reliability, Discover Landmarks & Message Cards v2

- **Release Tag**: `v1.0.10`
- **Release Source Commit (`main` / deployed backend / APK build)**: `4c32813ee1b95d9a9be51405a47e28e01d90a760`
- **Merged Feature Branches** (both from `c8a5e3e2` and now deleted after clean merge):
  1. `feature/voice-notes-reliability` (`a067b7f2`) -> merge commit `34fcf335`
  2. `feature/discover-and-message-cards-v2` (`df4b8ba1`) -> merge commit `ca59801d`
- **Application ID**: `com.example.yalla_5roga`
- **Date**: 2026-12-29

## Highlights
1. **Voice Notes Reliability (`a067b7f2`)**: Hardened recording, upload/confirmation, Socket.IO delivery, LRU disk cache (`ChatVoiceAudioCache`), retry queue, audio interruption handling, and playback error recovery. Documented in [VOICE_NOTES.md](../../VOICE_NOTES.md).
2. **Discover Landmarks & Message Cards v2 (`df4b8ba1`)**: Group member avatars and latest message previews (`GroupCard`), stacked expandable `ChatNotificationCard`, Discover landmark details with **Create Outing Here** CTA, and full Arabic RTL / English localization parity (`l10n.dart` auto-merged cleanly with zero conflicts).
3. **Fixes**:
   - Added missing `Settings` tag to `backend/src/config/swagger.ts` so `validate-api-docs.ts` passes all `216` operations.
   - Fixed infinite shimmer regression on `NotificationsList` when signed out by adding `NotificationsProvider.isHydrating`.

## Oracle Cloud Production Deployment (Blue-Green)
- **Host / Origin**: `193.122.55.127` / `https://193-122-55-127.sslip.io`
- **Pre-deploy Database Backup**: `20261229T220836Z.dump` (`19,758,150` bytes, `2,047` `pg_restore` entries, SHA-256 `d14bb808b9ce18ac30c59d0081df019597c68c6287ee4acbc73f2adbc6509304`), encrypted `.dump.age` uploaded to R2 (`backups/postgres/20261229T220836Z.dump.age`), and local copy SHA-256 verified.
- **Database Migrations**: Self-hosted PostgreSQL `18.7` + PostGIS `3.6.4`; `36` applied, `0` pending, `0` new migrations required.
- **Image Built & Deployed**: `sha256:aba6a0740b898231baff0ecaf52156d3ec741715716206009b313ade0c9cc05a` (`rev=4c32813ee1b95d9a9be51405a47e28e01d90a760`, `dirty=false`).
- **Slot Cutover**: `backend-blue` (`127.0.0.1:3000`) -> `backend-green` (`127.0.0.1:3001`), health/deep probes all `ok: true` (`backend`, `valhalla`, `infrastructure`).
- **Rollback Ready**: Previous image `sha256:f5be8ca08005d2963669cfc277bf02a141ab892abe00e50ccec1b13cce8e429b` (`c89a35d`) retained under tags `yalla5roga-backend:before-4c32813e`, `:recover`, and `:recover-amd64`.
- **Startup Log Note**: Startup logged `SERVER DEGRADED` at `405ms` (`backend/src/server.ts:279` checks `r2_private === "ready"` within a 2.5s window), while `/health/ready` returned `200 {"success":true,"status":"ready"}`, `yalla5roga-status` passed all checks, and live production traffic succeeded. Worth verifying R2 credentials/probe latency in a follow-up check if voice note uploads fail.

## Verification & Distribution
- **Backend**: `typecheck` PASS, `build` PASS, OpenAPI `216` ops PASS, Prisma validate PASS, `98/98` targeted PASS (`3` skipped), `578/578` offline PASS (`51` skipped).
- **Flutter**: `flutter analyze --no-pub lib` `0` errors / `0` warnings (`61` pre-existing info), `6/6` notification regression tests PASS, `665` passed / `3` skipped / `16` pre-existing failures (`0` new regressions).
- **Graphify**: Refreshed on `main` (`18,616` nodes, `33,601` edges, `433` communities; all 8 feature symbols verified present).
- **GitHub Release**: [`v1.0.10`](https://github.com/MohamedMSalah/yalla5roga/releases/tag/v1.0.10) — all 3 APKs uploaded, SHA-256 digests matched, and direct download URLs verified `HTTP 200`.
- **Google Drive**: Updated all 3 existing file IDs in-place (zero duplicates, `anyone:reader` + `user:owner` preserved, `HTTP 200` + matching `Content-Length`).
- **Physical Device (`RKGYA00YY1W`, `SM-A566B`, Android 17)**: Installed `v1.0.10` (`versionCode=2012`), confirmed Home Cairo Nightlife v2 UI, live `[OutingChatSocket] connected`, live `GET /api/places/recommendations` `200`, Smart Meet unified `AppMap` rendering `9 places found` + participants sheet, and zero crashes in `logcat`. Automated taps were paused because the device was actively in use; Discover landmark sheet, Groups cards, Notifications card, Arabic RTL toggle, and live voice-note record/send/delete remain for quick manual spot-check (and two-device acceptance is not claimed since only one physical phone is connected).
