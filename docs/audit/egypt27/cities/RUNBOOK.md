# Validation, backup and resumption

[Results](README.md) · [Validation log summary](verification.json) · [SQL timings](measurements.json) · [Raw API samples](probes.json) · [Repeated 5 km requests](repeated.json)

## Architecture and tests

PostGIS is authoritative. Flutter uses the Node/Express compact API. The API checks the catalogue revision, restricts parameters and rate limits access. Authentication protects history. Nearby membership fingerprints, keyed by a scope digest, return changed rows and removed IDs. A process restart, eviction of a base or expired cursor causes a bounded reset. Bases are process-local, capped at 32 and valid for up to a day. This limits memory but can increase traffic under many active clients. No entire-country payload is involved. Check revision stability when materializing a page. Keep the previous local state until the new SQLite transaction and cursor commit together.

The mobile store retains a nearby set and independent user-related reasons. The default is 5 km, 5,000 nearby, 100,000,000 bytes. Cleanup checkpoints the WAL, reclaims obsolete nearby pages and reserves headroom using a conservative main database page cap. A write can fail when protected rows alone exceed capacity. Do not drop protected history for space. The limit is a budget with recovery behavior. Peak temporary filesystem usage on devices was not measured. Temporary cell results and distant searches do not create nationwide SQLite membership. Offline search operates on retained data, and basemap availability is separate. The compact server cell cache is revision-keyed with 60-second TTL, 512 entries and an estimated 16 MB bound.

Earlier [host suite results and failures](../metro/README.md) cover retention, editing, policy changes, moves, suppression, closure, deletion, auth, offline search and storage pressure. Final verification used the generated Swagger paths and the real loopback Express handlers. It did not use a device or an interactive Swagger UI. The initial rapid run reached HTTP 429. Pacing every 90 test cases preserved the limiter. The final pass verified 203 venue samples (27 regional, 173 new and three Simonds), nearby membership, unchanged deltas, filtered viewport cells, unique visible IDs and bounded Smart Meetup candidate selection up to 50. History without auth returned 401 and an oversized nearby request returned 400. Arabic and English searches returned 160 results each from 25 and 22 governorates despite distant bounds. Both flagged more results. The test exercises the geographic candidate repository. It does not establish live matrix availability or route quality.

## Measurements

Loopback p50 / p95 / p99 in milliseconds on the final genuine database follow. The run overlapped a restore on the same machine. Payloads are decoded HTTP body bytes measured with Buffer.byteLength, excluding transport headers and compression.

| Operation | p50 | p95 | p99 | Median bytes |
|---|---:|---:|---:|---:|
| Nearby, 500 m and up to 300 | 10.22 | 32.78 | 152.96 | 18,447 |
| Unchanged synchronization | 3.16 | 5.88 | 6.72 | 182 |
| Filtered viewport | 5.22 | 11.80 | 16.22 | 2,589 |
| Smart Meetup SQL selection | 18.45 | 43.98 | 54.08 | n/a |
| Search, five batches of four | 61.40 | 1,131.81 | 1,139.61 | see probes |

One Arabic request took 2,259 ms under load. A separate run returned that query in 123 ms and English in 51 ms. Do not treat these as a controlled optimization comparison. Ending RSS of the 203-sample harness was 114,638,848 bytes. Repeating the same three map cells ten times each produced 27 hits in 30 requests (90%, a deliberate reuse test). Repeating 5 km initial synchronization ten times per point produced the following medians.

| Sample | Places | Initial bytes | Initial ms | Unchanged bytes |
|---|---:|---:|---:|---:|
| Cairo | 2,573 | 1,289,377 | 190.51 | 182 |
| Giza | 684 | 341,401 | 49.26 | 182 |
| Alexandria | 890 | 456,414 | 67.26 | 182 |

The host SQLite fixture used 659,456 bytes for 1,000 nearby, 1,069,056 for 1,792 real records and 4,718,592 for 5,003 including retained records. Movement through 27 regions and repeated high offsets stabilized at 4,718,592 bytes after cleanup, including associated SQLite files at measurement time. Local search p50/p95/p99 was 1,226/1,876/1,884 microseconds. Simulated map browsing made 27 calls, retained 50 RAM entries estimated at 14,938,450 bytes and added zero persistent bytes. This does not measure installed app size, OS caches, transient peak WAL or energy usage. The 200 MB installed target remains unverified.

Synthetic tests used only temporary relations in a separate loopback database. Each stage compared sequential access with GiST, trigram and category indexes on the same generated rows. The five scale JSON files include EXPLAIN ANALYZE and buffer counts. Median query round trips in milliseconds follow. These are SQL models, not forecasts of end-to-end API capacity.

