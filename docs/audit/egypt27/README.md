# Egypt catalogue continuation

The [isolated follow-up](review/README.md) supersedes these counts. This report documents its unchanged source checkpoint.

17 December 2026 · Isolated PostgreSQL 18 and PostGIS · Production release on hold

[All 27 governorates, categories, source contributions, brand details and scale tests](results.md) · [Audit counts, confidence bands, sample strata and SQL plans](audit.json) · [Map and Meetup probes](probes.json) · [Release procedure](../../deployment/PLACES_API_CUTOVER.md) · [Original cutover evidence](../PLACES_API_CUTOVER.md)

## Decision

The accepted local database is `yalla_test_egypt27_final`. The unchanged baseline is `yalla_test_compact`. Disregard the earlier exploratory `yalla_test_egypt27` clone. It has weaker source checks. No production write, remote deployment, object retirement, routing graph edit or Git publication was made.

| Measure | Verified baseline | Final rehearsal |
| --- | ---: | ---: |
| Destination observations | 625,420 | 625,581 |
| Eligible observations | 38,359 | 36,787 |
| Excluded | 525,604 | 524,069 |
| Pending classification | 61,457 | 64,725 |
| Canonical identities, including historical and held | 9,410 | 20,180 |
| Discoverable | 8,999 | 19,408 |
| Brands | 98 | 98 |
| Attached branches | 701 | 792 |
| Governorates with public results | 3 | 27 |
| Verified area rows | 52 | 1,423 |

Canonical growth was 114.45%. There are 10,770 additions, comprising 10,581 formerly eligible observations, 180 formerly excluded, one formerly pending and eight from previously unlinked Wikidata data. The source additions comprise 1,035 OSM, 9,727 Overture and eight Wikidata. We retained every prior ID, including 411 previously unavailable. A further 358 older records with conflicting evidence and three new branch candidates have reversible holds. Visibility is 8,999 − 358 + 10,770 − 3. Existing archived or suppressed identities do not count toward a target of eligible destinations. The verified upper result here is 19,408 visible database records. No site-by-site guarantee of uniqueness, opening status or nationwide completeness is possible.

