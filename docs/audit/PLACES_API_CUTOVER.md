# Places API and complete source import

The [27-governorate continuation](egypt27/README.md) supersedes the baseline figures below and records the accepted local clone, personal retention changes, coverage gaps and deployment gates.

17 December 2026 · Isolated PostgreSQL 18/PostGIS · Release on hold

**625,420 source observations are in PostgreSQL.** The source set contains geographic features, multiple reports of the same business, ineligible activities and records without a known activity. The public application view contains **8,999 distinct venues**, limited to Cairo, Giza and Alexandria in this copy. The API supports nationwide queries wherever approved coverage exists. Do not describe the source count as nationwide venue coverage.

[Retirement receipt and API release procedure](../deployment/PLACES_API_CUTOVER.md) · [Exact object list](PLACES_R2_INVENTORY.json) · [Database replay](../deployment/PLACES_COMPACT_RELEASE.md)

## Database contents

The older 609,803 observation baseline is superseded by the December inputs. The new private table `compact_audit.observations` stores release and source identity, evidence digest and line, names, coordinates, brand, original token, classification, decision and reason. It occupies 272 MiB including indexes on this host. Only the isolated role has been used. No API reads this table. PostgreSQL loaded it in a transaction. The second 625,420-row replay matched all rows and inserted none. The supplementary IDs had zero overlap with the current OSM IDs.

| Input | Eligible | Review | Excluded | Total |
| --- | ---: | ---: | ---: | ---: |
| OSM | 7,146 | 5,158 | 274,142 | 286,446 |
| Supplement | 0 | 6,506 | 8,395 | 14,901 |
| Overture | 31,213 | 49,793 | 243,067 | 324,073 |
| Total | 38,359 | 61,457 | 525,604 | 625,420 |

61,287 rows have an outing category, 535,296 retain their source type, and 28,837 have an explicit unclassified reason. There are 1,444 classification labels including 212,725 residential road labels under one source type. All 9,410 canonical rows have a category. The public view spans 34 categories, led by 3,010 restaurants, 2,240 cafés and 866 sports centers. Geographic uncertainty still blocks 22,795 otherwise eligible observations. [Previous reconciliation and exclusions](PLACES_COMPACT_COUNTS.md) apply before branch assignment. GeoNames and other identity leads remain separate review material.

The branch view groups distinct coordinates by category and brand or normalized name. There are 320 brand groups and 5,536 name groups. Groups can overlap. Shared names by themselves remain candidates. The isolated writer uses the existing resolver, exact normalized names, a common country and category group, multiple matching explicit brand reports or an existing brand in that group. It skips conflicting matches, manual assignments and locations with a same-brand candidate within 100 m. That threshold is conservative and can hold separate stores in a mall. Source labels can still be wrong. Review these proposed links before release.

- 558 links added to existing venue IDs, comprising 281 explicit brand and name matches and 277 corroborated exact names. No original IDs disappeared, no existing brand assignments changed and no new link was within 100 m of another same-brand location. Repeating the reconciliation added zero.
- There are now 701 branded venues across 98 brands. 683 are under 80 multi-location brands. A branch is a separate place sharing a brand ID. No fabricated branch labels or merged IDs.
- The pre-branch dump, full source CSV, category-counts.csv, API samples and logs are private under `backend/.places-data/national-pilot/compact/`. The final `places-api-dec17.dump` is 69,219,708 bytes with SHA-256 `6b22bdbcb3e5ebdd273c44310cf98a51f1569c4c165f5b2172f0d444ae691c59`. A transactional restore into yalla_test_api_restore_1217 confirmed all four counts at revision 14669. The final temporary suppression and restoration advanced yalla_test_compact to 14673. Zero test holds remained.
- Reproduce with [cohort export](../../backend/scripts/places-cohort.py), [guarded COPY](../../backend/scripts/places-observations.sql) and [branch resolution](../../backend/scripts/places-branches.mjs) following the database replay instructions. Use a fresh clone if input changes. Do not import the private schema into the live app.

## Read path

