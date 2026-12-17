# Nearby discovery and national replay · 16 December 2026

**17 December 2026.** [API-only catalogue, source import and branch results](../audit/PLACES_API_CUTOVER.md) and [release and rollback](../deployment/PLACES_API_CUTOVER.md) supersede earlier archive instructions and counts. Production remains unchanged.

**Hold production.** The isolated clone gained 1,344 discoverable IDs and hid 19 old listings. The net change is +1,325, from 7,674 to **8,999**. Only Cairo, Giza and Alexandria have discoverable rows. [All 27 governorates, 50 bilingual categories, mappings and exceptions](PLACES_COMPACT_COUNTS.md) · [Resume and release](../deployment/PLACES_COMPACT_RELEASE.md).

## Source decisions

The November pair contained 285,730 OSM and 324,073 Overture records, or 609,803. Replayed the older OSM file separately, including exclusions. Its 7,055 mapped outcomes are historical. Overture was unchanged. The current December OSM file contributed 286,446, its missing-tag supplement 14,901 and Overture 324,073. Total **625,420**. The release manifests, raw envelopes, original provider timestamps where supplied, source ID, decision line, SHA-256, canonical link and license evidence remain in the private checkpoints and staging data. The four replay hashes were checked again on resume.

| Current source | Eligible activity | Review | Excluded |
|---|---:|---:|---:|
| OSM | 7,146 | 5,158 | 274,142 |
| OSM supplement | 0 | 6,506 | 8,395 |
| Overture | 31,213 | 49,793 | 243,067 |
| Total | 38,359 | 61,457 | 525,604 |

Exclusions cover 486,366 outside the activity mapping, 36,321 irrelevant activities, 1,926 prohibited primary activities and 991 private access records. Unmapped here means no supported rule in this version. Some will be false negatives. Review contains 38,465 unknown activity, 18,141 weak existence evidence, 4,845 mixed activity, two invalid names, two temporary closures and two unverified. The original reconciliation had 24,621 preliminary candidates and 14,193 area holds. Of these preliminary candidates, 24,564 still qualify. There are 13,795 additional observations passing the new rules.

The pipeline reuses the project's exact primary and ancestor mapping, secondary taxonomy evidence, multilingual names, existing brand clues, lifecycle and license checks. Tea rooms, juice shops, food courts, skate parks, playgrounds, sports clubs, yoga studios, fitness facilities, diving centres and food truck stands now have explicit mappings. All fit existing IDs and icons. No new categories, subcategories, translations or seed rows were required. Sports and social activities remain distinct from dance clubs. Mobile phone shops, bar-and-grill primaries and instructors without a venue are excluded. The existing ingestion policy and regression test explicitly exclude positive OSM alcohol-service evidence, including incidental service. Names can prompt review. Name clues alone do not authorize publication.