All 525,604 prior exclusions and all 61,457 pending rows were evaluated. Of the exclusions, 523,918 stayed excluded, 293 became eligible and 1,393 need review. Of the prior review set, two became eligible, 145 were excluded and 61,310 still need review. New checks also moved 1,934 previously eligible observations into review and excluded six. Eligibility is a category and evidence decision. The geographic and duplicate queues are additional constraints. There are 13,129 eligible rows without sufficient geography, 4,216 possible duplicates, 18 linked observations and three held branch additions. [The decision matrix](results.md#decisions) separates these outcomes. Pending venue types, missing categories, absent names, status uncertainty and weak evidence remain distinguishable.

The 300,000 target would require many additional licensed sources. Even turning every eligible observation into a separate venue would yield only 36,787. The next practical priorities are updated official district polygons for Qena, Sohag and coastal settlements, primary branch feeds with explicit redistribution rights, and opt-in venue submissions with independent validation. Focus review on underserved areas first. Across the 24 governorates beyond Cairo, Giza and Alexandria, 6,354 visible places now account for 32.7% of discovery. Qena has only two, North Sinai 20 and New Valley 21. Each governorate has been tested but coverage remains partial.

## Source rights and quality

The private source registry is joined to the baseline by provider, ID and line. Archive checksums are pinned in [the replay tools](../../../backend/scripts/egypt27/). The provider table in results.md gives source releases, imported, eligible, pending, excluded, legacy, new and matched counts by exact license combination. One legacy OSM identity has no matching row in the frozen cohort and remains preserved. Geographic reference and evidence-only batches are accounted separately.

| Source and scope | Release and use | Rights and limitations |
| --- | --- | --- |
| [Geofabrik Egypt](https://download.geofabrik.de/africa/egypt.html) / [OpenStreetMap](https://www.openstreetmap.org/copyright) | 15 Dec 2026. 286,446 ordinary and 14,901 supplemental observations. Also used for administrative shapes. | © OpenStreetMap contributors. ODbL 1.0. Carry credit, license link, database access and applicable share-alike obligations through redistribution. Many roads, private sites and uneven locality tags. Overpass would substantially duplicate this material. |
| [Overture Places](https://docs.overturemaps.org/attribution/) | 2026-11-18.0. Egypt, 324,073 records. See individual provider combinations in results.md. | Preserve Overture and dataset attribution. Include CDLA-Permissive-2.0 text, CC0 where present and [Foursquare](https://docs.foursquare.com/data-products/docs/access-fsq-os-places) Apache 2.0 license and repository NOTICE where present. Source confidence is not proof of opening or type. |
| [Wikidata](https://www.wikidata.org/wiki/Wikidata:Licensing) | Local 16 Dec batch, 161 museum, park and theater records. No claim of a same-day entity revision. 73 eligible, eight new. One point outside matching comparison polygons is held. | Structured facts CC0. Keep Q IDs and credit. No media or article text. Mixed precision and historical institutions require checks. |
| [geoBoundaries EGY ADM1](https://www.geoboundaries.org/api/current/gbOpen/EGY/ADM1/) | EGY-ADM1-46179711, 2017, 27 OSM/Wambacher features | ODbL 1.0. Historical corroboration only. It shares OSM lineage, so agreement is not independent official certification. |
| [geoBoundaries EGY ADM2](https://www.geoboundaries.org/api/current/gbOpen/EGY/ADM2/) | EGY-ADM2-37247803, 2020, 365 features. Area evidence only. | CAPMAS, OCHA ROMENA/HDX and geoBoundaries. CC BY 3.0 IGO. Arabic translations and area selection are modifications. Duplicated names and dated borders. |
| [GeoNames Egypt](https://www.geonames.org/export/) | Latest row update 16 Dec 2026. [35,031 rows screened](https://download.geonames.org/export/dump/), 532 outing features staged separately, 422 with an area, 27 local name/category matches within 100 m. [Breakdown](geonames.csv). | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), credit GeoNames, indicate filtering. Zero standalone approvals and zero new venues. Library shelves and parking appeared as destination features. |
| [Egyptian monuments](https://egymonuments.gov.eg/terms-and-conditions/), government and brand directories | Reviewed for further coverage. No directory content incorporated. | Public accessibility alone does not grant collection and redistribution rights. Keep the earlier 232 chain candidates outside the catalogue. Same restriction applies to unlicensed tourism lists. |

Do not distribute a combined extract until database obligations, attribution surfaces, original notices, downstream license compatibility and change notices have been reviewed. Data from external services was collected only at country scope. No user locations were submitted.

## Geographic and identity checks

The replay rejected geometry without usable parent or boundary evidence. Of 8,292 OSM polygons and 365 reference districts, 8,497 were covered by a current governorate. Current parent containment and valid geometry are mandatory. Require the historical parent to cover OSM areas and at least 95% of an ADM2 district's area. Every newly published point must lie strictly inside one verified area, inside the current parent and inside the comparison parent. Boundary-only, mismatched and ambiguous cases stay held. New Valley versus Sohag is a concrete disagreement. The original verified areas were preserved. All prior visible rows passed current area containment. Of prior eligible visible observations, 304 failed the additional dual-vintage join, mainly because the 2017 Cairo outline differs. Check these before rollout. No blind coordinate swapping or nearest-city assignment.

The application uses country → governorate → area → physical place. The private city evidence table links 156 areas with one containing bilingual OSM town or city. It does not create a fictitious city for the remaining areas. Authoritative city coverage and additional city-facing client integration remain incomplete.

Three samples per available governorate and prior review/exclusion reason, or all when fewer, gave 556 examples. Aggregate tokens were inspected for all 27. This is deterministic stratified review, not human verification of every source. The old 212,725 figure counts residential roads classified outside the taxonomy. 213,524 carry that primary token. The complete tag check found 213,526 including two with primary historic tags. None were promoted. The replay quarantines generic names, prohibited or uncertain uses, medical and real-estate conflicts, weak historic-site and mall labels, and private or infrastructure features. It recovered bookstores and juice shops as explicit bilingual IDs and used supported parent categories for markets, recreation and heritage. There are 108 bookstores and 47 juice shops. New operational status stays unknown pending evidence.

All prior 9,410 place-source rows represented individual canonical IDs. That does not rule out pre-import conflation. The 2,084 proximity pairs between old records are review candidates, not established duplicate counts. Zero prior merged identities were split. The replay used folded Arabic/English aliases, trigram similarity, category, coordinates, source IDs, addresses, brand keys and contact fingerprints. Phone and web hashes are supporting matches, not verified ownership. Near cross-script pairs are held conservatively. Transliteration is available in local search. Full transliteration-based entity resolution and verified building/unit footprints remain gaps. No rows were deleted. Eighteen two-member components with matching name, category, area, ≤20 m and matching contact or substantive address attached to one identity. The private links ledger retains the source pair and evidence. To reverse a mistaken attachment, first hold the disputed source, restore it as a pending observation, verify the correct venue and transactionally repoint only that source. Preserve the original physical place, user references and prior ledger.

All 98 brands and 701 original attached places were checked, including the 558 from the preceding branch job. 414 source labels matched directly and ten were reviewed aliases. 277 historic links still need branch-specific proof. They remain intact for compatibility. Brand verification is separate from venue eligibility. There are 21 verified and 77 unverified brand identities. The old branch script now requires per-place explicit source evidence. The new run proposed 94 additional attachments, withheld three near existing canonical pins and kept 91. A further 175 source labels lacked a unique supported assignment. Of 792 total links, 782 are visible. Never present historic uncertain links as certified branches. Branch-specific names, addresses and coordinates stay on physical places.

## Application and performance checks

The path remains PostgreSQL/PostGIS → Express/TypeScript → Flutter repository → bounded SQLite or short-lived RAM. Public compact POST requests use request validation and the application rate limiter. Personal history requires authentication and derives the owner on the server. The new history response distinguishes saved favorites, accepted confirmed outings, accepted past outings, verified arrivals and owner reviews or saved-location references. The last group exposes only a public place reference. Unavailable places lose discovery fields. One row holds the independent flags in SQLite. New columns are added in place and older history responses retain the old participation meaning. Save changes request a refresh. The backend limits this projection to 1,000 distinct places, upcoming then saved then recency. Overflow sets limited. A missing projection row does not delete the source history. Only one account's local projection is accessible at a time.

The nearby defaults are 5 km, 5,000 records and 100,000,000 bytes. The new DISCOVER_MOVEMENT_METERS default is 800 m on either axis, approximated at Egyptian latitudes. Location fixes are rounded locally. Freshness defaults to 15 minutes. Startup, resume, reconnection, meaningful movement and explicit refresh use the existing sync flow. Without GPS, saved places and remote search remain available. With no network, local discovery and the saved list work independently of basemap tiles. Support for offline map tiles is separate. Varying GPS and network behavior still need device testing.

The cursor binds to a request scope or authenticated user. The server compares bounded ID fingerprints against the current discoverable view. SQL triggers advance the revision. A missing, expired or restarted base gets a bounded reset. A revision change mid-read rejects the page. Nearby and history apply their own rows, removals and cursor in SQLite transactions. An interrupted write rolls back. The previous region can survive up to six hours within the same cap and revision, with available storage. The headroom check rejects unsafe writes. SQLite file bytes include database and indexes plus existing WAL, SHM and rollback journal. The client checkpoints after writes. Monitor failed refreshes, history overflow and the limited flag. Headroom failures defer refresh and do not provide a dedicated user-facing storage remediation screen.

The server keeps at most 32 nearby and 64 personal bases in process for up to one day. Hot cell pages use up to 512 entries, an estimated 16 MB and 60 seconds. Flutter uses up to 192 entries, 15 MB estimated and 45 seconds, coalesces reads, queues a batch at a time and skips obsolete work. Each batch has ≤12 cells. Directional prefetch uses spare slots. Search does not write remote pages to SQLite. The compact cap is 160 per search or cell with a limited signal. The existing paginated endpoints remain available. Dense discovery still requires narrowing filters or zooming. A process restart or load balancing can increase reset rates. Nationwide changes trigger a local radius re-query, so unchanged-cursor latency does not estimate changed-catalogue cost.

### Timings

[Paired nearby query evidence](nearby.json) uses the same loopback data and twenty alternating runs per query. With a GiST bounding box followed by a second spatial selectivity estimate, the planner scanned suppressions once per candidate. A trial covering index failed to fix the plan and was removed. Using the indexed box and exact spheroidal distance threshold returned identical ordered IDs in all 40 reads. SQL client p50/p95/p99 improved from 318.47/428.66/449.08 ms to 19.06/23.88/25.07 ms. The observed plans used places_location_idx and places_search_key_trgm. The application already pools queries through Prisma. No new paid service or database credential is required on mobile.

Express loopback samples include server middleware, response transfer and JSON decoding. Each row has 20 sequential requests. p99 here is a sample maximum. The preceding run on the same final clone measured 152.27/434.66/557.98 ms for the full nearby request before the query change. Host load and disk cache varied. Use the interleaved SQL comparison for attribution.

| Request | Rows | Response body bytes | p50 ms | p95 ms | p99 ms |
| --- | ---: | ---: | ---: | ---: | ---: |
| Nearby reset | 1,792 | 900,965 | 120.54 | 150.47 | 196.49 |
| Unchanged | 0 | 182 | 3.20 | 3.81 | 4.42 |
| Two cells | 320 | 159,747 | 5.87 | 6.41 | 38.05 |
| متحف | 65 in 10 governorates | 35,088 | 19.87 | 33.29 | 33.40 |
| coffee | 160 in 21 governorates | 81,015 | 43.92 | 54.24 | 54.42 |

A real suppression transferred 220 bytes and restoration 702. These are measured response bodies, excluding HTTP headers, TLS and radio overhead. Eight concurrent warm cell requests took 73.75 ms together. The paired-cell run had 38 hits in 40 reads. Entire probe counts were 145 head checks, 73 data queries, 54 hits and two joined requests. Maximum sampled Node RSS among those five rows was 291,991,552 bytes. It includes the full backend and runtime. Selected public catalogue relations used about 53 MiB including indexes. The isolated audit schema used approximately 490 MiB.

The six [scale results](results.md#synthetic-sql-benchmarks) compare unindexed and indexed PostgreSQL temporary rows with the same coordinates within each size. Individual scale JSON files contain EXPLAIN ANALYZE and buffers. They model spatial, text, delta fingerprint and candidate selection work. They exclude the complete production schema, authorization and routing and do not represent a million genuine destinations. No synthetic rows entered the accepted database.

The repository probe returned 50 distinct eligible cafés for Cairo–Giza and 50 for Cairo–Alexandria at a larger shared radius, and zero where the discs could not overlap. Median times were 29.76, 50.36 and 4.92 ms. The production path intersects origin extents, checks actual distances, applies preferences and eligibility, ranks a bounded set and routes only the downstream selection where authorized. Existing tests covered ranking, geographic and continuation logic and bounded matrix behavior. No live Valhalla matrix was executed and the routing graph was untouched. One nonempty cell was checked per governorate. See [probes](probes.json).

### Host SQLite

| Scenario | Bytes after checkpoint |
| --- | ---: |
| Fresh first 1,000 real nearby | 659,456 |
| All 1,792 real nearby | 1,069,056 |
| First 5,000 with two history references | 2,433,024 |
| Repeated 5,000 with history | 4,718,592 |
| After 27 moves with 1,000 nearby and three independent references | 4,718,592 |
| 5,000 nearby plus those three references | 4,718,592 |

The highest observed settled footprint was 4.72% of the decimal 100 MB target. Free SQLite pages were reused. The 1,792-place import took 186 ms after the smaller sample. Thirty local text searches took 1.94/3.49/4.07 ms p50/p95/p99. The real fixture directory contained only the database after checkpoint. WAL, SHM and journal contributed zero then. Peak mid-transaction files and mobile flash behavior remain unmeasured. The 27-viewport host run used public fixture centers and repeated dense sample pages to test memory pressure. It made 27 batches, kept 50 entries with estimated 14,938,450 bytes and changed persistent storage by zero. This is separate from the real API cell checks. These figures exclude APK size and other application data.

## Validation and recovery

[Selected test and benchmark output](verification.json) includes the HTTP before/after samples. Repository adapter sync and verification passed with 42 skills and 30 adapters. Neither command updated any adapter. The staged index checksum was unchanged.

* Node ran 327 tests serially on the isolated retention fixture. 326 passed and the private live Valhalla test skipped. Two initial failures were fixed by supplying the required confirmed destination and placing the Maadi test point within its polygon, including the corresponding privacy rounding expectation. A later two-test database run passed for history and the additional delta regression. The latter covers edits, category, brand, movement, suppression through eligibility, closure and deletion in a rolled-back transaction. The focused 305-test run also passed after taxonomy changes. These suites overlap.
* TypeScript no-emit passed. Python completed 24 tests. The expected negative evidence-identity case prints a child error and the suite ends OK. Swagger-backed HTTP tests and the compact verification script passed, including authentication failure, bounds, region-independent search, cursor loss, suppression and recovery.
* Flutter ran 73 tests with the real-file case skipped while the file was being generated. All five nearby tests subsequently passed with the real snapshot, giving 74 distinct exercised cases across runs. Dart reported 56 informational findings across the project, and 13 in the focused recheck, with no errors or warnings. No emulator, phone, signed build, live user session or live provider write was used.

The persistent artifacts are inside the ignored backend/.places-data directory. Keep these and the database under restricted access. Unsalted contact fingerprints remain sensitive. Never ship the audit schema, cached rows, local dumps, user information or development credentials.

1. Use the unmodified isolated compact clone as the template or restore national-pilot/compact/places-api-dec17.dump (SHA-256 6b22bdbcb3e5ebdd273c44310cf98a51f1569c4c165f5b2172f0d444ae691c59) into an empty local database. Confirm 9,410 canonical identities, 625,420 observations, baseline branch links and the supported PostGIS extensions. The base CSV digest is b9e8379ba508c2c66e9c0d4acd16790c701775ec83d02ade0afdd9ea4c341f72. Use a fresh isolated cluster for a clean replay when the named database already exists.
2. From backend, use the existing local fixture on loopback port 15469 and run `./scripts/egypt27/replay.ps1`. The guarded target is yalla_test_egypt27_final. The wrapper verifies pinned raw files, uses cached downloads, retries missing public files and executes separate transactional stages. Original raw data and classifications remain immutable. Batch extraction reads 2,048 rows at a time, writes a partial file then renames, and resumes by provider and SQL phase. An interrupted phase repeats the unfinished unit. A new release or changed rules require a fresh reviewed clone. Keep the original archives because upstream rolling URLs change.
3. Rerunning against the accepted clone preserved 20,180 IDs with sorted identity digest 0e7b1846ef69c515495a198d5d6f9d38. Run `node scripts/egypt27/compare.mjs` for SQL comparisons. Run `node scripts/egypt27/scale.mjs` only against the separate yalla_test_egypt_scale database with PostGIS and pg_trgm. The compact HTTP script uses `--egypt27` with the wrapper's test-only environment and temporarily suppresses then restores one public test venue. The Flutter test accepts NEARBY_FIXTURE pointing to the local real.json.
4. The final local custom archive egypt27/accepted-20180.dump has 222,185,322 bytes and SHA-256 c057b50475972ff69c4fd0ecda1592c4ba5bab20146a8dd5c4986861a146c7b4. Its TOC listed 1,110 entries. A full pg_restore with exit-on-error, no-owner and no-privileges into the empty yalla_test_egypt27_restore clone reproduced the identity digest and 19,408 visible rows. To roll back locally, select the unchanged baseline. Never restore these rehearsal dumps over live data.

### Release gates

Production is on hold. Review ambiguous branch links, duplicate clusters, disputed districts, moderation, source rights and attribution before approval. Reconcile the rehearsal IDs against the current production source registry and all user references. Review category policy v2, pins, multilingual filters, the new source and safeguards with the normal import pipeline. The replay is deliberately isolated. Future scheduled production imports will need the same evidence and moderation controls before enabling them. Do not run these fixture scripts against production.

After separate authorization, take and rehearse a fresh production backup. Apply reviewed additive policy and taxonomy changes, import through staged, idempotent batches, verify counts, authorization, current visibility and revision movement, then canary the API before rolling out Flutter. Compare per-region visibility and error rates, watch database load, limited flags, resets and account-specific retention, and test real permissions, reconnects, map outages, low disk and Valhalla. Keep old API contracts during the upgrade window. Roll back by stopping publication, restoring prior app and API versions, reverting only the staged changes by provenance and advancing the catalogue revision. Preserve subsequent user activity. Use point-in-time recovery to a separate restore target if the ledger is insufficient.

### Cloudflare

The historical inventory recorded 34 GETs, followed by 255 GetObject and 21 HeadObject requests on 16 December UTC. Clients could not be distinguished from verification probes. See the subsequent [deletion receipt](../../deployment/PLACES_API_CUTOVER.md) and [metro checkpoint](metro/README.md).
