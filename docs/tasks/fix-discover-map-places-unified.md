# Task: Fix Discover map places & unify AppMap widget

- **Branch**: `fix/discover-map-places-unified` (branched from local `main` at `b50b44aa`)
- **Worktree**: `.fix-discover-map`

## Changes
1. Added `flutter/lib/core/maps/yalla_map_features.dart` (`YallaMapFeatures`) with explicit boolean toggles and named presets (`discover`, `outingPicker`, `smartMeetup`, `placePreview`, `locationPicker`).
2. Updated `flutter/lib/core/maps/landmark_layer.dart` to accept `showLandmarks`, `showRegions`, `belowLayerId`, and `regionsBelowLayerId` so atlas layers are optional, safely anchored when `places == false`, and ordered below `yalla-pins` when `places == true`. Also changed `LandmarkLayer.image` to cache decoded `Uint8List` bytes (with `_pending` deduplication) instead of zone-bound `Future<Uint8List>` instances so repeated map mounts across async zones/tests never stall and transient errors do not poison the cache.
3. Updated `flutter/lib/core/widgets/yalla_map_view.dart` to honor `YallaMapFeatures` (with legacy fallback when `features == null`), serialize atlas installation inside `_work`, keep selected pins on `yalla-selected` regardless of atlas/viewport state, and gate hit-test layers and overlays cleanly.
4. Implemented `AppMap` in `flutter/lib/core/widgets/app_map.dart` as the single-source configurable map widget (wrapping `YallaMapView` and optional `PersonalLocationsMap`) and migrated all 9 app call sites:
   - `discover_map_view.dart` (also removed stale `_inputs`/`_mapBuilder` closure memoization)
   - `discover_map_panel.dart`
   - `place_overview.dart`
   - `create_outing_location_step.dart`
   - `outing_location_map.dart`
   - `smart_meetup_map_canvas.dart`
   - `saved_location_map_page.dart`
   - `first_location_map.dart`
   - `saved_location_editor_map.dart`
5. Updated `DiscoverMapProvider` and `_NearbyCatalog` so `focusedMapPlace` always highlights the selected place and in-viewport places are prioritized ahead of 20%-buffer places before caps.
6. Added `flutter/test/unified_map_discover_test.dart` covering Discover GeoJSON/clustering/prioritization/selection/atlas z-order and `AppMap` feature-toggle matrix cases.

## Verification
- `dart format --output=none --set-exit-if-changed` across all 16 modified/new Dart files: **PASS** (16 files, 0 changed).
- `flutter analyze --no-pub`: **0 errors, 0 warnings** (61 pre-existing `info` notices only; note one pre-existing `unnecessary_import` info in `create_outing_location_step.dart`).
- `flutter test --no-pub test/unified_map_discover_test.dart`: **PASS** (`+4: All tests passed!` in 2s).
- `graphify-out/`: not present in `.fix-discover-map`, so no Graphify snapshot update was run.
- **Unverified**: On-device Android `productionRelease` visual rendering was **not** run because no device is connected via USB.
