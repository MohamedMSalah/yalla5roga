# Yalla5roga v1.0.11+13 Release Report

## Summary

- **Version:** `1.0.11+13` (`versionCode` `1013` / `2013` / `4013`)
- **Main Merge Commit:** `1d2f37b41726ab3c96848aa4884479bfacea6141` (no-ff merge of `feature/smart-meetup-road-branching` at `625b7363e7b63021ede2e14f4da471582143239b`)
- **Previous Main:** `95f800360c8e43654a81d0328d0cf1fc54b4c4db`
- **Release Tag:** `v1.0.11`
- **Oracle Backend:** `yalla5roga-backend:v111-625b7363` (`sha256:15ed0db01d58d2f8e502eeaabfe3d4fbfe5ebbe9abf6c90c1c88c8ee`, `dirty=false`) on `backend-blue` (`127.0.0.1:3000`)
- **Rollback Image:** `yalla5roga-backend:before-v111` (`sha256:aba6a074...`, `v1.0.10`)

## Delivered Changes

1. **Smart Meetup Real Road-Network Branching Animation**
   - Backend: `MeetupRoadNetworkService` + `GET /api/smart-meetups/:sessionId/road-network` (authorized in `operations.meetup` inside `backend/src/middleware/route-policy.ts`) using live Valhalla `/route` and `/expansion` (`action: "isochrone"`), strict visibility filtering (`SELF`, `EXACT`, `APPROXIMATE` only), BFS connected-tree pruning, canonical segment deduplication, and 60s caching.
   - Flutter: `RoadNetworkBranchEngine`, `MeetupRoadNetwork` entity/model, stabilized two-phase fetch key (`initial` / `search:<id>`) in `MeetupReachabilityOverlay` (eliminating intermediate `searchId`/`batchId` cancel-storms), and glow/core layered MapLibre rendering in `ReachabilityMapLayer`.
2. **Group Card Unread Active-Outing Filter**
   - Backend `group-activity.datasource.ts` and Flutter `groups_list.dart` / `group_card.dart` restrict unread message counts and previews to active outings only (`draft`, `voting`, `confirmed` and not ended).
3. **Smart Meet Participants Widget Removal**
   - Removed the participants AppBar icon button and top participants status chip while preserving origin markers and readiness logic.

## Root Cause Found & Fixed During Live Verification

- Initial live testing on `RKGYA00YY1W` showed `ReachabilityMapLayer` installed cleanly with zero MapLibre errors, while both phone calls to `GET /api/smart-meetups/:sessionId/road-network` returned HTTP `404`.
- Cause: `"GET /api/smart-meetups/:sessionId/road-network"` was missing from `operations.meetup` in `backend/src/middleware/route-policy.ts`, so `sessionGate` returned `404 Route not found`.
- Fix: Added the route to `operations.meetup`, added regression tests in `backend/tests/meetup-road-network.test.ts` and `flutter/test/road_network_branch_engine_test.dart`, stabilized the two-phase fetch key, and gated diagnostic logs behind `kDebugMode`.

## Verification

- **Backend:** `pnpm exec tsc --noEmit` PASS; `validate-api-docs.ts` PASS (`217` operations matched); `meetup-road-network.test.ts` + `meetup-location-visibility.test.ts` + `valhalla.test.ts` `22/22` PASS (`1` skip).
- **Flutter:** `dart format` clean; `flutter analyze` `0` errors / `0` warnings (`2` pre-existing info lints in `yalla_map_view.dart`); 8 targeted test suites `55/55` PASS.
- **Oracle Cloud Blue-Green:** Deep health `backend: ok`, `valhalla: ok`, `infrastructure: ok`; public HTTPS checks `/` `200`, `/socket.io/` `200`, `/api-docs` `404`, `/road-network` `401 APP_CHECK_REQUIRED`.
- **Pre-deploy Backup:** `20261229T223942Z.dump.age` in R2 (`19,764,314` bytes, ETag `08b97ce1bc0678bca0aa890ed2089ce7`).
- **Physical Device (`RKGYA00YY1W`, `SM-A566B`, `arm64-v8a`, Android 17):** Verified Group Cards, Smart Meet ready screen (no participants widget), progressive real Cairo/Giza road branches along Salah Salem Street / Giza bridge approaches / Cairo–Asyout Agricultural Road, settled illumination on 9 recommended places, smooth pan gestures, venue pin tap opening `Pacific gym EG`, zero crashes, and zero debug log noise.
- **Graphify:** `graphify update .` rebuilt `18,717` nodes, `33,769` edges, `434` communities.

## Release Artifacts

### GitHub Release
- https://github.com/MohamedMSalah/yalla5roga/releases/tag/v1.0.11

### Google Drive (In-Place Updates Preserving File IDs & Links)
- Folder: https://drive.google.com/drive/folders/19yohCMPJr9UcoA8UvzYYcxw2-g-euy-W
- `arm64-v8a` (`1r9LNRtlkiM_rpcy2_HDhlowlunHD-8IB`): https://drive.google.com/file/d/1r9LNRtlkiM_rpcy2_HDhlowlunHD-8IB/view?usp=drivesdk
- `armeabi-v7a` (`1oAMwfyjjlwTKdTIQ-QMB5CcC59ZR23Jm`): https://drive.google.com/file/d/1oAMwfyjjlwTKdTIQ-QMB5CcC59ZR23Jm/view?usp=drivesdk
- `x86_64` (`1PJStBYmNUqsqE6_i013-Szdu3zOPQnWl`): https://drive.google.com/file/d/1PJStBYmNUqsqE6_i013-Szdu3zOPQnWl/view?usp=drivesdk

| APK | Version Code | Size (bytes) | SHA-256 | MD5 | HTTP |
| --- | ---: | ---: | --- | --- | ---: |
| `Yalla5roga-v1.0.11-arm64-v8a.apk` | `2013` | `50669427` | `a02da9848a9bef18ab27a8c3e915a529dae6514d2090ed168ebada8e995c7e24` | `6c800bd777c236daf148c9071c760525` | `200` |
| `Yalla5roga-v1.0.11-armeabi-v7a.apk` | `1013` | `43993051` | `671b448d199aa51fddb97d406deb6fa5d948c610b0091316c8b3f0c56a6544da` | `0beffa02165aeacd05a5d3228f9aee99` | `200` |
| `Yalla5roga-v1.0.11-x86_64.apk` | `4013` | `53308651` | `180babaf08fdf19e9ec682a3f7e0d02b4a76bcc47a6fa0521fe42cf5eb9afd32` | `815aac3c525e80b6f35f83356e3b15f0` | `200` |

Signing cert SHA-256: `3ca542c29819d8cc764f925023992521c64264a3cdb951ef7e9c60f6dd3f6612`

## Observed Limitations & Unrelated Findings

- The test group's quantized `APPROXIMATE` peer origin sits in/near the Nile, so Valhalla returned no car route from that quantized cell (no routes were fabricated).
- **Unrelated pre-existing production log error:** `POST /api/outings/:outingId/messages` logged repeated HTTP `500` `PrismaClientUnknownRequestError` on `chat_messages.create` (account `d87c050a2862142daa218c93`). `chat.datasource.ts` was not modified in `v1.0.11`.