- [Express](../../backend/src/routes/places/place.catalog.routes.ts) registers POST /api/places/compact in the public catalogue policy behind API rate limiting and App Check configuration. /compact/history requires session authentication. The shared production limiter is 300 requests per IP per minute. The [service](../../backend/src/services/places/compact-discovery.ts) bounds radii, row counts, cells, query length and filters. Spatial candidates use the GiST index and an exact geography distance. An inspected Cairo plan used places_location_idx. The existing search migration provides trigram indexing. Existing version, changes, nearby, GeoJSON, list and brand endpoints remain.
- Cursor state is in-process. Public scopes store ID fingerprints for up to 32 bases, private scopes up to 64, expiring after 24 hours. Eviction, restart, an unknown cursor or changed scope forces a bounded refresh. A changed revision recomputes the local membership before diffing. No durable server change feed is needed for the new client. A multi-instance deployment can reset more frequently and needs load testing.
- [Flutter sync](../../flutter/lib/features/discover/data/repositories/nearby_catalog.dart) rounds current fixes, checks approximately 0.007° latitude or 0.008° longitude movement and refreshes on freshness, foreground, recovery, notification and explicit demand. No fresh fix means no new nearby request. Available retained data, history and online manual discovery remain usable. Default freshness is 15 minutes. Ordinary failures back off from 15 seconds to 8 minutes. Force bypasses the delay.
- [SQLite](../../flutter/lib/features/discover/data/datasources/retained_places.dart) holds one row per ID with separate nearby, outing and visited flags. Only accepted past outings qualify, with GPS or approved manual arrival for visits. Keep the latest 1,000 distinct history places. Hidden history retains only identity and reasons locally. Account changes clear the prior subset. A new area commits before the old one disappears. Prior nearby rows may survive up to six hours when revision and headroom allow, within the shared cap. Expired rows are filtered and swept during refresh. History and nearby have independent transactions and cursors. An unavailable history API can delay historical suppression updates.
- The 100,000,000-byte target includes the origin database and WAL, SHM and rollback journal. The page ceiling reserves space for sidecars. SQLite checkpointing follows successful writes. The legacy migration clears disposable catalogue data and stages while preserving separately stored private pins. It does not remove the user's outing records. Tile cache, image cache and operating-system transient files are separate. A storage failure leaves the old revision usable. The target is not a guaranteed peak under disk pressure.
- [Map cache](../../flutter/lib/features/discover/data/datasources/discovery_cells.dart) batches up to 12 cells, uses at most two spare slots for directional prefetch, serializes requests and skips obsolete queued work. Completed cells stay in RAM for 45 seconds, up to 192 entries and an estimated 15 MB. The server shares in-flight requests and caches revision-scoped cells for 60 seconds within an estimated 16 MB. The map clusters locally. A dense cell or search returns a limit indicator at 160 rows. Refine the search or zoom for more. Offline search uses retained rows. An offline banner, settings coverage notice and paged list support missing map tiles. No distant viewport is persisted by the active nearby path.

## Measurements and verification

Loopback Express including application middleware, 20 sequential samples per row on this host. p50 and p95 are measured milliseconds, including response decoding. Head reads and spatial/search queries are service counters, not all PostgreSQL operations.

| Request | Rows | JSON bytes | p50 | p95 | Head reads | Data queries |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Cairo nearby reset | 1,299 | 645,682 | 85.58 | 346.03 | 40 | 20 |
| Unchanged nearby cursor | 0 | 182 | 2.45 | 3.23 | 20 | 0 |
| Two map cells | 320 | 157,937 | 7.99 | 41.40 | 20 | 2 |
| متحف | 44 | 23,717 | 13.89 | 191.27 | 20 | 20 |
| coffee | 160 | 78,062 | 25.84 | 32.54 | 20 | 20 |

The two-cell run had 38 cache hits. Both text searches returned three governorates. A separate assertion supplied bounds outside the results. A forced one-row radius page signalled truncation. The highest sampled Node RSS was 277,057,536 bytes including the server and loopback client. Search and reset tail latency need production-scale investigation. These results cover 8,999 visible venues. There is no performance evidence for 625,420 public venues or a hosted network.

SQLite FFI stored the real response in 122 ms using 806,912 bytes. Four synthetic rotations retained 5,000 nearby rows and two additional historical rows. Post-commit totals ranged from 2,433,024 to 4,718,592 bytes. Main file and totals matched after checkpoint, so sidecars contributed zero at the samples. Import took 328–412 ms and the search sample 22–35 ms. No peak write-time or physical-device measurement.

- TypeScript no-emit passed. 305 Node tests passed, zero failed or skipped, on the isolated yalla_test_api_retention clone. This includes media, session policy, Swagger contracts and transactional history. 24 Python tests passed. The evidence rejection test intentionally exercises an invalid record.
- The [HTTP probe](../../backend/scripts/places-compact-check.mjs) checked the registered application paths, unauthorized history, bounded resets, retries, suppression and restored visibility. A separate [database test](../../backend/tests/compact-history.database.test.ts) checked accepted participation, verified arrival, hidden details, owner isolation and revocation in a rolled-back transaction.
- 74 Flutter tests passed with the real fixture. Host tests include migration, private pins, bad-batch rollback, movement, offline Arabic lookup, map coalescing and directional prefetch. The host suite logs SQLite factory resets and widget hit-test warnings. Dart analysis reported 56 informational diagnostics and no errors or warnings. The local ARM64 debug APK built with a loopback API origin. No installation, signed release, iOS build, real GPS, tile outage or live media write test was performed.
- Cloudflare had seven catalogue files with recent reads. Shared media code and service settings remain. No cloud data was deleted, production data changed, hosted migration run, Valhalla graph modified or release deployed. This historical run predates the [authorized deletion](../deployment/PLACES_API_CUTOVER.md).
