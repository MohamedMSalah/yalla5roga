# Discover viewport pagination

## Changes

The previous Discover carousel used an already-capped marker response as its first card page. It stopped at 160 cards, used `OFFSET` to continue beyond the viewport, and widened the search to the catalog. A card swipe used the same camera-focus path as an explicit selection. These behaviors coupled scroll and camera state and limited browsing even when more rows were installed locally.

Installed-catalog Discover now queries SQLite separately for cards and markers. A card page uses a keyset ending in the unique place ID and carries the catalog generation, revision and local rating revision. Ordinary city browsing starts in the center of a larger viewport, then covers the rest of the viewport. Beyond that boundary, disjoint rings extend the search in steps up to a 30 km margin. An explicitly selected governorate, area or brand can contribute additional matches outside those rings. Cards label off-screen places in English and Arabic.

Discover starts with 20 cards, prefetches with five remaining and retains five pages. Each logical page leaves one cursor checkpoint when evicted, so scrolling backward restores its original card positions. An explicit map selection can resolve a card by its ID while the remaining cached pages keep their order. Card swipes update the highlight layer. Explicit selection can move the camera to an off-screen venue. Camera idle uses a 400 ms debounce and keeps the previous result visible during replacement.

Markers use a 20% buffer. Regional and city map reads first find a selectable representative per grid cell. Native MapLibre clustering groups these representatives. Street zoom uses a bounded set of individual markers. The highlighted venue can use the selection layer even when it sits outside the representative set. The carousel uses its own listener for page changes and restores.

The existing catalog ingestion, synchronization and image caches remain the owning paths. SQLite projects the card summary before returning rows, with a bounded decoding fallback where JSON extraction is unavailable. The summary omits galleries, reviews, hours and prices. Branch availability uses one grouped lookup for brands in the returned page. Bookmarks use the existing account cache. The default app image cache and existing decode-size hints cover lazily built thumbnails.

## Source files

| Area | Files |
| --- | --- |
| SQLite | [Places catalog browsing](../../flutter/lib/features/discover/data/datasources/places_catalog_browse.dart), [shared catalog query](../../flutter/lib/features/discover/data/datasources/places_catalog_query.dart), [local store](../../flutter/lib/features/discover/data/datasources/places_local_store.dart) |
| Read contracts and bounds | [Repository contract](../../flutter/lib/features/discover/domain/repositories/discover_repository.dart), [repository implementation](../../flutter/lib/features/discover/data/repositories/discover_repository_impl.dart), [viewport geometry](../../flutter/lib/features/discover/domain/entities/discover_viewport.dart) |
| Provider and UI | [Card pager](../../flutter/lib/features/discover/presentation/providers/discover_card_pager.dart), [Discover provider](../../flutter/lib/features/discover/presentation/providers/discover_map_provider.dart), [Discover page](../../flutter/lib/features/discover/presentation/pages/discover_page.dart), [carousel](../../flutter/lib/features/discover/presentation/widgets/discover_place_carousel.dart), [card](../../flutter/lib/features/discover/presentation/widgets/discover_place_card.dart), [map adapter](../../flutter/lib/features/discover/presentation/widgets/discover_map_view.dart), [localized text](../../flutter/lib/core/localization/l10n.dart) |
| Map selection | [Selection model](../../flutter/lib/core/maps/yalla_map_place_selection.dart), [marker projection](../../flutter/lib/core/maps/yalla_map_markers.dart), [MapLibre widget](../../flutter/lib/core/widgets/yalla_map_view.dart) |
| Verification | [SQLite pagination test](../../flutter/test/discover_viewport_pagination_test.dart), [provider tests](../../flutter/test/discover_local_browsing_test.dart), [offline integration scenario](../../flutter/integration_test/discover_catalog_offline_test.dart), [Profile driver](../../flutter/test_driver/discover_catalog_driver.dart), [benchmark](../../flutter/test/discover_viewport_benchmark_test.dart) |

