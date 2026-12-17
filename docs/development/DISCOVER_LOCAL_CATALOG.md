# Discover local catalog

## Current mobile path

The application factory selects nearby-only storage. PostgreSQL/PostGIS supplies the [compact API](../API_CONTRACTS.md#offline-place-catalog). Flutter reads retained SQLite rows first. It can then refresh from the backend. Missing location permission leaves saved results and online search available.

## Synchronization and storage

The initial defaults are 5 km, 5,000 nearby rows, 800 m movement and 100,000,000 bytes. These are configurable. Retained membership, suppressions and cursors commit together. Owner changes isolate account references. A bounded previous area can bridge a move. Browse results, clustered map cells and distant searches do not establish retention.

The SQLite page cap reserves room for the journal. Under pressure, checkpoint WAL, drop only previous-area membership, preserve current and user-linked rows, and compact reclaimable pages. Defer writes on insufficient headroom. Required user history takes priority over the cache target. The measured file total includes WAL, SHM and rollback journal sidecars. It excludes app binaries, tiles and images. See [measurements](../audit/egypt27/metro/README.md).

## Runtime map and image caching

Map screens initialize on demand independently of the catalog. MapLibre loads the visible style, tiles, sprites and glyphs and reuses eligible resources from its native ambient cache. `MAP_RUNTIME_CACHE_MIB` sets the ambient limit and defaults to 50 MiB. The old Settings download flow was removed. The native SDK can still read previously installed packs, and previously saved images remain eligible for reuse. OpenFreeMap permits ordinary interactive rendering and caching under its terms. The app uses no speculative area downloader. [OpenFreeMap terms](https://openfreemap.org/tos/)

An uncached area can show a lightweight map status or a local fallback style while place results and saved pins remain usable. Coverage depends on the resources the device already has. When connectivity returns, a failed style can reload independently of the catalog. Place images load on demand using bounded disk caches and fall back through the existing branch, brand and category artwork. Current directions, live review content and server mutations still depend on their services.

## Verification

Run Flutter host tests in `test/nearby_discovery_test.dart`. Use the `NEARBY_FIXTURE` Dart define to include a locally staged public API response. Test permissions, reconnects, process restarts and low disk on real devices before rollout. Follow the [API release procedure](../deployment/PLACES_API_CUTOVER.md).
