# Place catalog and ingestion

Database V2 stores each physical venue in `places`. The canonical hierarchy is Country → Governorate → Area → Place. Every venue has a non-null `area_id`, a primary category, and latitude and longitude. The generated PostGIS point uses longitude first. The database checks that coordinates are inside any defined area, governorate, and country boundaries. The application requires verified geography when importing or curating venues, and the database requires verified geography and active taxonomy for publication. See the [database architecture](../DATABASE_ARCHITECTURE.md).

## Venue identity and metadata

| Data | How it is represented |
| --- | --- |
| Branch and brand | The place UUID identifies one physical branch, and API `branch_id` repeats that UUID. `brands` groups branches across markets. Each branch keeps its own area, coordinates, address and venue details. Attaching a brand requires a market in the branch's country. Bookmarks and outing selection refer to the physical place. |
| Categories and vibes | One active primary category comes from `place_categories` and its category group. The category carries the catalog icon and map-pin asset key. `place_vibes` supports multiple tags with source and evidence. Import classification can infer vibe tags from supported provider signals. |
| Ratings | First-party reviews are aggregated in `place_rating_statistics`. Top-rated catalog ordering uses a Bayesian score. `place_external_ratings` stores separate provider ratings, scales and attribution. |
| Images | Public projections use published place images with ready, public assets and approved rights. Curator uploads use the media service. Verified Commons images can use external originals with attribution in the details screen. Existing category placeholders cover venues without verified imagery. |
| Prices and hours | `place_budgets` stores a coarse budget where available. `place_prices` stores labeled amounts, currency and pricing units. Hours use weekday intervals and date exceptions. The importer handles simple weekday schedules, including supported overnight intervals, and keeps unsupported expressions in the provider payload. OSM admission prices require explicit EGP amounts or free admission. |

## Public and curated access

- Public list, detail, nearby, GeoJSON and recommendation reads start from `discoverable_places`, which applies publication, eligibility, verified geography, active taxonomy and suppression rules. List queries default to active venues. Nearby queries narrow candidates by bounds, then calculate Haversine distance.
- Public search supports multilingual venue and administrative names, address, brand and brand aliases. The public list and branch collection accept a viewport, radius and catalog filters. Public place records expose country, governorate and area IDs. Smart Meetup separately accepts administrative ID filters and uses its calculated shared reachable region to query PostGIS. See the [API reference](../API_CONTRACTS.md) and [Smart Meetup search](SMART_MEETUP_SEARCH.md).
- Catalog updates use a server-side generation and revision cursor. Compact clients start at the snapshot cursor or bootstrap the compact feed and use `GET /api/places/changes?format=compact` to reconcile affected rows. `GET /api/places/geography` continues to supply the legacy hierarchy for catalog and GeoJSON filters.
- Curator-only operations use Firebase-backed authentication and the `PLACES_CURATOR_UIDS` allowlist. The media import command in [import-catalog-image.ts](../../backend/scripts/import-catalog-image.ts) requires R2 and an authorized HTTPS source host in `PLACE_IMAGE_SOURCE_HOSTS`. Publishing a place image requires a separate attachment with source, rights and attribution evidence.
- Preserve OpenStreetMap ODbL and Overture upstream attribution. See `GET /api/places/licenses` and the [license notices](../../backend/licenses/). Unknown hours, prices and images should stay unknown until evidence is available.

## Distributed offline catalogue

Run the publisher from `backend/`. Export reads the verified Database V2 target and writes a full gzip NDJSON file and one pack per verified governorate. The geographic registry includes verified governorates with zero venues. The command obtains the catalog generation, revision, public projection and first-party rating prior in one read-only repeatable-read transaction. It verifies the gzip stream, counts, coverage and digest before publishing. The projection includes approved image references and credits, brand logos, public price and recurring-hours fields and directory attributes. Review bodies, account records, private locations, complete menus, original image files and import payloads stay out of the archives.

```sh
pnpm places:snapshot --output=.places-data/snapshots
```

The local manifest lists compact schema version, generation, revision, cursor, full file, and governorate packs. Each file lists `url`, `record_count`, `place_count`, `byte_count`, `compression: "gzip"`, SHA-256 of the compressed bytes, and `governorate_ids`. The first NDJSON line contains `schema_version`, `generation`, `revision`, `cursor` and `rating_prior`. Remaining lines are the same `{kind, id, record}` records as compact changes without tombstones. `record_count` excludes the header. Country and governorate definitions and narrower area records identify the scope of each regional pack. Definitions precede place records.

When a previous compatible publication exists, the publisher compares the two verified full snapshots. An optional `deltas` array lists up to five contiguous, increasing revision ranges within the same generation. A delta lists `from_revision`, `to_revision` and the same descriptor fields as a full pack. Its NDJSON header adds `from_revision` and its payload carries changed public records and `null` tombstones. Each range carries at most 10,000 changes. A missing or checksum-invalid archive shortens the chain to the remaining contiguous suffix or requires the verified new full archive. Transient storage read errors retry before publishing. For local export comparisons, pass `--previous=DIR` with a preceding verified snapshot directory. Hosted exports use the previous R2 manifest.

