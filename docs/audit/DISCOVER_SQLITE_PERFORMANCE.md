# Discover SQLite installation and search performance

## Published archive repeat on 2026-12-05

The Windows suite installed the exact revision 8699 gzip that Cloudflare served. The query samples use the existing six first-connection and 36 warm runs per operation. The published archive contains enriched detail fields. Host workload and archive contents differ from some historical samples, so these repeats do not attribute timing differences to individual changes.

| Fixture | Gzip bytes | Install seconds | SQLite MiB | Search P95 ms | Fuzzy P95 ms | Combined filter P95 ms | Viewport P95 ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 8,028 published | 984,701 | 20.81 | 70.96 | 89.49 | 105.87 | 7.56 | 56.65 |
| 10,000 synthetic | 326,275 | 10.25 | 42.93 | 58.82 | 99.80 | 27.87 | 29.46 |
| 25,000 synthetic | 814,848 | 38.14 | 108.33 | 144.19 | 299.86 | 94.16 | 87.03 |
| 50,000 synthetic | 1,629,129 | 46.76 | 220.89 | 135.18 | 287.66 | 133.66 | 124.85 |
| 100,000 synthetic | 3,257,708 | 94.36 | 449.37 | 187.37 | 488.00 | 176.14 | 153.44 |
| 250,000 synthetic | 8,137,971 | 449.88 | 1,147.03 | 592.58 | 1,871.00 | 959.34 | 658.53 |

All six benchmark cases completed and made zero Places API requests. The published archive meets the ordinary search and combined filter targets in this run. Fuzzy and viewport P95 exceed their targets by 5.87 and 6.65 ms. The 250,000-place fixture also has ten taxonomy records and exceeds the default 250,000-total-record limit. Its first attempt hit a Windows file lock during teardown. The benchmark now closes SQLite even when installation throws. The successful stress rerun used a test-only 250,010-record setting. The deployment continues to require archives within its existing record limit.

These are Windows SQLite measurements. The Galaxy A56 baseline reached catalog ready about 19.16 seconds after app launch, with native download, indexing and activation in that interval. [Physical-device measurements](ANDROID_PHYSICAL_DEVICE_VERIFICATION.md)

Measured on the Windows development host. The Flutter benchmark exercises the application store through SQLite FFI. The benchmark opens a fresh SQLite connection for each first-connection sample and reuses one connection for warm samples. Windows filesystem cache state was left in service. The five generated fixtures, query cases, sample counts and result limits match the release benchmark. The harness also records per-case percentiles.

## Changes and evidence