[Overture's confidence documentation](https://docs.overturemaps.org/guides/places/) describes relative existence evidence with provider differences and a separate operating status. In the isolated replay, a missing score or a score between 0.50 and 0.70 can pass with a valid normalized telephone and an Egyptian address of at least eight characters. The address is a provider freeform field. This is an uncalibrated heuristic, with no independent phone, address or opening check. It recovered 12,900 observations, 465 now linked to visible IDs. The normal importer still honors its configured threshold. Validate precision and provider-specific errors before extending the exception beyond the clone.

Additional evidence totaled **35,424**. Reclassified 35,031 GeoNames rows, with 34,291 outside the feature list, 739 clipped leads and one unresolved. Recounted the dated review files for Wikidata (160 type/identity reviews and one unresolved), Burger King (29 branch reviews and one unresolved), McDonald's (159 and one unresolved) and Domino's (42 rights holds). Those 393 cached observations retain prior decisions. No new upstream download, independent Foursquare source, chain-rights clearance or automatic merge occurred.

## Identity and geography

The private PostGIS evidence table has 38,359 unique provider keys. The retained audit resolves 8,998 of these to visible places and 16 to hidden IDs. One old visible OSM ID has no current eligible observation. Absence is insufficient closure evidence. **22,795** eligible observations still require area resolution, including 14,160 previous ambiguous or unverified areas and 8,635 new area holds. Another 3,829 have an existing neighbor, 827 have a peer conflict, 715 have an ambiguous match, 68 have an earlier match proposal and 1,111 previously new candidates were not inserted. These are mutually exclusive primary outcomes. Their physical destination count is unknown.

The December reconciliation, independent polygon checks, current PostGIS boundaries and the existing branch writer remain authoritative for staging geography. Coordinates are never moved to a district centroid. The V2 publication view, API filters and Meetup rely on a verified area. The 52 verified area polygons cover only part of the country. Eligible rows elsewhere remain explicit evidence pending area support. Distances in the recovery exclusion window are conservative angular comparisons at Egyptian latitudes. The pass withholds neighbors using normalized name, brand, address and category. The importer additionally checks source identity, branch and contact evidence. Potential OSM upstream records are withheld by dataset. No redirect or historic identity merge was performed. A unique canonical ID cannot prove uniqueness in the physical world.

| Selection | Examined | Inserted | Skipped |
|---|---:|---:|---:|
| Prior OSM candidates | 210 | 62 | 148 |
| Prior Overture candidates | 1,779 | 791 | 988 |
| Recovered isolated OSM | 6 | 6 | 0 |
| Recovered isolated Overture | 498 | 498 | 0 |

The previous 8,028 baseline IDs and 25 pilot inserts comprise the 8,053-row starting clone. SQL compared every original place row, with 8,053 equal and zero missing, and confirmed source links remain. Each of four selection digests replayed with zero inserts. Staging holds 9,410 distinct IDs, 411 hidden. The conflict pass found nine same-name proximity flags, three district and four governorate conflicts across both pilots, including three earlier flags. Thirteen of this run's 1,357 inserts are hidden. Separately, 14 previous bar-and-grill and five swimming-instructor listings are suppressed. No place row was rewritten. No production growth. Of 8,999 visible records, 8,993 have unknown operational status. No operational status was independently verified.

| Governorate | Visible | Added visible |
|---|---:|---:|
| Cairo | 5,751 | 805 |
| Giza | 1,716 | 314 |
| Alexandria | 1,532 | 225 |
| Other 24 combined | 0 | 0 |

## Application and storage

App composition now selects nearby-only mode. Legacy archives, transfers and regions remain for compatibility and tests. The new path bypasses national bootstrap and disables region installation. A transaction removes replaceable old public place, details, coverage, staging and recommendation data. User pins and saved locations use separate storage. The old public cache offers no evidence of attendance. Retention stores one row per ID with independent nearby, outing, verified visit and availability fields. It scopes the working set to one account, switches account by clearing the working set and checks owner on reads. No rating, media or tile binaries are copied. Integer microdegrees, a primary key and bounded scans replace FTS and RTree for these rows. Existing legacy index structures still occupy some metadata space.

A fresh accepted fix with accuracy at most 100 m is rounded to 0.001 degrees for sync. Movement beyond 0.007 degrees latitude or 0.008 longitude replaces the anchor. No new track is kept. The existing previous-fix feature is separate. The default radius is 5,000 m, with a 5,000-place cap ordered by distance and ID. Configure DISCOVER_RADIUS_METERS and DISCOVER_NEARBY_LIMIT within server bounds. One previous set can use spare rows for up to six hours below 35 MB when revision agrees. It loses priority on pressure, expiry or revision change. The user can keep searching online without granting location permission. Without a new fix after restart the nearby set can stay stale. No background GPS collection was added.

Authenticated history covers the 1,000 most recent distinct selected places from accepted past outings. GPS or approved manual arrival is required for the extra visit reason. Proximity, plans and bookmarks confer no visit. Unavailable historical places keep an ID and reasons while the outing retains its original authoritative snapshot. Membership changes and account switches trigger reconciliation. A visit change alone may wait for refresh. Startup, foreground, reconnect, catalog updates and manual refresh reuse the existing lifecycle. Default freshness is 15 minutes, with exponential failure gating on ordinary checks. Explicit requests bypass that gate. The client serializes updates. Cursor and changes commit together in batches of 250 within a transaction. The private and nearby requests have separate checkpoints. Cross-request atomicity is not guaranteed.

The 100,000,000-byte target covers the public places database, WAL, SHM and rollback journal. The nearby connection requests a main-file ceiling of 44% of target and a 1 MiB retained journal limit, checks physical headroom at 88%, reuses free pages and requests a truncating checkpoint after writes. Large legacy freelists trigger a one-time best-effort VACUUM after migration. A large inherited file, a locked WAL, concurrent readers, temporary compaction files, a disk-full condition or other writers can exceed the target or prevent refresh. VACUUM may need a second copy. File size after deletion can stay high. The device-only private pins DB, images, native map tiles, existing transfer scratch files and other app data are separate and unmeasured.

| Windows Flutter FFI fixture | Rows after commit | Main + sidecars bytes | Import ms | Sample search ms |
|---|---:|---:|---:|---:|
| Real Cairo API page | 1,299 | 749,568 | 75 | — |
| Synthetic first set | 5,002 | 2,433,024 | 715 | 19 |
| Move 1 | 5,002 | 4,706,304 | 525 | 16 |
| Move 2 | 5,002 | 4,718,592 | 528 | 18 |
| Move 3 | 5,002 | 4,718,592 | 414 | 11 |

These are individual settled samples. Sidecars contributed zero at measurement. The final synthetic file had 555 reusable pages. ID offsets are not phone population measurements. Two personal rows survived each move. Tests cover stale cursor rejection, failed transaction rollback, retry, name updates, additions, hiding unavailable places, retained visit flags, simulated headroom failure, owner isolation, private pin migration, previous-area retention, distant search, offline results and no persisted browsing. Abrupt process death, true ENOSPC, native platform upgrades and transient peak usage remain unverified.

## Online performance

The client requests stable 0.01 × 2^level degree cells in batches of at most 12. It buffers the viewport, prioritizes center cells, serializes requests, skips obsolete work, and shows local and cached results progressively. In-motion observations are throttled to 160 ms while dragging. Shared requests can finish after cancellation. The 45-second LRU caps 192 entries and an estimated 15 MB of place data. A deliberately two-entry test ended at 3,934 estimated bytes and 12 fetches after coalescing, cancellation, panning and revisiting. Existing MapLibre clustering and card selection handle a bounded set. Cells return up to 160 rows, with a visible partial-results indicator. Counts are sampled at low zoom. There are no exact nationwide cluster totals. Native frame rate, tile absence on a device and actual process memory remain unverified.

Search is independent of map bounds unless explicitly scoped. Arabic folding, partial matching, bilingual labels, category/group, brand, area, governorate, vibe and optional distance are supported. A bounded local preview precedes the server result. Legacy rating and budget criteria have separate paths and do not have full offline parity. A trigram index on a UTF-8 hex expression allows candidate lookup under the pilot's C locale. Exact folded text is rechecked. Both museum and متحف probes used the bitmap index. The measured index was 811,008 bytes. Search has no external service. The ranking is limited to 160 matches and does not promise transliteration or typo correction equivalent to the old local engine.

The new Express read path uses PostGIS and a process-local revision-keyed cache for public cells. The older SQLite server prototype stays disconnected. The server checks the head per request, coalesces cell misses and caps estimated cached data at 16 MB or 512 cells with 60-second expiry. Nearby and history changes use expiring opaque tokens over bounded ID fingerprints, 32 nearby and 64 owner-bound history bases per process, maximum age one day. A cold or evicted base returns a bounded reset. Any global revision can require a new nearby query. History re-reads membership on the server. Only changed rows and removed IDs travel on a valid delta. Suppression takes effect after the next valid refresh or cache expiration. No live Cloudflare object or cache was changed.

| Loopback API, 20 serial requests per row | Rows | Body bytes | p50 / p95 ms | Head / data queries |
|---|---:|---:|---:|---:|
| Two cells | 320 | 146,975 | 7.48 / 18.77 | 20 / 2 |
| Unchanged nearby | 0 | 182 | 2.80 / 3.98 | 20 / 0 |
| متحف | 44 | 22,397 | 14.05 / 25.07 | 20 / 20 |
| coffee | 160 | 71,334 | 32.74 / 40.13 | 20 / 20 |

Both searches reached three governorates. The initial Cairo page was 601,410 bytes. Cell hits were 38/40 (95%) on the deliberately repeated view. Two concurrent joins were seen separately. The entire API probe observed 92 head reads, 50 data queries and 38 hits, excluding private and fixture SQL. Node RSS point samples ranged from 163 to 181 MB including the test harness. No hosted throughput or SLO can be inferred.

Dense synthetic PostGIS nearest-5,001 queries returned the cap plus a truncation sentinel at all scales. Five-sample median times were 72.75, 342.97, 484.15 and 1,473.42 ms at 10k, 50k, 100k and 300k respectively. The temporary geometry tables and GiST indexes used 1,474,560, 5,824,512, 11,575,296 and 33,456,128 bytes. The transaction rolled back. These workloads omit visibility joins and intentionally concentrate points in one small area. Improve the dense shortlist and remeasure exact ordering before scaling. The full clone measured 183,146,175 bytes versus 144,209,599 for the pilot, including private evidence, test churn and a superseded trial index. Do not extrapolate those sizes to Neon.

## Verification and remaining risk

- Python discovery passed 24 tests, including a deliberate bad-evidence failure case. The selected Node ingestion, cache and catalogue run passed 24 with no skips. TypeScript no-emit passed. A fresh pilot copy accepted the final search migration. The isolated Express driver served the assembled Swagger paths and checked live public queries, invalid bounds on request counts, anonymous history rejection, synthetic owner isolation, expired cursors, temporary suppression and restoration. It does not exercise real authenticated positive history or the full production middleware stack.
- The final focused Flutter host run passed 32 with no skips, including the real fixture. An earlier run had two timing failures while the shared checkout's search debounce and tests were changing. Both passed on the current checkout. Dart analysis found 52 informational diagnostics, no errors or warnings. The initial flutter.bat runner stalled and was stopped. The installed SDK runner completed the checks. An ARM64 device-flavor debug build succeeded with a loopback API URL. No emulator or device was used. No benchmark of native RAM, frames, GPS, permissions or background execution was performed.
- Raw results remain under ignored backend/.places-data/national-pilot/compact. See last.log, dart-final.log, api-verified.log, scale.log, node.log, py.log, build.log, the selection manifests, normalized cohort and per-source checkpoint files. Historical reports document different versions. Do not sum overlapping runs.
- See [licensing review](PLACES_LICENSE_REPORT.md) and the [release plan](../deployment/PLACES_COMPACT_RELEASE.md). No legal clearance, signed notices bundle, actual hosting quotas, load test, release signing, production import, graph deployment, device acceptance, commit or push occurred.
