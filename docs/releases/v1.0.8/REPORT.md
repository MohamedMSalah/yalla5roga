# Yalla5roga v1.0.8 (Build 10) — Production Release Report

- **Release Tag**: `v1.0.8`
- **Source Commit (`main`)**: `c89a35dbea77b8223041158ec1411c8db54e868b`
- **Feature Branch**: `feature/discover-map-smart-meetup` (`3f387678`, `c1530839`, `35387678`)
- **Application ID**: `com.example.yalla_5roga`
- **Date**: 2026-12-29

## Summary
1. **Discover Map Fixes**: Fixed missing places on launch by restoring camera/bounds only (clearing stale persisted filters, search text, and region locks), seeding initial viewport bounds without gating on `hasLocalCatalog`, scaling/centering cluster count labels for high-DPI Android (`spriteRatio > 1`), auto-framing search results, pinning active filter chips next to `All`, clearing stale region locks on manual pan, and resetting stale rating-unavailable banners.
2. **Smart Meetup Refactor**: Eliminated separate Starting Location and consent-gate dependencies by making **My Locations** (`saved_locations`) default the single source of truth for both the current user and group members. Added automatic recovery to the earliest valid non-private saved location while preserving strict fail-closed privacy (`private`, per-group overrides, group exclusions). Applied additive migration `20261231000000_smart_meetup_default_location_routing` updating `v2_routing_allowed(participant uuid)`.
3. **Production Deployment**: Executed Blue-Green cutover on Oracle Cloud (`193.122.55.127`) from `backend-green :3001` (`ab926a963206`) to `backend-blue :3000` (`f5be8ca08005`) after verifying backup `20261229T174821Z.dump` on VPS, local PC, and R2.
4. **Distribution**: Built and verified all 3 production split APKs (`arm64-v8a` `2010`, `armeabi-v7a` `1010`, `x86_64` `4010`), verified live on Samsung Galaxy A56 (`RKGYA00YY1W`), published GitHub Release `v1.0.8`, and updated all 3 existing Google Drive file IDs in place with zero duplicates.
