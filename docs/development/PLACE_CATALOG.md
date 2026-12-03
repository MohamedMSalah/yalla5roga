# Place catalog and ingestion

Database V2 stores each physical venue in `places`. The canonical hierarchy is Country → Governorate → Area → Place. Every venue has a non-null `area_id`, a primary category, and latitude and longitude. The generated PostGIS point uses longitude first. The database checks that coordinates are inside any defined area, governorate, and country boundaries. The application requires verified geography when importing or curating venues, and the database requires verified geography and active taxonomy for publication. See the [database architecture](../DATABASE_ARCHITECTURE.md).

## Venue identity and metadata

| Data | How it is represented |
| --- | --- |
| Branch and brand | The place UUID identifies one physical branch, and API `branch_id` repeats that UUID. `brands` groups branches across markets. Each branch keeps its own area, coordinates, address and venue details. Attaching a brand requires a market in the branch's country. Bookmarks and outing selection refer to the physical place. |
| Categories and vibes | One active primary category comes from `place_categories` and its category group. The category carries the catalog icon and map-pin asset key. `place_vibes` supports multiple tags with source and evidence. Import classification can infer vibe tags from supported provider signals. |
| Ratings | First-party reviews are aggregated in `place_rating_statistics`. Top-rated catalog ordering uses a Bayesian score. `place_external_ratings` stores separate provider ratings, scales and attribution. |
| Images | Public projections use published place images associated with ready, public media assets and approved rights. Curator uploads and source image imports go through the media service. Asset metadata and rights evidence live in PostgreSQL, and deployed object storage uses Cloudflare R2. |
| Prices and hours | `place_budgets` stores a coarse budget where available. `place_prices` stores labeled amounts, currency and pricing units. Hours use weekday intervals and date exceptions. The importer handles simple weekday schedules, including supported overnight intervals, and keeps unsupported expressions in the provider payload. OSM admission prices require explicit EGP amounts or free admission. |

## Public and curated access

- Public list, detail, nearby, GeoJSON and recommendation reads start from `discoverable_places`, which applies publication, eligibility, verified geography, active taxonomy and suppression rules. List queries default to active venues. Nearby queries narrow candidates by bounds, then calculate Haversine distance.
- Public search supports multilingual venue and administrative names, address, brand and brand aliases. The public list and branch collection accept a viewport, radius and catalog filters. Public place records expose country, governorate and area IDs. Smart Meetup separately accepts administrative ID filters and uses its calculated shared reachable region to query PostGIS. See the [API reference](../API_CONTRACTS.md) and [Smart Meetup search](SMART_MEETUP_SEARCH.md).
- Catalog updates use a server-side generation and revision cursor. `GET /api/places/version` reports the catalog version and `GET /api/places/changes` reports incremental changes and any reset requirement. Current Flutter refresh uses version checks and catalog invalidation to refetch viewport coverage.
- Curator-only operations use Firebase-backed authentication and the `PLACES_CURATOR_UIDS` allowlist. The media import command in [import-catalog-image.ts](../../backend/scripts/import-catalog-image.ts) requires R2 and an authorized HTTPS source host in `PLACE_IMAGE_SOURCE_HOSTS`. Publishing a place image requires a separate attachment with source, rights and attribution evidence.
- Preserve OpenStreetMap ODbL and Overture upstream attribution. See `GET /api/places/licenses` and the [license notices](../../backend/licenses/). Unknown hours, prices and images should stay unknown until evidence is available.

## Manual synchronization

The current application importer covers Cairo and Giza. Overture is the default source and uses its official Places GeoParquet release through DuckDB. The OSM source reads the Geofabrik Egypt PBF with pyosmium. Both use Geofabrik-derived administrative boundaries for clipping. Run one source at a time. Catalog refresh starts through the operator CLI or an authenticated curator request. The status reports automatic sync as disabled. The initial V2 bulk data load was a separate, checksum-pinned release procedure. [Source acquisition](../../backend/scripts/places_sources.py) · [Baseline verification](../database-v2/verification-report.md)

```mermaid
flowchart LR
  A["Overture Places GeoParquet"] --> C["Clip to reviewed governorate boundaries"]
  B["Geofabrik Egypt OSM PBF"] --> C
  C --> D["NDJSON and checksum manifest"]
  D --> E["Normalize and validate observations"]
  E --> F["Match provider identity and physical venue"]
  F --> G["Check area, category and source policy"]
  G --> H["Commit venue and provenance"]
  G --> I["Stage rejected or unresolved observation"]
  H --> J["Advance catalog revision"]
```

`place_sources` stores the provider identity, release, license, attribution and evidence independently of the canonical venue. Import matches an existing provider identity first. A nearby branch match also needs compatible category, normalized name and supporting address or contact evidence. Ambiguous matches go to review. Curator-managed fields are protected. The fenced database lease prevents concurrent import writers. The importer checkpoints committed batches, and resume requires the original source, scope, release, limit and checksums. Repeated absences advance only on fully covered, successful runs of distinct releases. Unsupported or ambiguous venues remain staged for review. [Import orchestration](../../backend/src/services/places/bulk-sync.ts) · [Persistence and policy checks](../../backend/src/services/places/import-store.ts)

Run the following from `backend/` using the configured device profile against a reviewed Database V2 target. Configure `PLACES_EXPECTED_TARGET` with the target's exact database, schema, Neon project and branch, and optional role. On local PostgreSQL the project and branch values are null. Review the target independently before launching an import. The importer checks the target even for a dry run.

```sh
python -m venv .places-data/venv
.places-data/venv/bin/python -m pip install -r scripts/places-requirements.txt
pnpm places:sync --status --source=overture
pnpm places:sync --source=overture --city=cairo --limit=100 --dry-run
```

On Windows use `.\.places-data\venv\Scripts\python.exe`, or set `PLACES_PYTHON` to the interpreter path. Omit `--city` to cover both Cairo and Giza. A dry run can download files and read reference data, and it performs zero database writes. A run without `--dry-run` writes to the configured target. Use `--reuse` for a checksum-verified artifact or `--manifest` to supply an existing artifact. Preserve the immutable manifest and run ID for `--resume`.

## Troubleshooting

| Symptom | Check |
| --- | --- |
| Target mismatch | Confirm the device profile, exact `PLACES_EXPECTED_TARGET`, schema and required V2 tables. |
| Scope or checksum failure | Reacquire a complete source artifact with matching regional counts and boundary checksum. Resume only against the original verified artifact. |
| Large number of review entries | Check verified administrative geography, active categories and source policy. Inspect staged rejection reasons before changing curation data. |
| Missing price, photo or hours | Check available source evidence and the version seen by the client. A published venue can have incomplete optional metadata. |
