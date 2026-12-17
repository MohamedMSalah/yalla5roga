# Catalogue measurements on Windows, 16 December 2026

**Release gate failed.** The host Flutter import at 300,000 synthetic records timed out at 45 minutes. [Storage](PLACES_STORAGE_REPORT.md) also exceeds the target. All numbers below come from isolated local runs. Neither real user traffic nor hosted compute was measured.

## PostGIS and Smart Meetup

The backend benchmark used PostgreSQL 18.7, PostGIS, Prisma and one local connection. Each series returned up to 50 IDs or candidates after one warm-up. Timings are 100 serial samples, with nearest-rank percentiles in milliseconds. QPS is the reciprocal of mean query time. RSS is a point sample of Node memory, excluding PostgreSQL. The plan column is the independent EXPLAIN ANALYZE execution time with BUFFERS. Concurrent compilation, disk pressure and host paging can affect all results.

| Rows | Fixture | Query | p50 / p95 / p99 ms | QPS | Plan ms | RSS bytes |
| --- | --- | --- | --- | --- | --- | --- |
| 7,652 | Before selection | viewport | 60.86 / 121.36 / 129.68 | 14.532 | 74.945 | 28,758,016 |
| 7,652 | Before selection | meetup | 157.32 / 208.57 / 279.43 | 5.925 | 767.496 | 20,221,952 |
| 10,000 | Synthetic | viewport | 0.60 / 0.80 / 2.37 | 1,554.134 | 0.135 | 9,932,800 |
| 10,000 | Synthetic | meetup | 2.32 / 2.86 / 3.29 | 420.743 | 1.181 | 23,015,424 |
| 50,000 | Synthetic | viewport | 0.49 / 0.62 / 0.92 | 1,946.995 | 0.166 | 26,959,872 |
| 50,000 | Synthetic | meetup | 2.84 / 4.04 / 4.77 | 340.218 | 1.02 | 30,695,424 |
| 100,000 | Synthetic | viewport | 0.53 / 0.83 / 1.42 | 1,669.667 | 0.396 | 51,310,592 |
| 100,000 | Synthetic | meetup | 3.24 / 4.10 / 5.54 | 299.689 | 1.609 | 55,316,480 |
| 300,000 | Synthetic | viewport | 0.56 / 0.63 / 0.69 | 1,767.862 | 1.466 | 60,063,744 |
| 300,000 | Synthetic | meetup | 6.23 / 9.77 / 10.67 | 148.59 | 6.106 | 21,262,336 |
| 500,000 | Synthetic | viewport | 0.80 / 1.48 / 1.62 | 1,116.51 | 3.421 | 29,224,960 |
| 500,000 | Synthetic | meetup | 8.22 / 14.59 / 16.51 | 106.572 | 18.033 | 53,448,704 |
| 7,674 | Final pilot | viewport | 2.34 / 2.97 / 3.44 | 408.771 | 40.464 | 161,259,520 |
| 7,674 | Final pilot | meetup | 80.63 / 111.10 / 140.53 | 11.398 | 1,225.049 | 16,408,576 |

The real viewport uses a Cairo envelope with a UUID order. The geographic search uses two fixed public origins and a 20 km radius, standard preferences and no personalized data. The original pilot plan used places_area_id_category_id_idx and source and suppression indexes. Rechecking the final pilot after ANALYZE gave a primary-key viewport plan and p95 of 2.97 ms versus 121.36 ms previously. Geographic p95 was 111.10 versus 208.57 ms. Both the data and system load changed. No causal speedup is claimed. The separate first Meetup plan at the final head exceeded one second. Review cold starts and wide radius plans before enabling more traffic.

All synthetic runs temporarily shadowed the discoverable view with indexed generated geometries, one representative area and category. The planner used pilot_gist. They omit visibility joins, production distribution and suppression costs, so cannot predict a production SLO. Fixture creation includes index construction and ANALYZE.

