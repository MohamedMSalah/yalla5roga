# Nationwide place synchronization verification

## Release decision

**NO-GO for production publication.** Database V2 supports every Egyptian governorate and the importer verifies administrative containment, source rights, classification and physical identity. The local reference rehearsal covers all 27 governorate polygons and 52 reviewed areas across Cairo, Giza and Alexandria. Complete area verification, full acquisition and device acceptance are release gates. The prior Alexandria release candidate of 1,355 venues is historical audit evidence. This report measures source observations and proposed canonical records from different artifacts and policy versions.

The work used the main Database V2 checkout, the existing importer, catalog eligibility view, Prisma lease and checkpoint tables, source and media records, catalog notification mechanism, and the existing Flutter place detail. The geographical-restructuring worktree and live services were outside the execution scope. The only forward migration adds six bilingual category rows and updates Egypt's active taxonomy policy. The Prisma schema and its baseline migration have the same structure and checksum as before the task.

## Implementation and controls

| Area | Result |
| --- | --- |
| Geographic coverage | A single registry supplies 27 ISO codes, aliases, OSM relation identities and bilingual names. Initial extraction uses source envelope queries. Final attribution uses valid WGS 84 polygons, exact point containment, verified V2 areas and deterministic nested-area handling. The producer reports missing and invalid area geometry. The reference review workflow accepts a checksum-pinned bundle with independently reviewed areas. |
| Sources | Geofabrik OSM PBF and Overture Places GeoParquet use the same checked NDJSON manifest and V2 importer. Overpass supplies exact-ID checks from the same origin as OSM. Wikidata enrichment verifies linked entities and can fill missing contact evidence. Broad supplementary discovery, government datasets and independent Wikidata-only venue creation remain outside the implemented coverage. |
| V2 catalog and identity | Existing provider identities bind to stable venue UUIDs before matching. Physical identity needs supporting branch evidence, and conflicts or insufficient evidence go to review. Classification applies active taxonomy and suppression policy. Curator-controlled fields remain protected, and licensed evidence can fill missing fields. Secondary taxonomy is retained as evidence because current V2 uses one canonical searchable primary category. |
| Synchronization | Manual and scheduled runs use the same pipeline. Read-only planning shares proposed identities across sources. Writable batches use one fenced lease, durable checkpoints, and atomic provenance and revision updates. Incremental replay recognizes unchanged snapshots and full mode rechecks them. Source disappearance does not change a place's operating status or visibility. |
| Media | Eligible published venues can retain verified Commons originals with exact branch evidence, SPDX rights, author, attribution and hashes. PDFs, unsupported media, unsafe destinations and unverified photos are filtered. Ambiguous or unavailable images keep placeholders. Existing approved Commons assets can be withdrawn on authoritative rights or availability evidence for a resolved attachment. Existing assets without a supported source lead require separate review. |
| Integration | Discover keeps the existing list, GeoJSON, detail and catalog-revision paths. Flutter details display approved photo credits. Smart Meetup candidate discovery uses the existing PostGIS shared reachable geometry and catalog eligibility before requesting route matrices. It can span multiple administrative areas. Database catalog and actual Valhalla network coverage require separate validation. |

