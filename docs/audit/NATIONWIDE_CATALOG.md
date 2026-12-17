# Nationwide catalogue rehearsal

## Controlled phases

1. Inspect V2, provider provenance, publication, mobile storage and Smart Meetup. Record live aggregate counts read-only. Keep existing work intact.
2. Apply stricter shared source policy. Verify the nationwide V3 archives and generate source-separated review evidence. Never infer verified cities from locality strings.
3. Use disposable PostgreSQL/PostGIS for set-based geography and reconciliation. Compare against existing IDs and retain uncertain matches. Measure verified coverage separately from raw coverage.
4. Extend the existing immutable snapshot and delta protocol and shared Discover store. Verify compatibility, integrity and rollback before enabling delivery.
5. Run isolated tests, measure real and scale-fixture performance separately, and document gaps. Require separate authorization for production changes. Keep schedules disabled.

## Decision on 16 December 2026

**Hold publication.** All 27 governorates passed source scope validation. The live directory has 8,028 visible physical branches across three governorates at revision 8699. This is 2.68% of the numerical target before the stricter policy review. No new venue was approved, added or enriched in production. No live row was deactivated or merged. The number of currently eligible unique places has not been certified. A raw count above 300,000 cannot establish that target.

One published OSM restaurant has explicit alcohol service tags. A read-only Neon check confirmed the stored tags and published state. This is evidence about a source record, not a fresh on-site verification. Prioritize the record marked `prohibited_primary_source` in the local review file, then nine irrelevant records and 366 ambiguous cases. Do not label the remaining 7,652 sources as certified. They had no signal under these specific checks. No brand-wide suppressions or deletions are warranted.

The [full coverage tables](NATIONWIDE_COVERAGE.md) break down raw inputs, decisions, categories, served areas and district gaps. The [365-district CSV](NATIONWIDE_DISTRICTS.csv) is an independent diagnostic. Prioritize polygon and alias review in Greater Cairo, especially Qalyubia, then the Red Sea, South Sinai and Matrouh. In the coastal group alone, Red Sea and South Sinai have 3,045 preliminary observations between them. Avoid replacing city or district polygons with governorate centroids. Area links and existing UUIDs must survive each review.

## Inputs and rights