## SQLite execution plans

| Path | EXPLAIN QUERY PLAN observations |
| --- | --- |
| City and street card head and continuation | R*Tree virtual-table range scan, integer rowid lookups into `catalog` and `catalog_index`, and a temporary B-tree to order computed rank keys. The continuation filters by the key tuple before the limit. |
| Combined filters | Spatial and rowid lookups with a covering `catalog_vibe_row` lookup for the matching relationship. The computed ordering retains a temporary B-tree. |
| Regional card head and continuation | `sqlite_autoindex_catalog_1 (kind=?)` for the head, followed by `sqlite_autoindex_catalog_1 (kind=? AND id>?)` for continuation. Each rating tier has its own ID seek. The captured plans had no ordering sort. |
| Marker representatives | Constant grid rows drive a correlated cell lookup. Each lookup scans the R*Tree with four range constraints and reads matching catalog rows by integer rowid. |
| Text candidates | Strong matches use the covering `catalog_token_row` index. Fuzzy retrieval seeks the token and gram primary keys. R*Tree bounds restrict membership. The fuzzy path uses temporary B-trees for grouping and ranking. |

The implementation reuses the existing R*Tree and relational indexes. The local schema and installed index storage require no new index. Ordering by computed proximity can still visit and sort a dense result scope. [SQLite query plan guide](https://www.sqlite.org/eqp.html)

## Verification data

The host benchmark compares the old query shape and the new query shape using the same isolated SQLite database at each scale. The seeded fixtures use 27 Egyptian city centers, urban concentration, bilingual names, category and vibe postings, rating distributions, and image and gallery fields. They are synthetic workloads. The reported latency covers the Flutter SQLite worker, matching where applicable and returned row decoding. Run it with:

```powershell
$env:DISCOVER_BENCHMARK_DIR = 'D:/path/to/a/disposable/benchmark-directory'
flutter test --no-pub --concurrency=1 --dart-define=DISCOVER_VIEWPORT_BENCHMARK=true test/discover_viewport_benchmark_test.dart
```

The legacy initial read asks for 256 map/card records. Its continuation number is the cost of the legacy SQLite OFFSET shape at offset 160. Initial swipes previously reused the marker batch in memory until it was exhausted. The new continuation number measures SQLite keyset retrieval. Both use the same fixture and run in the same process. A 500,000-place fixture tests the reader on a prebuilt database. The v1 snapshot publisher and default client installation still have a 250,000-record limit, and distribution at this scale needs its own storage and import validation. [Current installation limits](../development/DISCOVER_LOCAL_CATALOG.md#release-requirements)

### Host query P95

Each cell shows the previous and current path in milliseconds. The 10,000 and 50,000 runs used the default SQLite settings and nine measured samples per workload. The larger runs used six samples per workload on the same host with a 64 MiB SQLite cache and a 1.5 GiB file mapping for both sides. These settings are benchmark options. Warm-up queries are excluded. On the default-cache large run, the Windows data drive reported roughly 6–16 ms per physical read. The 500,000-place comparison ran from the Windows system drive. Compare the two values within a row.

| Places | First page ≤ 50 | Continuation ≤ 50 | Filters ≤ 30 | Marker viewport ≤ 50 | Search ≤ 100 | Fuzzy ≤ 100 |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 10,000 | 25.6 → 7.7 | 15.8 → 7.7 | 13.2 → 24.0 | 25.6 → 11.8 | 69.9 → 55.4 | 54.1 → 65.4 |
| 50,000 | 87.4 → 22.6 | 52.3 → 21.8 | 45.4 → 89.2 | 87.4 → 11.3 | 67.7 → 95.3 | 175.8 → 177.4 |
| 100,000 | 93.0 → 12.8 | 53.2 → 12.3 | 40.7 → 9.4 | 93.0 → 9.5 | 111.6 → 170.7 | 410.9 → 384.5 |
| 250,000 | 136.0 → 17.7 | 90.7 → 17.1 | 64.6 → 14.0 | 136.0 → 6.5 | 186.5 → 22.2 | 916.9 → 301.0 |
| 500,000 | 503.7 → 33.2 | 185.4 → 30.8 | 134.3 → 20.4 | 503.7 → 8.4 | 254.0 → 34.8 | 1396.2 → 465.0 |

First-page, continuation, and marker viewport queries met their targets at all five sizes. The 50,000-place combined-filter run missed its target. Combined filters may need a second spatial query when the center returns fewer than 20 matches, and computed proximity still sorts with a temporary B-tree. The 100,000-place text workload missed the search target. Fuzzy search exceeded 100 ms at every size above 10,000 as SQLite grouped postings and Dart validated candidates. At 500,000 places, the nationwide ID seek measured 3.3 ms for the first page and 3.7 ms for its continuation.

The 500,000-place fixture occupied 1,329,700,864 bytes on disk. The existing R*Tree accounted for 28,512,256 bytes.

### Retention and network

- The 1,050-place regression kept the public card cache at or below 100 models and restored earlier page positions from SQLite. One small cursor checkpoint remains per visited page. The previous carousel capped cards at 160 and based them on the marker pool.
- At 500,000 places the largest serialized initial SQL response dropped from 132,453 bytes for 256 legacy rows to 13,541 bytes for 20 projected card rows. The independent marker response peaked at 49,479 bytes for 217 representatives. These counts measure result volume. The host benchmark mixes old and new workloads and retains OS-mapped pages, so its RSS snapshots do not show isolated application heap usage.
- The previous installed-catalog route used SQLite for ordinary browsing and produced zero Places data calls in the complete-catalog fixture. The new route uses SQLite for viewport reads, continuation, and marker-to-card resolution. Catalog synchronization, uncached map tiles and imagery, and explicit detail or account actions have their own request paths.

### Verification

The 46 focused Flutter tests cover over 1,000 places, duplicate page requests and IDs, concurrent prefetch and backward restoration, empty and failed reads, rapid camera changes, filter and search invalidation, wrapped spatial bounds, catalog revisions, and English and Arabic card layout. Focused analysis found zero errors and warnings. Whole-app analysis also identified pre-existing Smart Meetup test errors, including a missing `meetup_map_route_provider.dart` and references to obsolete routing-stage constants.

### Galaxy A56 Profile run

The offline integration scenario passed on the Samsung Galaxy A56 (Android 17) in Flutter Profile mode. A disposable APK used a separate application ID. The test used a 160-place SQLite fixture, an offline network dependency, and an HTTP interceptor. It completed 24 scripted swipes, paged to 160 cards, showed a result outside the viewport, resolved an unpaginated marker, restored an evicted page at its original index, reactivated the provider, and applied a combined category and text search. It recorded zero remote Places requests.

Flutter reported 429 frames. P95 build time was 19.2 ms and P95 raster time was 9.8 ms. At the 16.7 ms budget for 60 Hz, 28 build frames and 0 raster frames exceeded their budget. The carousel therefore still had occasional slow build frames. The measurement covered the carousel with the live SQLite/provider path. The full native MapLibre renderer, uncached venue photos, and a longer device soak are separate performance work.

The device process RSS read 243.7 MiB before swiping and 244.4 MiB after paging through the fixture, a change of 0.7 MiB. The card cache held 100 models at the end of scrolling. These are two process RSS samples from the Profile run.

## Remaining scalability work

Dense distance-ordering and text candidate plans still use temporary B-trees. The fuzzy path can read many postings and score many candidates before it finds enough matches. A follow-up should measure geographically scoped postings or a disk-backed result cache keyed by search, filters and catalog revision. Separately profile large installed catalogs on Android and validate the snapshot limits and device storage budget before publishing more than 250,000 records.