Licensing follows original provider rights. Preserve the ODbL and OSM notices for the derivative open catalog, the Overture contributor notices including Apache/Foursquare, and Creative Commons attribution or share-alike terms per image. The production gate requires a reviewed compliant open-catalog distribution path excluding private application data. [OSMF attribution](https://osmfoundation.org/wiki/Licence/Attribution_Guidelines) · [Overture attribution](https://docs.overturemaps.org/attribution/) · [Commons reuse](https://commons.wikimedia.org/wiki/Commons:Reusing_content_outside_Wikimedia)

## Verification method

The real-data rehearsal uses disposable PostgreSQL 18.7 with PostGIS, the checked-in V2 migrations, the Egypt reference seed, 52 previously reviewed V2 area boundaries, and all 27 cached Geofabrik governorate boundaries. The real-data dry run is distinct from the second V2 catalog database, which hosts synthetic venue, API, account and media integration fixtures. All actual datasets are dry-run inputs. CSV or JSON source rows, proposed venues, and committed venues are reported separately.

The source evidence, supported governorates and controls are described in the [place catalog runbook](../development/PLACE_CATALOG.md). That runbook contains the complete CLI reference, first authorized import commands and backup and rollback procedure. The [architecture diagram](../development/PLACE_CATALOG.md#nationwide-synchronization) covers acquisition, validation, dry-run planning and fenced V2 publication.

## Source artifacts and dry runs

| Run | Verified artifact observations | Publishable canonical proposals | Committed |
| --- | ---: | ---: | ---: |
| Cairo OSM, cached 2026-11-13 replication snapshot | 5,794 | 1,490 | 0 |
| Giza OSM, same cached snapshot and legacy `--city` alias | 3,452 | 443 | 0 |
| Cairo OSM, scoped from full PBF scan | 46,533 | 1,490 | 0 |
| Giza OSM, scoped from full PBF scan | 45,868 | 443 | 0 |
| Alexandria OSM, scoped from full Geofabrik PBF scan | 19,005 | 489 | 0 |
| Alexandria Overture, cached official release 2026-11-18.0 | 34,959 | 1,425 | 0 |
| Cairo, Giza and Alexandria Overture, same cached release | 185,936 | 8,184 | 0 |
| Alexandria, Matrouh, Beheira and Damietta OSM, scoped from full PBF scan | 32,646 | 489 | 0 |
| Egypt OSM, all 27 governorates | 285,730 | 2,422 | 0 |
| Egypt OSM and fresh Overture, all 27 governorates | 609,803 | 10,439 | 0 |
| Alexandria OSM and Overture with Overpass, Wikidata and photos enabled | 53,964 | 1,882 | 0 |
| Nationwide two-source synthetic fixture, `--photos` enabled | 2 | 1 | 0 |
| Alexandria, Matrouh, Beheira and Damietta synthetic fixture | 2 | 1 | 0 |

The three-governorate Overture run saw 106,888 Cairo, 44,089 Giza and 34,959 Alexandria source rows. It made 5,284, 1,475 and 1,425 distinct publishable proposals respectively. There were six confirmed physical matches. The main rejection reasons were 141,408 below the source confidence threshold, 33,471 unmapped taxonomy records and 2,861 unverified area assignments. These measurements cover the pinned input and disposable V2 reference data. The first combined run hit a disposable connection-pool timeout during host load. It completed on retry with an explicit local pool wait setting.

The OSM national scan inspected 302,390 named source objects and produced a 90,668,724-byte artifact from PBF replication sequence 4961 at `2026-11-13T21:22:20Z`. The dry run processed the complete artifact. It proposed 489 publishable venues in Alexandria, 1,490 in Cairo and 443 in Giza. It withheld 5,199 category-qualified records for unresolved V2 geography and 22 for ambiguous branch identity. The first validation found a near-border tolerance mismatch between the two languages. The corrected orientation test and regression passed, followed by full manifest and PostGIS dry-run verification for the unchanged snapshot.

The two-source Alexandria run used its full artifacts and allowed eight supplemental requests. It verified one Wikidata entity and deferred other work after the budget. It proposed zero additional verified photos in that batch. The exact two-branch Commons regression below used its own independent read-only verification.

The fresh Overture acquisition used the official `2026-11-18.0` release. The original wildcard query reached nearly 18 minutes with an empty spool and was stopped. With the validated STAC file index the same producer selected two of 16 files and completed in 101.2 seconds. The resulting 415,882,401-byte NDJSON contained 324,073 observations after exact polygon clipping. Its SHA-256 is `365bc117eba235363019570a7363a5daf4a976ee32a892dbf5f62dc1abd8f69a`. Reproduce the acquisition from `backend/` with `python scripts/places_sources.py --source=overture --all-governorates --reuse --overture-release=2026-11-18.0` and the configured venv. [Overture's STAC item index](https://github.com/OvertureMaps/stac#item-index)

The combined national dry run completed for both sources. Its 10,439 distinct publishable candidates comprised 6,662 in Cairo, 1,895 in Giza and 1,882 in Alexandria. The remaining governorates contributed to extraction and withholding statistics. The processing phase took approximately 224 seconds across both sources, including the bounded enrichment work. The Overture stage recorded 17 physical-evidence matches and withheld 162 observations with ambiguous branch evidence. The run completed with zero committed places or images, eight supplemental requests and two retries. The published candidate count reflects the available reviewed local areas.

The exact local manifests for these snapshots are `backend/.places-data/osm-v3-ba2599db0964-dfb2d08c6bd70e0f20fdb8d9.manifest.json` and `backend/.places-data/overture-v3-ba2599db0964-fb10a67ec9d0764a281768d8.manifest.json`. From `backend/`, a disposable rerun with `YALLA_TEST_DATABASE_URL` pointing at the fixture uses the following command.

```sh
pnpm --silent run places:sync --all-governorates --source=all --manifest=osm:.places-data/osm-v3-ba2599db0964-dfb2d08c6bd70e0f20fdb8d9.manifest.json,overture:.places-data/overture-v3-ba2599db0964-fb10a67ec9d0764a281768d8.manifest.json --enrich=overpass,wikidata --photos --dry-run
```

The national source boundary inventory validated 27 governorate geometries and recorded zero positive-area governorate overlaps. It found 11,366 scoped area leads, including 8,307 with a valid polygon and one verified parent, 2,818 point leads missing area polygons and 17 additional unscoped items. There were 8,585 nested and 551 partially overlapping area polygon pairs. The local catalog contains 52 reviewed V2 areas. Venues in the other 24 governorates await reviewed references and individual area assignment. The machine-readable receipt includes per-governorate source, geography and outcome counts. [Verification results](NATIONWIDE_PLACE_SYNC_RESULTS.json)

## Zero database writes and performance

The disposable PostgreSQL readback after the standalone nationwide OSM and regional runs showed `default_transaction_read_only=on` and no write permission on `places` for the CLI verification role. It showed zero venues, source mappings, candidates, sync runs, region rows, lock rows, sync logs, attachments, assets, rights records and users. The readback also showed the expected 27 governorate and 52 area reference rows. The later national two-source run used the same SELECT-only role and completed with zero committed rows. Automatic approval review rejected an additional loopback activity query because the workspace ran out of credits. A separate rollback-only PostGIS test verified nested area selection, polygon edges, overlap rejection, shared governorate borders and missing boundaries. The concurrent lease test rejected a second writer and found no lease row from the dry run.

A local custom-format dump restored successfully to a separate disposable database. Row counts and stable ID fingerprints matched for all 27 governorates and 52 areas. The production runbook uses the same dump format plus a coordinated write freeze and reconciliation safeguards for production recovery.

The cached three-governorate Overture run took 136.0 seconds in processing and used about 405 MiB of RSS at report time. The national OSM scan took 1,072.2 seconds and its CLI processing took 66.2 seconds, sampling about 394 MiB of RSS. A representative point-in-area query selected `areas_boundary_idx` and executed in 2.406 ms on the final local readback. These measurements use a small reviewed catalog and an unloaded local application. Nationwide production database concurrency, storage and query latency require separate measurement. Approved media reads filter rights by media ID, and automated media dedup compares content hash and external URL. Those lookups need representative plans at larger asset counts because the current V2 indexes are oriented to provider identity.

## Alexandria photo regression

The original Commons pages identify Marsupium as the photographer and CC BY 4.0 as the license. The pages link Raml Station to OSM node `9379262474` and Ahmed Oraby Square to node `11914887979`, with separate depicted coordinates. The integrated verifier downloaded each original, checked the authoritative SHA-1, JPEG MIME and size, decoded it and computed SHA-256. Both correct assignments were approved and both swaps were withheld. Four official requests completed with zero retries in the live regression. [Raml Station original](https://commons.wikimedia.org/wiki/File:Mostafa_Gad_restaurant_branch_at_Al_Iskandar_Al_Akbar_Street,_Raml_Station,_Alexandria.jpg) · [Ahmed Oraby Square original](https://commons.wikimedia.org/wiki/File:Mostafa_Gad_restaurant_branch_at_Ahmed_Oraby_Square,_Alexandria_02.jpg)

## Backend, Swagger and Flutter

- The backend suite produced 450 passes, 45 skips and zero failures with disposable test isolation. The focused import, artifact, scheduler, policy and media suite passed 54 tests, and all 12 Python producer tests passed. TypeScript typechecking and Prisma schema validation passed.
- The served Swagger catalog test passed against a separate migrated local database. It exercised synthetic catalog publication, reviews, curator images, public reads, change cursors and idempotent receipt replay. The reviewed geography integration verified preview and stable identifiers through rollback-only fixture transactions.
- The standalone CLI completed two scheduled dry-run cycles about one second apart using a synthetic manifest and the read-only local role. A separate invocation confirmed the disabled-by-default startup guard.
- The focused Flutter analysis reported zero issues. Forty focused Flutter tests passed across place details, photo credit, motion, Smart Meetup map, preferences, handoff, offline guards, Arabic and English, and light and dark themes. Device-level MapLibre clustering, offline map downloads and actual backend-to-device workflows still need acceptance.
- The Smart Meetup local database checks passed exact PostGIS candidate discovery, geometry with holes and detached components, and served Swagger discovery. Default-budget incremental Swagger runs received HTTP 429 from the shared API polling limit. The incremental test passed with the repository's disposable loopback fixture rate-limit profile. Actual Valhalla network coverage remains unverified and requires a separate private-sidecar check.

## Production boundaries

Database execution was confined to disposable local PostgreSQL. Official source and photo checks used read-only requests. Production operations require the explicit approval described in the runbook. The reported real source counts cover the exact verified artifacts and their recorded releases.
