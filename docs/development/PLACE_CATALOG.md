# Place catalog and ingestion

For nationwide evidence, conditional eligibility rules, the earlier SQLite transfer rehearsal and the latest isolated checks, see the [national rehearsal and operator guide](../audit/NATIONWIDE_CATALOG.md). Treat staged counts separately from published destinations.

Database V2 stores each physical venue in `places`. The canonical hierarchy is Country → Governorate → Area → Place. Every venue has a non-null `area_id`, a primary category, and latitude and longitude. The generated PostGIS point uses longitude first. The database checks that coordinates are inside any defined area, governorate, and country boundaries. The application requires verified geography when importing or curating venues, and the database requires verified geography and active taxonomy for publication. See the [database architecture](../DATABASE_ARCHITECTURE.md).

## Venue identity and metadata

| Data | How it is represented |
| --- | --- |
| Branch and brand | `branches.place_id` links one physical destination to one brand. Venue details live in `places`, and the API uses that place UUID for `branch_id`, bookmarks and outing selection. Brand attachment requires a market in the destination's country. Independent places have no membership. |
| Categories and vibes | One active primary category comes from `place_categories` and its category group. The category carries the catalog icon and map-pin asset key. `place_vibes` supports multiple tags with source and evidence. Import classification can infer vibe tags from supported provider signals. |
| Ratings | First-party reviews are aggregated in `place_rating_statistics`. Top-rated catalog ordering uses a Bayesian score. `place_external_ratings` stores separate provider ratings, scales and attribution. |
| Images | Public projections use published place images with ready, public assets and approved rights. Curator uploads use the media service. Verified Commons images can use external originals with attribution in the details screen. Existing category placeholders cover venues without verified imagery. |
| Prices and hours | `place_budgets` stores a coarse budget where available. `place_prices` stores labeled amounts, currency and pricing units. Hours use weekday intervals and date exceptions. The importer handles simple weekday schedules, including supported overnight intervals, and keeps unsupported expressions in the provider payload. OSM admission prices require explicit EGP amounts or free admission. |

## Public and curated access

