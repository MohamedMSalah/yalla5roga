# Validation results

## Search

[HTTP and SQL results](search-performance.json) include throughput, bytes, memory and cache counters. [Real search plans](search-plans.json) use EXPLAIN ANALYZE with buffers. Tests ran on loopback after the backup restore finished. These are single-run developer-host observations with no CPU isolation. Earlier probes during restoration were much slower. They were not used as the baseline.

| Concurrent requests | Before p50 / p95 / p99 ms | After p50 / p95 / p99 ms | Requests/s before → after |
|---|---|---|---|
| 1 | 30.36 / 153.07 / 343.76 | 4.13 / 44.51 / 313.29 | 20.2 → 63.9 |
| 4 | 49.48 / 194.91 / 235.65 | 11.71 / 22.93 / 74.89 | 32.9 → 207.6 |
| 8 | 61.93 / 180.31 / 184.43 | 20.40 / 29.42 / 48.69 | 45.3 → 271.7 |

Three sequential groups of 48 requests each, eight recurring Arabic and English terms, no center, zero HTTP errors. The measured time includes local transport and reading the response. Each group returned 3,113,382 body bytes and the same ordered ID digest. P99 is the sample maximum. After caching there were eight loads, then 136 hits, with revision checks on all 144 requests. The concurrent groups were warm. HTTP p95 was under 200 ms on this workload even before the change. This does not prove a cold-query, mobile or hosted target. PostgreSQL CPU and working set cover host postgres processes and can include other cluster work and shared pages. Connections are samples after each group, not peak utilization.

The Arabic restaurant plan selected 1,690 index candidates and 1,556 rows after recheck. Execution took 109.889 ms, against 40.185 ms for coffee and 6.978 ms for Starbucks. Trigram indexes were already used. Repeated folding and high cardinality remain expensive. No extra overlapping index was added. Cache public search by catalogue generation and revision plus a digest of search, filters and optional center. Nonempty nationwide queries ignore viewport. Entries expire after 30 seconds, share the existing 16 MB estimated / 512 page cap with map cells, and coalesce in-flight work. Transaction clients bypass this cache. No personalized history or client locations are stored in cache keys as plaintext.

Scale files cover 30k, 50k, 100k, 300k and 500k synthetic places in a dedicated benchmark database. Each includes scan and indexed plans and 20 samples each for nearby, lookup, bbox, sync proxy and bounded meetup. Concurrent indexed text search used 48 samples per level. At 500k, serial search p95 fell from 122.56 to 7.58 ms. Eight workers measured p95 37.42 ms. Synthetic SQL excludes public view joins, HTTP and real ranking distributions. The transient schema and rows were removed.

## Application

- TypeScript no-emit check passed. 40 targeted backend tests passed with no skips. Includes catalogue IDs, routing Swagger, compact changes, real rollback-only delta and ownership tests. The separate retention fixture had matching search functions with CRLF differences and the same search index already present. Reconciled that migration before deploying translations locally. Python pipeline tests passed 24/24.
- Express/OpenAPI parity initially failed on an undeclared WhatsApp tag. Registered the existing diagnostics tag. Validation then matched 220 operations with two explicit mock transports excluded. Local HTTP discovery, revision delta, viewport and repository-level Smart Meetup probes passed on 39 venues including 27 geographic samples and all 12 additions. GET detail returned both language fields on all 12. Missing authorization and excessive nearby limits were rejected. See [probes](probes.json). No live Valhalla call.
- Flutter host suite passed 468, skipped 3. Analysis exited successfully with 56 info diagnostics. A separate fixture run passed the optional real nearby test. 2,465 rows from a 5 km downtown Cairo sample used 1,421,312 bytes, with 1,000 rows at 659,456 bytes. Response body 1,249,790 bytes. Import 196 ms. Local coffee search p50/p95/p99 2.425/3.995/8.244 ms over 30 calls. Only the main SQLite file remained at measurement. Peak transient WAL was not sampled.
- Simulated cells over 27 centers used 27 calls, 50 cache entries, 14,981,800 estimated RAM bytes and zero persistent growth. Synthetic 5,000 plus retention tests peaked at 4,718,592 observed bytes and stayed there after 27 movements and 5,003 retained rows. These endpoint samples are below the 100,000,000-byte target. No installed size, physical device, emulator, tile availability or field GPS claims.

## Catalogue retirement

Removed backend/scripts/places_verify_regions.py and flutter/test/discover_catalog_benchmark_test.dart. Corrected the obsolete verification entry in backend/scripts/README.md. PostgreSQL/PostGIS supplies the API, compact clients write nearby and owner-linked reasons to SQLite, and temporary cells stay in RAM. The legacy API cursor remains compatible without fetching a snapshot. Smart Meetup still uses bounded candidate selection. Repository searches found shared R2 image and private media handling, server readiness and historical documentation. The catalogue listener is a database listener. No remote object, token or Valhalla data was touched. The earlier remote deletions were not independently retested here.