| Rows | Temporary bytes | Create ms |
| --- | --- | --- |
| 10,000 | 2,007,040 | 504.284 |
| 50,000 | 8,880,128 | 474.52 |
| 100,000 | 17,801,216 | 804.142 |
| 300,000 | 52,944,896 | 2,337.795 |
| 500,000 | 88,326,144 | 2,871.541 |

This measures only the geographic step. The bounded ranking tests exercise routing budgets, fallback and authorization. No real Valhalla graph latency, isochrone-first selection or end-to-end journey suggestions were verified. Keep the opt-in matrix path disabled pending a graph rehearsal.

## Local backend cache

Revision 9690 took 3,296 ms to install and open, using 2,736,128 bytes. One warm-up and 100 serial samples per operation, limit 50. The nearby case uses 5 km inside the test envelope. This private projection excludes live authorization and suppression checks, so comparison with the national database view is indicative only.

| Operation | p50 / p95 / p99 ms | QPS | RSS bytes |
| --- | --- | --- | --- |
| viewport | 2.42 / 5.71 / 6.42 | 344.71 | 240,902,144 |
| arabic | 0.88 / 1.74 / 2.17 | 949.998 | 242,753,536 |
| english | 2.07 / 3.53 / 3.96 | 456.813 | 242,204,672 |
| nearby | 6.11 / 10.82 / 13.57 | 146.683 | 48,504,832 |

## Flutter discovery

Windows host tests used two first-connection passes and 12 warm passes per operation. Each value below is p50 / p95 / p99 in ms. With 12 warm samples the latter two equal the maximum. The full combined case used the legacy full archive. Each regional case used one independent slim SQLite input. No API calls were required for local reads.

| Fixture | Viewport | Search | Fuzzy | Filter | Process RSS after, bytes |
| --- | --- | --- | --- | --- | --- |
| Alexandria | 1.08 / 7.47 / 7.47 | 22.59 / 30.22 / 30.22 | 5.88 / 33.40 / 33.40 | 1.00 / 6.11 / 6.11 | 39,243,776 |
| Giza | 10.20 / 15.18 / 15.18 | 48.55 / 178.02 / 178.02 | 14.20 / 1314.13 / 1314.13 | 2.11 / 72.15 / 72.15 | 57,835,520 |
| Cairo | 14.46 / 17.48 / 17.48 | 5.19 / 32.97 / 32.97 | 29.75 / 45.95 / 45.95 | 2.71 / 3.86 / 3.86 | 23,142,400 |
| Combined full | 39.96 / 54.31 / 54.31 | 11.28 / 89.78 / 89.78 | 47.84 / 127.19 / 127.19 | 5.98 / 7.88 / 7.88 | 22,466,560 |
| Synthetic 10,000 | 12.05 / 14.34 / 14.34 | 22.90 / 27.31 / 27.31 | 24.51 / 62.40 / 62.40 | 13.05 / 16.07 / 16.07 | 47,648,768 |
| Synthetic 50,000 | 56.00 / 70.80 / 70.80 | 73.99 / 93.95 / 93.95 | 84.36 / 1927.00 / 1927.00 | 63.15 / 75.14 / 75.14 | 16,928,768 |
| Synthetic 100,000 | 117.18 / 139.42 / 139.42 | 136.69 / 206.13 / 206.13 | 162.69 / 452.37 / 452.37 | 143.00 / 175.47 / 175.47 | 16,908,288 |

The 300,000-row test terminated at 45:07 with TimeoutException and no valid latency sample. The Flutter scale loop stopped before 500,000. The smaller SQLite experiment and PostGIS reached both scales. RAM figures are sampled working sets subject to paging. Peak memory and sustained concurrency are unmeasured.

## Compact SQLite experiment

This isolated experiment uses short generated names, integer coordinates and dimensions, binary IDs, RTree, a region/category index and contentless FTS5. Each query caps at 50, with 100 serial samples. It tests a viewport and a common Arabic prefix. It lacks current fuzzy matching, full localization, policy joins and application migration.