- Public list, detail, nearby, GeoJSON and recommendation reads start from `discoverable_places`, which applies publication, eligibility, verified geography, active taxonomy and suppression rules. List queries default to active venues. Nearby queries narrow candidates by bounds, then calculate Haversine distance.
- Public search supports multilingual venue and administrative names, address, brand and brand aliases. The public list and branch collection accept a viewport, radius and catalog filters. Public place records expose country, governorate and area IDs. Smart Meetup separately accepts administrative ID filters and uses its calculated shared reachable region to query PostGIS. See the [API reference](../API_CONTRACTS.md) and [Smart Meetup search](SMART_MEETUP_SEARCH.md).
- The [compact API](../API_CONTRACTS.md#offline-place-catalog) supplies nearby membership and revision changes. Geography and taxonomy filters remain available through the backend.
- Curator-only operations use Firebase-backed authentication and the `PLACES_CURATOR_UIDS` allowlist. The media import command in [import-catalog-image.ts](../../backend/scripts/import-catalog-image.ts) requires R2 and an authorized HTTPS source host in `PLACE_IMAGE_SOURCE_HOSTS`. Publishing a place image requires a separate attachment with source, rights and attribution evidence.
- Preserve OpenStreetMap ODbL and Overture upstream attribution. See `GET /api/places/licenses` and the [license notices](../../backend/licenses/). Unknown hours, prices and images should stay unknown until evidence is available.

## Mobile delivery

POST /api/places/compact serves nearby snapshots, membership deltas, map cells and nationwide text search. POST /api/places/compact/history requires the current user. [Current behavior and measurements](../audit/PLACES_API_CUTOVER.md) and [release and recovery](../deployment/PLACES_API_CUTOVER.md) replace previous distribution instructions. Keep the shared image service.

## Nationwide synchronization

The [governorate registry](../../backend/src/config/egypt-governorates.json) is shared by TypeScript and Python. It provides ISO codes, Arabic and English names, aliases and OSM relation IDs. Verified areas in V2 determine publication coverage. The producer inventories area boundaries and geographic leads for review.

Cairo, Giza, Alexandria, Dakahlia, Red Sea, Beheira, Fayoum, Gharbia, Ismailia, Monufia, Minya, Qalyubia, New Valley, Suez, Aswan, Assiut, Beni Suef, Port Said, Damietta, Sharqia, South Sinai, Kafr El Sheikh, Matrouh, Luxor, Qena, North Sinai and Sohag are supported. The default scope is Cairo, Giza and Alexandria. Operators can select any combination or explicitly select all 27. [Egyptian Toponymic Factfile](https://assets.publishing.service.gov.uk/media/69285cc0ce50d215cae96149/Egypt_Toponymic_Factfile.pdf#page=8)

```mermaid
flowchart LR
  R["Egypt governorate registry"] --> C["Clip to exact governorate polygons"]
  A["Overture Places GeoParquet"] --> C
  B["Geofabrik Egypt OSM PBF"] --> C
  B --> L["Boundary and area inventory for review"]
  C --> D["V3 NDJSON, boundaries and manifest"]
  D --> E["Validate scope and checksums, normalize observations"]
  E --> F["Optionally verify Overpass, Wikidata and Commons evidence"]
  F --> G["PostGIS geography, eligibility and physical identity"]
  G --> P["Read-only proposals and reports"]
  G --> H["Fenced V2 venue, source and rights updates"]
  G --> I["Record exclusions and unresolved observations"]
  H --> J["Advance catalog revision for Discover and Smart Meetup"]
```

The producer uses bounds for extraction and unique polygon coverage for each emitted record. The V3 validator checks counts, exact scope, CRS, release, source rights, SHA-256 and actual coordinates before batches can write. PostGIS validates the supplied polygons. A branch must also be covered by a verified V2 governorate and area. Among nested areas, the most specific candidate must fit inside every other matching area. Identical or intersecting peers with no clear containment defer the assignment. A name or point can appear in the geographic lead report pending a credible polygon. [Source producer](../../backend/scripts/places_sources.py) · [Artifact validator](../../backend/src/services/places/source-artifact.ts)

The importer resolves existing provider identities first. A physical match also checks exact distance, normalized names, category and branch-specific address or contact evidence. Ambiguous matches go to review. Curator-managed fields, stable UUIDs, ratings and other relationships are preserved. Known prohibited venues are excluded, verified closures can change eligibility, and a source absence leaves visibility unchanged. Provider confidence is used in validation. Public ratings come from the review pipeline. Source and field provenance stay within V2 source records. [Import orchestration](../../backend/src/services/places/bulk-sync.ts) · [Persistence and policy checks](../../backend/src/services/places/import-store.ts)

Brand resolution requires an explicit provider identity that maps to a verified brand in the destination's active market. Observations with unresolved brand evidence enter the review log and keep their existing place membership. To introduce a brand, review two distinct physical locations against independent evidence and preserve each canonical place UUID. The [reviewed batch](../audit/egypt27/branches-20261218/reviewed-batch.sql) implements this promotion workflow. It records evidence in `brand_sources` and uses `v2_set_place_branch` to update `branches` and advance the place revision feed. Prioritize Cairo, Giza and Alexandria when selecting batches.

Legacy place writes pass through a database trigger while deployed versions still write `places.brand_id`. Use the reviewed workflow for new manual catalogue batches during this compatibility window. Mobile clients receive the existing place-keyed `brand_id` field through catalogue changes and nearby sync.

One fenced lease protects every writable multi-source invocation. Each committed batch writes a checkpoint. Resume requires the original checksums, source, scope and options. Incremental mode can reuse an identical completed snapshot. Full mode rechecks each record. Dry-run batches use PostgreSQL read-only transactions and share a simulation across sources. Dry runs can download source artifacts and write reports on disk.

### Sources and rights

| Provider | Acquisition and rights |
| --- | --- |
| OSM | Streams the Geofabrik Egypt PBF with pyosmium. Preserves the checksum, replication timestamp, original node, way or relation IDs, and tags. ODbL and OpenStreetMap attribution apply. |
| Overture | Queries official Places GeoParquet using DuckDB and scoped spatial predicates. A complete valid STAC file index allows the producer to open only files that intersect the requested scope. Preserves per-contributor licensing and attribution from a stable release. Supply a reviewed release explicitly when reproducing a run. |
| Overpass | Exact OSM identity lookups use bounded batches, timeouts, a finite request budget and retries. Overpass and the Geofabrik OSM extract share one evidence origin. |
| Wikidata | Checks known entity IDs before supplementing venue evidence. Wikidata claims are CC0. Commons files carry separate rights. |
| Photos | Verifies Commons original file pages, rights, author and exact venue evidence. Image validation reads approved CDN bytes, checks format and size, and deduplicates by source and content. Openverse can supply Commons leads. |

Treat the conflated open catalog as ODbL-derived wherever OSM-derived records or geography require it. Preserve contributor notices, including Apache/Foursquare and permissive Overture sources, and keep the distributable open catalog separate from private application and account records. Publication requires a reviewed share-alike distribution procedure. [Geofabrik Egypt](https://download.geofabrik.de/africa/egypt/) · [OSMF attribution](https://osmfoundation.org/wiki/Licence/Attribution_Guidelines) · [Overture Places](https://docs.overturemaps.org/guides/places/) · [Overture notices](https://docs.overturemaps.org/attribution/) · [Commons reuse](https://commons.wikimedia.org/wiki/Commons:Reusing_content_outside_Wikimedia)

### Command reference

Run from `backend/`. The device profile is the default. `YALLA_TEST_DATABASE_URL` takes precedence for a disposable loopback database named `yalla_test*`. An approved production invocation uses `PLACES_ENVIRONMENT=production` and an exact `PLACES_EXPECTED_TARGET` with project, branch, database, public schema and optional role. The service checks the target even for a dry run.

```sh
python -m venv .places-data/venv
.places-data/venv/bin/python -m pip install -r scripts/places-requirements.txt
pnpm run places:sync --help
pnpm run places:sync --list-governorates
pnpm run places:sync --list-sources
pnpm run places:sync --status --source=overture
pnpm run places:sync --governorate=cairo --source=osm --dry-run
pnpm run places:sync --governorate=alexandria --source=overture --dry-run
pnpm run places:sync --city=giza --dry-run
pnpm run places:sync --governorates=cairo,giza --sources=osm,overture --dry-run
pnpm run places:sync --governorates=alexandria,matrouh,beheira,damietta --source=osm --dry-run
pnpm run places:sync --governorates=cairo,giza,alexandria --source=all --photos --dry-run
pnpm run places:sync --all-governorates --source=all --enrich=overpass,wikidata --photos --dry-run
```

On Windows use `.\.places-data\venv\Scripts\python.exe` or set `PLACES_PYTHON`. A run without `--dry-run` can write to its verified target. Use `--reuse` for cached artifacts, `--manifest=FILE` for one source or `--manifest=osm:FILE,overture:FILE` for both. Legacy `--city` accepts Cairo, Giza and Alexandria. `--initial` aliases `--mode=full`. `--sync` aliases `--mode=incremental`. `--batch-size` changes transaction size. `--limit` explicitly samples records and reports partial coverage. Keep the original manifest and run ID for `--resume`. `PLACES_BATCH_SIZE`, `PLACES_MIN_CONFIDENCE` and `PLACES_DUPLICATE_DISTANCE_METERS` set processing controls.

To acquire a snapshot explicitly, run `python scripts/places_sources.py --source=osm --all-governorates` with the venv interpreter. Use `--input-manifest` to reclip an existing artifact to a subset. The producer prints the immutable v3 manifest path. The manifest separates nationwide or global upstream coverage from the exact processed governorates and carries release provenance, extraction parameters, report digests and record counts.

### Review geographic references

Use the producer's checksummed boundary and geographic reports as the input to human review. A review bundle declares `schema_version: 1`, `country: "EG"`, the exact `governorates` ISO code array and `boundaries` with `path` and `sha256`. To include areas, add the checksummed `area_report` reference and an `areas` array. Each reviewed area names its `governorate`, OSM `object_type` and `external_id`, bilingual display names, V2 `area_type` and the `review_note` describing the evidence. The review loader checks containment, identities, and conflicting overlaps against the existing V2 references. It preserves existing IDs and corrections and defers ambiguous or unreviewed records.

From `backend/`, preview with `node --import tsx scripts/places-geography-review.ts --bundle=.places-data/geography-review.json`. The receipt includes the bundle digest and proposed reference changes. A separately approved reference write uses the same command with `--apply --approved-sha256=<digest>`. Publish the reviewed references before the first place import for their scope.

The independent worker command is `pnpm --silent run places:sync --schedule --governorates=cairo,giza,alexandria --source=all --interval-seconds=86400`. Enable `PLACES_SCHEDULER_ENABLED=true` only after approval and initial import validation. The worker waits for a run to finish before starting its interval and is independent of API startup. A disposable worker can combine `--schedule --dry-run` with a pinned local `--manifest` to rehearse repeated cycles without downloads. `PLACES_SYNC_INTERVAL_SECONDS` can supply the interval. `PLACES_ENRICHMENT_REQUEST_LIMIT` caps supplementary HTTP requests per invocation. Budget-deferred work appears in diagnostics. The pnpm `--silent` flag leaves stdout available for the JSON receipt. Monitor `complete`, `failures`, `diagnostics`, and verified coverage changes.

### First deployment and recovery

1. Verify the expected database, branch, role and schema out of band. Confirm the artifacts and digests match the approved scope, rights and area coverage. Rehearse on isolated PostgreSQL/PostGIS. Follow the [production deployment runbook](PRODUCTION_DEPLOYMENT.md) for migration status, role grants and target validation.
2. Record a restorable point-in-time timestamp and create a protected custom-format PostgreSQL backup with `pg_dump --format=custom --file=catalog-pre-import.dump`. Supply the verified direct connection using PostgreSQL's service configuration. Check contents with `pg_restore --list catalog-pre-import.dump` and rehearse the restore to a fresh isolated database. Keep the backup with private account data protections.
3. With approval for production access, run `pnpm run places:sync --all-governorates --sources=osm,overture --manifest=osm:/approved/osm.manifest.json,overture:/approved/overture.manifest.json --mode=full --dry-run`. Review the source and geography reports. After approval of that receipt for writing, repeat the exact command without `--dry-run`. Leave the worker off until the first run and readback are accepted.
4. Verify counts, rejected records, ID stability, reviews, bookmarks, outings and app behavior. Retain the immutable artifacts and run IDs. Resume an interrupted transaction by source against its original artifact. To roll back, stop the worker, isolate catalog writes, and compare a backup or point-in-time restore on an isolated target. Apply a reviewed compensating change if application writes continued. A whole-database cutover requires a coordinated write freeze, data reconciliation and explicit approval.

## Troubleshooting

| Symptom | Check |
| --- | --- |
| Target mismatch | Confirm the device profile, exact `PLACES_EXPECTED_TARGET`, schema and required V2 tables. |
| Scope or checksum failure | Reacquire a complete source artifact with matching regional counts and boundary checksum. Resume only against the original verified artifact. |
| Large number of review entries | Check verified administrative geography, active categories and source policy. Inspect staged rejection reasons before changing curation data. |
| Missing price, photo or hours | Check available source evidence and the version seen by the client. A published venue can have incomplete optional metadata. |