- The index writer builds staged indexes in bounded 640-place blocks and walks staged rows by `rowid`. The former `(kind, id)` plan revisited and sorted the remaining staged records for every page. Multi-row inserts stay below the portable SQLite parameter ceiling. Posting inserts follow the leading term in the primary key. Each block commits independently while the public catalog remains staged.
- One bounded normalization cache per preparation block reuses repeated bilingual and transliterated terms. An instrumented 10,000-place experiment took 43.50 seconds before these changes, 31.77 seconds after batching and 17.39 seconds after normalization reuse. SQLite writes fell from 21.31 to 9.24 seconds in the batching comparison. Preparation fell from 17.23 to 3.03 seconds in the normalization comparison. Tests compare cached and uncached documents, tokens, and trigrams.
- A direct name search can return a page from a ranked 384-place window without running the weighted fuzzy candidate query. The store checks actual primary-name scores because alias postings can overstate a candidate's tier. It certifies the window against all unscanned candidates, including ties. A shorter complete name tier precedes deduplicated fallback matches. This keeps the same ordering across pages and recovers dense matches beyond the 320-place fallback window. The fallback retains its existing weights and filters, sums postings before joining place rows, and reuses fuzzy token scores within a query.
- A partial index orders active places by area, latest update and ID. SQLite v6 upgrades the derived index while retaining installed records and their checkpoint. Filter-only queries narrow the page before reading full card data. [SQLite query plan reference](https://www.sqlite.org/eqp.html)

## Windows benchmark results

<!-- BEGIN SQLITE PERFORMANCE RESULTS -->

The previous release measurements ran while independent release checks shared the host. The fresh 10,000-place comparison uses the current harness. All before and after pairs use identical gzip archives.

| Fixture | Install before → after (s) | SQLite before → after (MiB) | Gzip (KiB) | First-connection search P95 (ms) | Warm search P95 before → after (ms) | Warm fuzzy P95 before → after (ms) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 10,000 generated | 42.778 → 8.655 | 43.4 → 42.9 | 318.6 | 36.1 | 471.8 → 32.5 | 402.7 → 65.5 |
| 25,000 generated | 91.821 → 23.262 | 109.4 → 108.3 | 795.8 | 59.4 | 391.3 → 62.2 | 330.1 → 129.6 |
| 50,000 generated | 271.041 → 42.817 | 223.1 → 220.9 | 1590.9 | 100.0 | 1375.1 → 101.1 | 1445.1 → 243.8 |
| 100,000 generated | 514.117 → 90.186 | 453.9 → 449.4 | 3181.4 | 184.7 | 2599.0 → 188.5 | 2254.9 → 464.3 |
| 250,000 generated | 764.014 → 256.214 | 1,158.1 → 1,147.0 | 7947.2 | 450.1 | 2564.4 → 455.6 | 2552.1 → 1209.1 |
| 8,028 public export | 43.903 → 10.785 | 66.3 → 65.8 | 847.3 | 63.1 | 165.1 → 43.9 | 264.5 → 55.0 |

The fresh 10,000-place baseline took 27.292 seconds to install. The final run took 8.655 seconds. Warm search P95 fell from 241.4 to 32.5 ms and warm fuzzy P95 from 172.6 to 65.5 ms.

### First SQLite connection (ms)

| Places | Operation | N | P50 | P90 | P95 | P99 | Average | Maximum |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 10,000 | viewport | 6 | 14.40 | 23.57 | 23.57 | 23.57 | 16.18 | 23.57 |
| 10,000 | search | 6 | 30.37 | 36.14 | 36.14 | 36.14 | 22.53 | 36.14 |
| 10,000 | fuzzy | 6 | 29.99 | 67.94 | 67.94 | 67.94 | 29.76 | 67.94 |
| 10,000 | filter | 6 | 16.32 | 19.09 | 19.09 | 19.09 | 16.68 | 19.09 |
| 25,000 | viewport | 6 | 30.23 | 47.03 | 47.03 | 47.03 | 34.92 | 47.03 |
| 25,000 | search | 6 | 49.93 | 59.37 | 59.37 | 59.37 | 37.51 | 59.37 |
| 25,000 | fuzzy | 6 | 53.81 | 128.93 | 128.93 | 128.93 | 51.28 | 128.93 |
| 25,000 | filter | 6 | 34.94 | 45.81 | 45.81 | 45.81 | 37.06 | 45.81 |
| 50,000 | viewport | 6 | 59.78 | 76.81 | 76.81 | 76.81 | 63.43 | 76.81 |
| 50,000 | search | 6 | 86.10 | 100.01 | 100.01 | 100.01 | 64.54 | 100.01 |
| 50,000 | fuzzy | 6 | 93.81 | 241.95 | 241.95 | 241.95 | 90.35 | 241.95 |
| 50,000 | filter | 6 | 69.65 | 80.11 | 80.11 | 80.11 | 72.10 | 80.11 |
| 100,000 | viewport | 6 | 117.93 | 165.74 | 165.74 | 165.74 | 130.11 | 165.74 |
| 100,000 | search | 6 | 153.71 | 184.72 | 184.72 | 184.72 | 111.72 | 184.72 |
| 100,000 | fuzzy | 6 | 177.11 | 468.94 | 468.94 | 468.94 | 174.58 | 468.94 |
| 100,000 | filter | 6 | 141.69 | 167.80 | 167.80 | 167.80 | 148.58 | 167.80 |
| 250,000 | viewport | 6 | 331.53 | 395.75 | 395.75 | 395.75 | 351.44 | 395.75 |
| 250,000 | search | 6 | 373.73 | 450.10 | 450.10 | 450.10 | 268.48 | 450.10 |
| 250,000 | fuzzy | 6 | 419.88 | 1320.62 | 1320.62 | 1320.62 | 444.81 | 1320.62 |
| 250,000 | filter | 6 | 374.90 | 439.18 | 439.18 | 439.18 | 389.16 | 439.18 |
| 8,028 public | viewport | 6 | 21.62 | 29.16 | 29.16 | 29.16 | 21.01 | 29.16 |
| 8,028 public | search | 6 | 25.34 | 63.10 | 63.10 | 63.10 | 37.01 | 63.10 |
| 8,028 public | fuzzy | 6 | 43.89 | 79.17 | 79.17 | 79.17 | 53.36 | 79.17 |
| 8,028 public | filter | 6 | 3.43 | 4.83 | 4.83 | 4.83 | 3.19 | 4.83 |

### Warm SQLite connection (ms)

| Places | Operation | N | P50 | P90 | P95 | P99 | Average | Maximum |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 10,000 | viewport | 36 | 14.09 | 16.55 | 18.40 | 20.20 | 14.73 | 20.20 |
| 10,000 | search | 36 | 25.30 | 31.30 | 32.46 | 33.98 | 19.12 | 33.98 |
| 10,000 | fuzzy | 36 | 28.35 | 57.27 | 65.46 | 71.14 | 25.42 | 71.14 |
| 10,000 | filter | 36 | 14.91 | 16.50 | 17.29 | 18.03 | 15.15 | 18.03 |
| 25,000 | viewport | 36 | 32.17 | 38.66 | 42.89 | 51.28 | 33.34 | 51.28 |
| 25,000 | search | 36 | 46.92 | 57.88 | 62.20 | 140.00 | 37.18 | 140.00 |
| 25,000 | fuzzy | 36 | 52.53 | 121.42 | 129.59 | 130.01 | 49.39 | 130.01 |
| 25,000 | filter | 36 | 36.09 | 41.28 | 42.13 | 45.37 | 36.97 | 45.37 |
| 50,000 | viewport | 36 | 59.75 | 69.96 | 70.92 | 70.95 | 61.82 | 70.95 |
| 50,000 | search | 36 | 83.06 | 98.28 | 101.11 | 102.40 | 60.00 | 102.40 |
| 50,000 | fuzzy | 36 | 93.27 | 236.89 | 243.76 | 249.08 | 88.06 | 249.08 |
| 50,000 | filter | 36 | 70.26 | 81.11 | 82.49 | 87.44 | 72.53 | 87.44 |
| 100,000 | viewport | 36 | 119.68 | 145.54 | 148.14 | 150.33 | 126.37 | 150.33 |
| 100,000 | search | 36 | 152.09 | 183.52 | 188.50 | 191.23 | 108.83 | 191.23 |
| 100,000 | fuzzy | 36 | 172.62 | 461.14 | 464.25 | 465.76 | 166.04 | 465.76 |
| 100,000 | filter | 36 | 142.26 | 169.62 | 172.40 | 176.75 | 148.99 | 176.75 |
| 250,000 | viewport | 36 | 333.40 | 403.10 | 411.84 | 446.04 | 353.37 | 446.04 |
| 250,000 | search | 36 | 375.87 | 452.18 | 455.64 | 493.08 | 269.23 | 493.08 |
| 250,000 | fuzzy | 36 | 432.92 | 1192.89 | 1209.10 | 1235.73 | 422.31 | 1235.73 |
| 250,000 | filter | 36 | 377.10 | 447.82 | 463.08 | 485.95 | 393.38 | 485.95 |
| 8,028 public | viewport | 36 | 20.86 | 23.08 | 24.33 | 24.94 | 19.17 | 24.94 |
| 8,028 public | search | 36 | 5.92 | 42.54 | 43.92 | 48.51 | 17.17 | 48.51 |
| 8,028 public | fuzzy | 36 | 24.72 | 54.36 | 55.00 | 55.29 | 28.35 | 55.29 |
| 8,028 public | filter | 36 | 3.14 | 3.99 | 4.05 | 4.17 | 2.86 | 4.17 |

### Highest warm per-case P95 (ms)

| Fixture | Ordinary search case | P95 | Fuzzy case | P95 |
| --- | --- | ---: | --- | ---: |
| 10,000 | بيراميدز مول | 34.0 | Piramids Mall | 71.1 |
| 25,000 | مول | 140.0 | Piramids Mall | 130.0 |
| 50,000 | مول | 102.4 | Piramids Mall | 249.1 |
| 100,000 | مول | 191.2 | Piramids Mall | 465.8 |
| 250,000 | مول | 493.1 | Piramids Mall | 1235.7 |
| 8,028 public | بيراميدز مول | 48.5 | mohandseen | 55.3 |

<!-- END SQLITE PERFORMANCE RESULTS -->

## Verification and remaining limits

The 100 ms target applies to database and scoring latency in this report. The benchmark does not include input debounce, map rendering, native Android SQLite, battery usage or full app startup. Queries that resolve to an area alias are included in the search mix. Discover can also supply a distance anchor, which changes ordering cost.

The benchmark emits JSON with all case timings. The comparison used six first-connection and 36 warm samples per operation. All five generated fixtures and the public export completed serially from one hash-checked source snapshot. The benchmark recorded zero API requests during local browsing and search.

The public export and the 10,000- and 25,000-place fixtures met 100 ms for aggregate warm search P95. The 25,000-place Arabic query `مول` reached 140.0 ms on its warm samples, and the aggregate warm fuzzy P95 exceeded 100 ms starting at 25,000 places. Aggregate warm search P95 was 101.1 ms at 50,000 places and increased at larger sizes.

The 13 focused SQLite and search checks passed. Coverage includes ranking, the first lower-ranked alias after a dense group of direct matches, combined filters and the SQLite v5-to-v6 upgrade. The interrupted index-build test verifies that restart resumes from a committed batch before activation. Scoped static analysis found zero findings. Full Flutter static analysis reported 42 informational lints in other files, with zero errors or warnings.

The full Flutter suite reported 302 passed, one failed and one opt-in benchmark skipped. That benchmark ran separately for the matrix above. The download interruption test `a stalled body survives abrupt termination at a timed checkpoint` reproduced a Windows file-sharing error (`errno 32`) in temp-directory teardown after the test forcibly killed its worker isolate. The test remains enabled.

The subsequent automatic catalog run closed the partial file before publishing each checkpoint. The full Flutter suite then passed 303 tests with one opt-in benchmark skipped. A new public-export run and the recovery measurements are recorded in the follow-up audit. [Automatic catalog verification](DISCOVER_AUTOMATIC_CATALOG_VERIFICATION.md)

A separate 10,000-place run measured 8.156 seconds for the optimized gzip NDJSON install and 0.720 seconds to verify, extract and open a prebuilt SQLite copy with the benchmark's integrity and index checks. The compressed prebuilt file was 11,637,270 bytes versus 326,275 bytes for gzip NDJSON, a 35.7× transfer-size increase. The app continues to build indexes locally while native SQLite compatibility and CDN transfer costs for the prebuilt format remain unverified.

The 10,000-place Windows matrix install took 8.655 seconds. No Galaxy A56 was connected, so the five-second Android target, search latency and responsiveness remain unverified on that device.

## Files in this performance pass

- Updated the SQLite implementation in `local_catalog_search.dart`, `places_catalog_index.dart`, `places_catalog_query.dart` and `places_local_store.dart` under `flutter/lib/features/discover/data/datasources/`.
- Updated `discover_catalog_benchmark_test.dart`, `local_catalog_search_test.dart` and `viewport_storage_test.dart` under `flutter/test/`. Added `flutter/test/sqlite_catalog_query_test.dart`.
- Updated [the local catalog guide](../development/DISCOVER_LOCAL_CATALOG.md) and [the Flutter architecture](../FLUTTER_ARCHITECTURE.md). Added this benchmark report.