| Rows | Nearby | Search | Viewport | Fingerprints | Meetup |
|---:|---:|---:|---:|---:|---:|
| 50,000 | 0.93 | 0.67 | 0.35 | 1.16 | 0.72 |
| 85,000 | 1.40 | 0.88 | 0.36 | 1.75 | 0.99 |
| 100,000 | 1.67 | 1.04 | 0.41 | 2.14 | 1.49 |
| 300,000 | 4.31 | 20.92 | 0.51 | 5.97 | 9.08 |
| 500,000 | 30.39 | 56.93 | 1.23 | 42.58 | 28.69 |

At 500k the corresponding scan medians were 180.54, 162.91, 222.91, 329.59 and 252.80 ms. The test relation grew from 56,631,296 to 135,913,472 bytes indexed. The sample count of 20 makes p99 the maximum. Late sampling of one database backend recorded 31.89 CPU seconds over 36 samples, maximum observed working set 86,900,736 bytes and private memory 102,166,528 bytes. This excludes server-wide and per-stage resource attribution. Real high-density traffic, changed-delta transfer distributions and production search tail latency remain unproven.

## Restore, rollback and resume

* The original databases remain in the existing local cluster under `backend/.places-data/nationwide-1216/pg`. Use the fixture utilities in `backend/.places-data/v2-rehearsal/pgsql/bin`. The current database is `yalla_test_egypt27_cities` on loopback port 15469. Do not substitute hosted URLs. The [stage scripts](../../../../backend/scripts/egypt27/cities/) check database, server, role and absence of users. Treat all dumps as private.
* The final archive `backend/.places-data/egypt27/cities/cities-27034.dump` has 396,591,949 bytes and SHA-256 `60F26FB9FF5022C9ACF3D430C69D5CD0D40BD927AC605FE7837C7F5AC73F5E67`. Check Get-FileHash, inspect pg_restore --list and restore with --exit-on-error --no-owner --no-privileges into a new empty local database. The actual restore to `yalla_test_egypt27_cities_final_restore` matched 27,034 IDs, 25,978 visible, 1,034 branches, 310,353 decisions and sorted ID digest `c0a0947ddbf84c18ca77975f5f0a03fa`. The earlier 27,029 dump was separately restored.
* Run ANALYZE on the restored catalogue, geography, suppression and audit tables before workload checks. A cold validation without planner statistics ran for about three minutes and was cancelled. The identical validation with a guard scoped to the restore passed after ANALYZE. The primary database also passed. Replaying all SQL stages on the same inputs created zero IDs and left the digest unchanged. SQL stages are guarded, transactional checkpoints for these exact pinned files. A different release must use a new staging schema and a reviewed delta.
* Prisma reported 25 of 26 entries in the inherited ledger. The pg_trgm extension, catalog_fold, catalog_search_key and places_search_key_trgm already existed from a prior manual application. Function definitions and index were checked against the fresh migrated fixture. Only the local cities clone used migrate resolve --applied 20261216010000_compact_discovery_search. The subsequent migrate deploy and status, including a final post-library run, found all 26 current. Never mark a missing migration applied on another database without checking the physical objects.
* Resume from the existing clone. From backend run scripts/egypt27/cities/replay.ps1 with the dedicated fixture active. It validates source CSV hashes before processing. The source folder is `.places-data/egypt27/cities`, with Overture in sibling dec and the All The Places ZIP tail in sibling metro. Use atp.py --verify for local member verification, then prepare.py overture osm atp for reconstruction. The ATP archive length was 3,229,951,148 bytes and the last 1,572,864 bytes supplied its central directory. Member offsets are in the source registry. Keep the generated local observations, addresses and hashes out of release files. Restore the prior metro clone to roll back the entire pass. For selective review use cities.baseline, holds, duplicates, library_evidence, units, reassessment and the source links. Do not delete historical IDs or repoint user references.
* Next research task is to resolve the Dokki library boundary and the 154 outstanding ATP units, starting with competing branch footprints. Verify competing multilingual mall tenants and prioritize empty Giza villages and Alexandria coastal areas. Request a licensed branch export or use authorized Foursquare portal access to evaluate records absent from Overture. Reassess the 298 geographic disagreements with current administrative evidence. Preserve unsupported candidates. Do not treat the current archives as evidence that all sources are exhausted.
* Before any production action obtain separate authorization, verify attribution and downstream database licensing, review holds, establish independent operational freshness, rehearse the merge and rollback on a production-shaped isolated copy, and validate cache updates and public contracts. Do not ship research tables, test rows or dumps. Require API-capable mobile versions. [Cloudflare retirement](../../../deployment/PLACES_API_CUTOVER.md) is complete for the identified catalogue objects. Roll back to compatible API clients and a verified database copy without restoring the retired distribution path.