| Rows | Build s | Rows/s | Viewport ms | QPS | Search ms | QPS |
| --- | --- | --- | --- | --- | --- | --- |
| 10,000 | 1.181 | 8,467.614 | 0.08 / 0.11 / 0.15 | 13,291.863 | 1.15 / 2.11 / 2.35 | 789.876 |
| 50,000 | 3.469 | 14,415.297 | 0.09 / 0.11 / 0.15 | 10,768.088 | 4.16 / 6.52 / 7.16 | 218.365 |
| 100,000 | 3.901 | 25,632.527 | 0.12 / 0.30 / 0.35 | 6,124.411 | 7.99 / 12.38 / 12.95 | 114.994 |
| 300,000 | 8.259 | 36,323.463 | 0.16 / 0.30 / 0.34 | 4,943.398 | 22.58 / 31.02 / 32.56 | 42.116 |
| 500,000 | 14.442 | 34,620.285 | 0.14 / 0.18 / 0.27 | 6,993.741 | 37.89 / 52.33 / 57.09 | 25.268 |

## Verification and reproduction

Use [operations](../development/PLACES_OPERATIONS.md) for the protected isolated connection, capacity test, cache and PostGIS commands. The ordinary regression run needs a **different disposable database** with fixtures on a running local PostgreSQL server. Never point destructive test setup at the pilot or a shared database. The complete Flutter suite ran on a fresh ignored host copy with offline dependencies. Source for individual runs is flutter/test/discover_catalog_benchmark_test.dart.

```powershell
# Backend with the dedicated regression database initialized and its local server running
$env:YALLA_TEST_DATABASE_URL = "postgresql://fixture@127.0.0.1:15469/yalla_test_places_dec16?sslmode=disable"
$env:DATABASE_URL = $env:YALLA_TEST_DATABASE_URL
$env:DIRECT_URL = $env:DATABASE_URL
pnpm exec tsx --test --test-concurrency=1 --import ./tests/support/isolated-database.ts tests/*.test.ts
python -m unittest discover -s tests -p 'test_places*.py'
# Host Flutter only, from flutter with existing package configuration
flutter --suppress-analytics analyze --no-pub --no-fatal-infos
flutter --suppress-analytics --no-version-check test --no-pub --reporter expanded --concurrency=2
flutter --suppress-analytics --no-version-check test --no-pub --reporter expanded --dart-define=DISCOVER_BENCHMARK=true --dart-define=DISCOVER_BENCHMARK_PLACES=10000 --dart-define=DISCOVER_BENCHMARK_FIRST_CONNECTION_PASSES=2 --dart-define=DISCOVER_BENCHMARK_WARM_PASSES=12 test/discover_catalog_benchmark_test.dart
```

Change the row count for synthetic scales. For a real package replace the PLACES define with --dart-define=DISCOVER_BENCHMARK_SNAPSHOT=ABSOLUTE_LOCAL_PATH from the verified manifest. Restore the pilot connection only for its own commands.

- Backend regression had 571 passes, eight skips and zero failures. Four database-specific cases passed separately on their dedicated fixtures, covering V2 catalogue and first-party reviews, publisher tombstones, contribution moderation and national staging. Served Swagger checks exercised API behavior and schema paths. The separate RLS boundary, geography writer, Flutter social HTTP and actual Valhalla sidecar cases remain unverified.
- The post-change backend selection had 17 passes, one skip, zero failures. Quota checks passed separately. TypeScript analysis passed. Python discovery passed 24 tests after the dual-boundary check. The separate final publisher and retention run passed all ten cases. Avoid adding overlapping reruns to suite totals.
- Flutter host regression had 492 passes and three skips, with 62 focused follow-up passes. Final analysis returned zero errors and warnings with 36 informational findings. Three slim regional imports and the combined full import passed. The scale timeout is a separate failing benchmark.

Evidence in ignored backend/.places-data/national-pilot includes scale.log, real-head.log, capacity.log, cache-slim.log, compact-bench.log, slim-*.log, real-total.log, bench-*.log, timeout-sizes.json, regression.log, local-last.log, python-dec-geo.log, flutter-all.log and analyze-latest.log. Dedicated API fixtures logged to .places-data/nationwide-1216/*dec16.log. The benchmark sources and these tables preserve the protocol independently of private logs.
