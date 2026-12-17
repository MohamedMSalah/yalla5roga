# Catalogue storage, 16 December 2026

**The current client fails the 200 MB target.** At 50,000 synthetic places the installed discovery database alone used 231,616,512 bytes. At 300,000 it had grown beyond 1.34 GB before the 45-minute timeout. The present deployment choice is selective regional downloads, with no nationwide preinstall.

## App binary and regional delivery

From the repository root, pnpm build:apk:device --arm64 built flutter/build/app/outputs/flutter-apk/app-device-arm64-release.apk in the existing device flavor. This is a local debug-signed release build. Gradle reported 502.6 seconds. The APK was 88,728,328 bytes and the uncompressed sum of archive entries was 92,336,782. Inspection found no packaged catalogue database, GIS extracts or NDJSON snapshot. No device or emulator was used. Android installed footprint, compiled code, filesystem allocation, user data and peak device storage are unknown. An APK is not an installed-size measurement.

The 27 slim independent SQLite transports at revision 9690 contain 7,674 pilot places in three regions. The remaining 24 packages contain metadata only. Do not offer them as populated downloads. All 27 passed SHA-256, integrity, ordered projection and delta replay checks against 9577.

| Region | Places | Gzip bytes | Expanded SQLite | Delta gzip | Regional NDJSON gzip |
| --- | ---: | ---: | ---: | ---: | ---: |
| Cairo | 4,958 | 585,080 | 5,132,288 | 3,033 | 482,305 |
| Giza | 1,405 | 162,704 | 1,474,560 | 1,544 | 134,962 |
| Alexandria | 1,311 | 153,034 | 1,380,352 | 1,545 | 126,648 |
| All 27 | 7,674 | 1,056,885 | 8,785,920 | 25,778 | 863,719 |

The three occupied regions cost 900,818 bytes to download and 7,987,200 to expand before import. For the 27-package set the richer transport used 1,214,498 compressed and 11,530,240 expanded bytes. Omitting online detail attributes reduced those totals by 13.0% and 23.8%. Gzip levels 1, 6 and 9 produced 1,474,309, 1,056,885 and 1,055,719 bytes across the slim files. Level 6 keeps the established decoder and saves most of the available bytes. Level 9 saved only another 1,166 bytes overall and was larger for Cairo. These results compare gzip sizes only. No comparative mobile CPU measurement was made.

## Flutter working set

Transport files are parsed into a searchable application database. All sizes below are bytes. Index bytes are the benchmark's measured index contribution. Import time includes host processing. Each slim region used a fresh store. The combined full row is a separate measurement using legacy NDJSON.

| Fixture | Gzip | Expanded input | Working SQLite | Indexes | Install ms | Rows/s |
| --- | --- | --- | --- | --- | --- | --- |
| Alexandria | 153,034 | 1,380,352 | 12,107,776 | 10,158,080 | 10,654 | 123.052 |
| Giza | 162,704 | 1,474,560 | 12,275,712 | 10,190,848 | 15,848 | 88.655 |
| Cairo | 585,080 | 5,132,288 | 42,098,688 | 34,910,208 | 44,022 | 112.626 |
| Combined full | 941,286 | 9,908,134 | 71,299,072 | 54,956,032 | 104,297 | 73.578 |
| Synthetic 10,000 | 326,275 | 4,055,048 | 45,019,136 | 40,108,032 | 43,184 | 231.567 |
| Synthetic 50,000 | 1,629,129 | 20,492,363 | 231,616,512 | 206,299,136 | 354,387 | 141.089 |
| Synthetic 100,000 | 3,257,708 | 41,038,962 | 471,199,744 | 420,270,080 | 719,847 | 138.918 |

The three independent slim working stores sum to 66,482,176 bytes including 55,259,136 index bytes. Adding the APK gives 155,210,504 bytes before Android installation and other data. The actual single-store full test used 71,299,072 bytes. A shared store for all slim regions may reuse common metadata. The independent sums are an estimate for that configuration.

The timed-out synthetic test left 1,341,792,256 bytes in the partial database plus 11,972,760 in the journal and 9,764,760 compressed input. That is 1,363,529,776 simultaneous bytes, excluding an existing store, other temporary files and the APK. Measurements were saved to timeout-sizes.json before removing only this generated scratch fixture. A linear tripling of the completed 100,000-row result suggests 1,413,599,232 bytes for the database alone, or 1,502,327,560 including the APK. This extrapolation is not a completed import. Real multilingual data can cost more. At 100,000, indexes consumed 89.2% of the file. Recompressing archives cannot fix that cost. For atomic replacement reserve space for the old working store, the new store, compressed and expanded inputs, journal and a safety margin. Peak storage on a real update remains unverified.

## Smaller alternative measured separately

| Synthetic rows | SQLite bytes | Added indexes | Gzip bytes |
| --- | --- | --- | --- |
| 10,000 | 1,810,432 | 757,760 | 927,508 |
| 50,000 | 9,125,888 | 3,756,032 | 4,771,301 |
| 100,000 | 18,358,272 | 7,589,888 | 9,588,384 |
| 300,000 | 55,705,600 | 22,777,856 | 28,629,482 |
| 500,000 | 93,241,344 | 38,174,720 | 47,652,734 |

The [compact experiment](PLACES_BENCHMARK_REPORT.md) at 300,000 used 55,705,600 bytes with integer spatial keys and a small FTS projection. APK plus this file is 144,433,928 bytes. This omits the current private working schema, long real names, fuzzy search parity, installation overhead and safe update space. Prototype direct read-only region queries with a small writable overlay, retain server detail fetches and separately test Arabic aliases, cross-region ranking, low storage and rollback before replacing the active store. No production schema switch was made.

The backend projection and PostGIS capacity test are in the [benchmark report](PLACES_BENCHMARK_REPORT.md) and [free tier report](PLACES_FREE_TIER_REPORT.md). Measurements come from the private national-pilot logs, verified-slim.log, verified-regions.log, apk.log and the benchmark fixtures described there.