### Stage and publish

The command checks the same `PLACES_EXPECTED_TARGET` as the ingestion CLI. A disposable loopback `YALLA_TEST_DATABASE_URL` supports export tests. For an approved hosted release, apply and verify the compact catalog change-tracking migrations with the V2 deployment process. Use `PLACES_ENVIRONMENT=production` with the reviewed database target, R2 credentials, `R2_PUBLIC_BUCKET_NAME`, `EXPECTED_R2_ACCOUNT_ID`, `EXPECTED_R2_PUBLIC_BUCKET` and the public bucket's `R2_PUBLIC_BASE_URL`. Keep private media in a separate bucket with anonymous access disabled. Release the source and attribution notices alongside the catalog per the share-alike distribution procedure.

```sh
pnpm places:snapshot --stage
pnpm places:snapshot --publish --expect-artifact=<staged-manifest-sha256>
```

Use `--development-r2` on both commands when the reviewed endpoint is the R2 Public Development URL. Development still verifies anonymous reads, sizes, SHA-256 and byte ranges. A production run requires the approved HTTPS CDN origin and a repeat cache hit. [Cloudflare public buckets](https://developers.cloudflare.com/r2/buckets/public-buckets/)

Staging writes the immutable archives under `catalog/places/v1/<generation>/<revision>/` and records an immutable `manifest-<sha256>.json` in the same revision directory. It verifies each exact compressed object in R2 and over the anonymous CDN origin, then checks a repeated full download reports a cache hit and supports a byte range. It reports response-header timing, download duration and cache status from the publishing host. Publishing re-exports current data and matches the staged manifest digest when supplied. It updates the generation's `manifest.json` with a single conditional PUT and reads the resulting pointer back through the public CDN. Interrupted and concurrent publishers can reuse staged immutable objects. An older publisher cannot replace a greater revision in the same generation.

Serve `.ndjson.gz` as `application/gzip` and preserve the compressed bytes without a content encoding transformation. Honor the immutable object cache header. Revalidate or bypass the edge cache for the mutable `manifest.json` pointer and avoid caching a missing pointer or missing staging object. A generation-specific pointer isolates a database generation change from older releases. [R2 conditional writes](https://developers.cloudflare.com/r2/api/s3/conditional-operations/) · [Cloudflare R2 custom-domain caching](https://developers.cloudflare.com/cache/interaction-cloudflare-products/r2/)

The mobile recovery path uses a strong `ETag` with `If-Range` and validates a `206 Partial Content` response before appending saved bytes. Check production CDN responses against an immutable full snapshot and one delta. Preserve `Content-Range`, `ETag` and the exact stored gzip bytes on ranged responses. [Client recovery and verification](DISCOVER_LOCAL_CATALOG.md#synchronization-and-storage)

Set `PLACES_CATALOG_SNAPSHOTS_ENABLED=true` on the API after publishing the first manifest for the configured origin. The API advertises the current-generation URL and published revision after verification. An authorized production process can set `CATALOG_AUTO_PUBLISH_ENABLED=true` to poll at five-minute intervals by default. The publisher uses an independent direct PostgreSQL session advisory lock, a repeatable-read export boundary, bounded retry backoff and R2 conditional promotion. The weekly import remains separately scheduled. Verify the deployed manifest, immutable objects and a delta from the published cursor after changing the origin or generation. Leave `CATALOG_PRUNE_ENABLED=false` until the observed inventory and rollback window have been reviewed.

Development acceptance can run the scheduled worker on an isolated, target-pinned Neon branch with its own catalog generation and the R2 development origin. The shared-services profile keeps writes disabled. Check `/health/ready` for coarse API readiness and the protected `/health/dependencies` endpoint for distinct R2, manifest, publisher and database state. Keep the weekly importer disabled until the release validates how failed runs containing previously committed batches are isolated from publication. Active import leases defer exports, and the importer currently commits validated batches before the entire run succeeds.

### Catalog rollback

Use the archived manifest digest from the last reviewed publication within the current generation and the digest of the currently served manifest. Confirm the archived catalog still meets current publication and revocation requirements. The rollback checks both digests and the availability and checksums of the referenced packs before replacing the pointer conditionally.

```sh
pnpm places:snapshot --rollback=<revision>:<good-manifest-sha256> --expect-head=<current-manifest-sha256>
```

Verify the public manifest digest and archive downloads again after rollback. If a Cloudflare Cache Rule serves a stale pointer, correct the rule and purge that pointer URL. Installed SQLite catalogs retain their last committed revision. Clients at a later revision resume forward reconciliation when Database V2 and a verified publication are available.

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
