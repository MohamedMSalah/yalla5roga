# Discover Map Place Pins Fix & Unified `AppMap` Widget · Android 1.0.7 (9)

## Integrated Source

- **Release SHA:** `609de82a5080204b9e0dd8958ca0ae335b998529` (`origin/main`)
- **Merged branch:** `fix/discover-map-places-unified` (`e1f70b90`) onto `main` (`4fa95bbe`)
- **Scope:**
  - Added single-source configurable `AppMap` (`flutter/lib/core/widgets/app_map.dart`) with explicit `YallaMapFeatures` toggles and presets (`discover`, `outingPicker`, `smartMeetup`, `placePreview`, `locationPicker`), migrating all 9 map call sites across the app.
  - Fixed Discover map pin rendering, clustering alignment (`compactPins: false`, `clusterRadius: 48`, `clusterMaxZoom: 13`), serialized atlas installation inside `YallaMapView._work`, outside-viewport selection highlighting (`yalla-selected` / `focusedMapPlace`), in-viewport prioritization ahead of 20%-buffer rows, and `LandmarkLayer.image` byte caching.
- **Machine-readable manifest:** [RELEASE_MANIFEST.json](RELEASE_MANIFEST.json)

## Oracle Cloud Server (`193.122.55.127`)

- **Unchanged:** Zero backend, Prisma/database, or Valhalla changes were introduced. Production remains on `b50b44aa` (`backend-green`, live root HTTP `200`).

## Distribution (`v1.0.7` In-Place Update)

All 3 production split APKs (`1.0.7+9`) were rebuilt from `609de82a` and verified with `apksigner.bat` (`CN=Yalla 5roga, O=Yalla 5roga, L=Cairo, C=EG`, SHA-256 `3ca542c29819d8cc764f925023992521c64264a3cdb951ef7e9c60f6dd3f6612`).

| ABI | `versionCode` | Bytes | SHA-256 | GitHub Release `v1.0.7` | Google Drive (existing file ID) |
| --- | ---: | ---: | --- | --- | --- |
| `arm64-v8a` | 2009 | 50604107 | `449c55764dcc49a5d6d31f23de58b1f132af6710b25aa34140020693d43001fb` | Updated & verified (`15:50:43Z`) | Updated & verified (`16:48:10Z`, `anyone:reader`) |
| `armeabi-v7a` | 1009 | 43927731 | `75a5da23e9600c280d598fe6bb5fb739fb3a12a3cf7f1f1e9740cced33c43385` | Updated & verified (`15:50:39Z`) | Pending (`403 RATE_LIMIT_EXCEEDED` on shared OAuth project `282635748054`) |
| `x86_64` | 4009 | 53177795 | `c891c2401a3158cb2db1043e21a771e7e81570ae061f349b900492db12f6f1cc` | Updated & verified (`15:51:03Z`) | Pending (`403 RATE_LIMIT_EXCEEDED` on shared OAuth project `282635748054`) |

## Documentation & Graphify

- Updated `docs/MAP_DISCOVERY.md`, `docs/FLUTTER_ARCHITECTURE.md`, `docs/SYSTEM_DESIGN.md`, `docs/USER_SCENARIOS.md`, and `docs/tasks/fix-discover-map-places-unified.md`.
- Refreshed Graphify via `graphify update .`: **1,181 files, 18,326 nodes, 33,184 edges, 437 communities** (verified `AppMap` and `YallaMapFeatures` in `graphify-out/graph.json`).

## Verification & Remaining Gaps

- `dart format --output=none --set-exit-if-changed` (16 Dart files): **PASS** (`0 changed`).
- `flutter analyze --no-pub --no-fatal-infos`: **0 errors, 0 warnings in `lib/`** (3 pre-existing errors only in ignored legacy `test/` files).
- `flutter test --no-pub test/unified_map_discover_test.dart`: **4/4 PASS**.
- **Unverified / Pending:**
  - On-device Android `productionRelease` visual rendering was not run because no device is connected via USB.
  - Google Drive in-place updates for `armeabi-v7a` (`1oAMwfyjjlwTKdTIQ-QMB5CcC59ZR23Jm`) and `x86_64` (`1PJStBYmNUqsqE6_i013-Szdu3zOPQnWl`) are pending retry once the Google Drive API per-minute quota clears.