| Source | Evidence processed | Terms and limitations |
| --- | --- | --- |
| [Geofabrik Egypt](https://download.geofabrik.de/africa/egypt/) | 285,730 cached observations from 13 November 2026. 6,891 preliminary candidates. | © OpenStreetMap contributors, [ODbL 1.0](https://www.openstreetmap.org/copyright). Includes the national clipping layer. |
| [Overture Places](https://docs.overturemaps.org/attribution/) | 324,073 cached Egyptian observations from 2026-11-18.0. 17,644 preliminary candidates. | Apply each contributor's license and notice. The file includes 6,781 Foursquare and 1,478 AllThePlaces source references. References can overlap. |
| [Foursquare OS Places](https://docs.foursquare.com/data-products/docs/access-fsq-os-places) | No separate live download. The adapter accepts a reviewed local OS Places Parquet file filtered to EG. | [Apache 2.0 and NOTICE](https://opensource.foursquare.com/places-notice-txt/). The portal requires authenticated access. No portal credential was available. |
| [All The Places](https://github.com/alltheplaces/alltheplaces/blob/master/API.md) | 232 rows from the Egypt Burger King, McDonald's and Domino's files. 188 branch reviews, two outside unique coverage and 42 rights holds. | CC0 data with additional provenance review. The Domino's metadata says robots rules were ignored. Keep these quarantined. No sites were scraped. |
| [Wikidata](https://www.wikidata.org/wiki/Wikidata:Licensing) | 161 observations from a bounded Egypt class query. 160 in scope and one unresolved. | Structured data under CC0. No articles, photos or unsupported claims. |
| [geoBoundaries](https://www.geoboundaries.org/api/current/gbOpen/EGY/ADM2/) | 365 polygons from OCHA ROMENA/HDX and CAPMAS, representing 2020. | CC BY 3.0 IGO as recorded by the layer. Boundary ID EGY-ADM2-37247803. Review changes since 2020 before promoting any polygon. |

No independent government, municipal or tourist directory with verified bulk redistribution terms was approved. A government [open-data policy](https://mcit.gov.eg/Upcont/Documents/Reports%20and%20Documents_1412026000_Open_Data%20Policy_14012026.pdf) alone does not establish the license of an individual file. No paid API or private user data was used to source venues. The November extracts were reused after SHA-256 and point checks. They are dated evidence. Recheck current releases and closures before any production action.

Follow the [OSMF collective database guidance](https://osmfoundation.org/wiki/Licence/Community_Guidelines/Collective_Database_Guideline_Guideline). Keep original artifacts and review queues separate. Treat the conflated public catalogue conservatively as derived where OSM points or boundaries contribute. Before distributing, review share-alike, the public offer of underlying data, incompatible sources and the separation of proprietary data. Preserve the notices under `backend/licenses`, the in-app attribution and `GET /api/places/licenses`. Full license texts are not embedded in the transport. Never publish the evidence directory, pending rights material or database backups.

## Staging and reconciliation

The 609,803 primary observations produced 580,417 rejections, one invalid name, one closed observation and 29,384 records requiring further evaluation. The 24,535 preliminary candidates are part of that last group. The two supplementary providers add 393 observations that stay outside this funnel. No threshold was relaxed. Arabic and English names trigger review for suspicious terms. Reliable prohibited tags take precedence. Retail coffee shops and unsupported commercial categories are excluded. A bakery requires dine-in evidence. No absence or uncertain text triggers automatic closure.

The standalone national audit verifies both V3 manifests, exact scopes, release metadata, boundary ownership and file hashes before normalization at confidence 0.70. Output retains original provider ID and line number. Keep original artifacts with their exact checksums. The comparison uses a local V2 reference copy, 1,000-row inserts into temporary PostgreSQL tables, a GiST index, PostGIS polygon checks and the shared physical identity matcher. It tests nearby rows within 0.0007 degrees before exact distance and contact checks. It conservatively withholds multiple matching areas. The production resolver can additionally resolve strictly nested areas. Decision counts are mutually exclusive per observation.

| Outcome | Count |
| --- | ---: |
| Known provider identity and no earlier flag | 7,608 |
| Missing or ambiguous verified area | 14,136 |
| Ambiguous nearby match | 749 |
| Duplicate match under the current rules | 33 |
| Potential relocation over 250 m | 2 |
| Preliminary unmatched additions | 2,007 |

The comparison evaluated 38,048 nearby candidate pairs in 6.86 seconds including staging, baseline checks and output. The unmatched leads comprise 1,213 Cairo, 369 Giza and 425 Alexandria. They still need rights, status, brand, duplicate and field review. Do not add them to the served count. The baseline had zero duplicate groups on normalized name, exact coordinates and category, which cannot rule out approximate matches. No invalid stored point or failed area/governorate containment was observed. This does not independently certify the international boundary.

Neon read-only aggregates showed 101,113,856 bytes for the entire V2 database, 52 areas, 21 linked brands and 100 brand-linked branches. Every existing row had release, license and attribution fields. The split was 1,981 OSM and 6,047 Overture. Explicit Arabic names numbered 934, English names 915, both 706 and original-name-only 6,885. An original name can be Arabic or English even when language fields are absent. No automatic translations were assigned.

The isolated rehearsal used 24 existing Prisma migrations, reference seed data and an existing public catalogue fixture with 8,028 rows. It was not a full production clone. A custom-format dump restored to a separate database with 8,028 visible records. Ten reversible place suppressions left 8,018 visible and 8,028 physical rows. The resulting local delta from revision 8700 to 8720 contained exactly ten place tombstones. Deactivating those rehearsal suppressions restored 8,028 visible rows. No production migration, data write, publisher, recurring job, infrastructure change or device run occurred.

## Distribution and measurements

Neon remains authoritative. The existing transactional change ledger, advisory lock, notification and polling job, verified R2 uploads, immutable keys, conditional manifest publication, retention and compact API fallback remain the only publishing path. The optional gzip SQLite transport uses a sequence primary key and public compact JSON payloads with the header at sequence zero. It is regenerated from the verified public file before upload. The client reads it as data and builds its own indexes in the existing origin-scoped SQLite catalogue. This avoids swapping open WAL files or accepting remote triggers and views. Private stores are separate. The backend serves the manifest SHA-256 over the trusted version API. A checksum mismatch invalidates the download. No independent offline signing key is used.

| Local measurement | Result |
| --- | --- |
| Primary audit wall times | OSM 61.79 s, Overture 108.94 s |
| Rejection staging | 1,000 review upserts in 1.074 s with test payloads and rollback |
| Export with prior archive and delta | 6.12 s including CLI startup |
| Full NDJSON | 10,354,199 bytes to 984,680 bytes, 90.5% smaller |
| Full SQLite transfer | 11,161,600 bytes to 1,159,729 bytes, 89.6% smaller |
| Gzip level 6 local replay, compression and expansion | NDJSON 85 and 127 ms, SQLite 83 and 17 ms. Single Python file passes, separate from exporter time. |
| Regional gzip | Cairo 611,222 bytes, Giza 167,868 bytes, Alexandria 153,366 bytes |
| One ten-deactivation delta | 509 bytes. No production median available. |
| Installed Flutter public store | 74,412,032 bytes, including 57,331,712 index bytes |
| Windows host install with 8,028 places and 8,185 records | NDJSON 14.465 s, SQLite 12.622 s. Separate runs, no network. |
| Windows warm P50 / P95 after SQLite transport | Viewport 26.9 / 44.5 ms, search 11.2 / 72.1 ms, fuzzy 12.5 / 68.3 ms, filters 3.9 / 5.1 ms. Eight samples each. |
| Loopback PostGIS P50 / P95 | 50-row viewport 17.4 / 22.5 ms, two-origin Smart Meetup 178.8 / 211.5 ms for 50 candidates. Twenty warm samples each. Routing excluded. |

The SQLite archive was 17.8% larger over the wire. Keep it optional pending mobile measurements. At least 86.7 MB would be occupied by the measured working store plus both the compressed and expanded SQLite transport files, before journal, staging or prior copy overhead. This is not a safe minimum free-space recommendation. The tests recorded process memory before and after import, not peak memory.

Cloudflare inspection identified the existing public bucket `yalla5roga-public-catalog` and a separate private bucket. The public bucket had seven objects with 2,084,485 payload bytes and 676 metadata bytes at 11:50 UTC on 16 December. No custom domain was attached. The device profile uses an r2.dev endpoint. The local full release with both formats and regional files occupied 3,079,380 bytes. At that size, retaining 30 releases would use about 0.0924 GB before deltas and older releases. With 30 releases, 300 writes and 100,000 origin reads per month and unused account-wide Standard free allowances, modeled additional R2 charges are $0 under the [published pricing](https://developers.cloudflare.com/r2/pricing/). This is a scenario, not an invoice. Neon compute, hosting, CDN plans, production traffic and 300,000-place costs remain unmeasured.

## Verification and remaining gates

The final run passed 66 backend tests, one separate publisher database test and one batched staging database test, all without skips. Fifteen Python tests passed. Flutter passed 64 host tests plus separate real-data benchmarks for both archive formats. TypeScript no-emit and scoped Dart analysis passed. Isolated served Swagger checks covered discovery, incremental results, private search scoping, roster privacy, initialization and invalidation. The publisher suite covered direct SQL changes, import deferral and tombstones. Storage tests used test doubles. No hosted Swagger acceptance, real R2 write, device run or live Valhalla routing was performed.

Release is blocked by the existing prohibited signal, incomplete verified geography, unreviewed candidates and source obligations, missing production CDN verification and missing 300,000-row end-to-end measurements. No claim of zero prohibited places, zero physical duplicates, complete bilingual coverage or performance parity is justified. The audit holds candidate match results in memory and the R2 adapter still buffers individual compressed packs. Accepted writes still use individual Prisma calls for some venue relations. Storage exhaustion and process interruption have partial recovery coverage. A proactive device free-space check, production-grade memory bounds, full-scale import tests and a device benchmark remain open. Source policy changes apply on ingestion and review. They do not retroactively suppress existing live rows. Ranking diversity, standalone remote Foursquare acquisition, automatic approval of new areas, new administrative levels and background OS scheduling were not implemented in this change.

See the [operator commands](../development/NATIONWIDE_OPERATIONS.md) and the [existing ingestion and publishing guide](../development/PLACE_CATALOG.md).
