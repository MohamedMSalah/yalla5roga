# Yalla5roga v1.0.9 (Build 11) — Unified `AppMap` Platform & Discover Search Fix

- **Release Tag**: `v1.0.9`
- **Source Commit (`main`)**: `642c461f83d4c9eb91b03c9384f8bff02a462fc7`
- **Feature Branch**: `refactor/unified-map-platform-discover-cards` (`6b0539bb`, `33712dcc`, `4f2f3bdf`, `e34b1520`)
- **Superseded Branch Merged**: `feature/readme-apk-107` (`40a8836e`, merged via `-s ours`) — `git branch --no-merged main` is empty.
- **Application ID**: `com.example.yalla_5roga`
- **Date**: 2026-12-29

## Changes
1. **Discover search bottom-card UX & map focus**: Removed top `AtlasSuggestions` cards from `DiscoverHeader` so search results render exclusively in the main bottom `DiscoverPlaceCarousel`; tapping any bottom place card always focuses/zooms (`15.5–17.5`) the map onto the place while preserving the active search query.
2. **Unified configurable `AppMap` platform (ADR-033)**: Added `MapConfig`, `MapLayout` (`fullScreen`, `fullWidth`, `fixedSize`, `expandable`, `custom`), `MapShapesLayer`, expanded `MapFeatures` / `YallaMapFeatures` (`zoomControls`, `compass`, `scaleIndicator`, `gestures`, `polygons`, `locationTracking`, `loadingIndicator`, `homePreview`), lazy layer/listener initialization, and owner-guarded `AppMapController`. Migrated all 9 existing map screens to `MapConfig` / `MapLayout`.
3. **Documentation**: Added ADR-033, updated `CONTRIBUTING.md`, `docs/FLUTTER_ARCHITECTURE.md`, and `docs/MAP_DISCOVERY.md` with the mandatory `AppMap` rule. (`AGENTS.md` is matched by repo `.gitignore`, so written locally in both worktrees without force-adding.)
4. **Tests & Distribution**: `0` lib analyze errors/warnings, `93/93` Flutter tests passing across 14 map/Discover/Smart Meetup/location files, Graphify refreshed (`18,464` nodes, `33,378` edges, `434` communities), all 3 split APKs built, verified, uploaded to GitHub Release `v1.0.9`, and updated in place on Google Drive with zero duplicates.
5. **Physical Device Status**: `RKGYA00YY1W` was disconnected from ADB during `v1.0.9` verification; live on-device smoke testing for `v1.0.9` is pending reconnection.
