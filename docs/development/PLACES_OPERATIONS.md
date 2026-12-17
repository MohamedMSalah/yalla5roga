# Catalogue operations for isolated development

For the newer nearby-only app and December compact staging clone, use [compact resume](../deployment/PLACES_COMPACT_RELEASE.md). The commands below describe the earlier pilot. Keep the two databases separate.

See [checkpoints](PLACES_IMPLEMENTATION_PROGRESS.md), [publication gates](../deployment/PLACES_RELEASE_PLAN.md), [original audit](NATIONWIDE_OPERATIONS.md) and [V2 operations](PLACE_CATALOG.md). These PowerShell examples start in backend with repository Node 24, PNPM, the existing Python environment from scripts/places-requirements.txt and ignored private files. Stop on a nonzero exit. Do not load shared device settings. Keep paths and file digests together.

## Select the pilot

```powershell
$pilot = (Resolve-Path .places-data/national-pilot).Path
$dir = (Resolve-Path .places-data/nationwide-1216).Path
$bin = (Resolve-Path .places-data/v2-rehearsal/pgsql/bin).Path
$env:Path = "$(Resolve-Path .places-data/venv/Scripts);$env:Path"
$env:PLACES_PYTHON = (Resolve-Path .places-data/venv/Scripts/python.exe).Path
$env:PYTHONUTF8 = "1"
$env:PGHOST = "127.0.0.1"
$env:PGPORT = "15469"
$env:PGUSER = "fixture"
$env:PGDATABASE = "yalla_test_pilot"
$env:YALLA_TEST_DATABASE_URL = "postgresql://fixture@127.0.0.1:15469/yalla_test_pilot?sslmode=disable"
$env:DATABASE_URL = $env:YALLA_TEST_DATABASE_URL
$env:DIRECT_URL = $env:DATABASE_URL
$env:NODE_ENV = "test"
$env:PLACES_SCHEDULER_ENABLED = "false"
$env:PLACES_HOSTED_SCHEDULE_APPROVED = "false"
$osm = ".places-data/national-pilot/sources/osm-v3-ba2599db0964.manifest.json"
$ot = ".places-data/overture-v3-ba2599db0964.manifest.json"
```

Only database commands require the server. The existing dedicated cluster was stopped after verification. Confirm ownership, paths, free port and PostgreSQL major version first. Never initialize over an existing directory. Use the same OS account that created the fixture.

```powershell
& "$bin/pg_ctl.exe" -D "$dir/pg" -l "$pilot/postgres-restart.log" -o "-h 127.0.0.1 -p 15469" -w start
if ($LASTEXITCODE) { throw "Pilot start failed" }
& "$bin/psql.exe" -X -c "SELECT current_database(),current_user,inet_server_addr(),inet_server_port()"
```

## Resume without repeating collection

Reuse November GIS and December audit outputs. These commands verify the prior work, show historical review counts and check publication prerequisites. A quota exit of 2 means blocked.

```powershell
pnpm places:classify --gis .places-data/gis-1216-final --cache .places-data/nationwide-1216 --manifest .places-data/osm-v3-ba2599db0964.manifest.json --output .places-data/national-pilot/recovery --geonames .places-data/national-pilot/sources/EG.zip
pnpm places:resume --baseline .places-data/gis-1216-final --audit .places-data/audit-eg-7oYzFz --osm .places-data/national-pilot/sources/osm-v3-ba2599db0964.manifest.json --supplement .places-data/national-pilot/supplement/osm-v3-ba2599db0964-3f1f286f51f7c48ecb980077.review.json --cache .places-data/nationwide-1216 --output .places-data/national-pilot/comparison
python -c "import duckdb; print(duckdb.sql(`"SELECT source,region,category,decision,count(*) FROM '.places-data/gis-1216-final/*.normalized.parquet' WHERE category='cafes' GROUP BY ALL ORDER BY ALL`").fetchall())"
pnpm places:quota-check
```

The SQL example is the review and coverage equivalent. Add a predicate on region or source as needed. The counts-*.parquet files also include district and brand. Do not share the local review queues. Never override a failed SHA-256 comparison by accepting the newly observed digest.

## Changed releases only

Fetch uses places:download. Choose a new ignored source directory per release. Pin the publisher checksum and release. Reuse a completed artifact only for the same scope. Do not re-fetch a global extract. Optional governorate selection uses --governorate=SLUG instead of --all-governorates. The national evidence replay requires all 27.

```powershell
$env:PLACES_DATA_DIR = Join-Path $pilot "sources"
pnpm places:download --source=osm --all-governorates --reuse
$env:PLACES_DATA_DIR = (Resolve-Path .places-data).Path
pnpm places:download --source=overture --all-governorates --overture-release=2026-11-18.0 --reuse
pnpm places:audit $osm $ot
```

For new releases change both manifest variables and use the newly printed audit directory. The previous December audit is .places-data/audit-eg-7oYzFz. Never overwrite the historical reconciliation after importing. Use a fresh audit directory for a new comparison. The supplemental pass below is needed only for a main extract that omitted objects without standard tags. New broad extracts must not be counted again in a supplement.

```powershell
$audit = Read-Host 'New complete audit directory'
pnpm places:evidence $audit $osm --cache $dir
pnpm places:deduplicate $audit
```

Legacy main extracts only, using the pinned Geofabrik archive and a separate review folder

```powershell
$env:PLACES_DATA_DIR = Join-Path $pilot 'supplement'
pnpm places:download --source=osm --all-governorates --missing-tags-only --osm-pbf .places-data/national-pilot/sources/egypt-latest.osm.pbf --osm-publisher-checksum .places-data/national-pilot/sources/egypt-latest.osm.pbf.md5
$env:PLACES_DATA_DIR = (Resolve-Path .places-data).Path
```

Evidence is the enrichment command. Use --download only after verifying the source rights and quotas. For local Foursquare Parquet use --fsq and --fsq-release. For the existing December release pair, reuse national-pilot/dec-geo-verified/coverage.json and counts-*.parquet. To reproduce from the completed reconciliation and supplementary evidence without reprocessing raw diagnostics, use a fresh output directory. Both providers' pinned boundaries must independently agree with every candidate. The command aborts on disagreement. Do not edit the underlying decisions to force success.

```powershell
pnpm places:gis .places-data/audit-eg-7oYzFz .places-data/national-pilot/sources/osm-v3-ba2599db0964.manifest.json .places-data/overture-v3-ba2599db0964.manifest.json --cache .places-data/nationwide-1216 --reuse-normalized .places-data/national-pilot/comparison .places-data/gis-1216-final --output .places-data/national-pilot/dec-geo-recheck
```

The original geographic and normalization replay is pinned to the original audit format, boundaries and baseline. Run only to reconstruct missing evidence in a fresh directory. Failures on changed inputs require a new reviewed baseline. Do not splice new rows into November decisions.

```powershell
pnpm places:gis .places-data/audit-eg-XkBziG .places-data/osm-v3-ba2599db0964.manifest.json $ot --cache $dir --output .places-data/gis-recheck --baseline .places-data/nationwide-1216/export/places-sUj6fE/manifest.json
```

## Import controls

The first command checks historical evidence. The next checks selected December evidence only. Use the dry run again after each source. For an explicitly reviewed local application replace --dry-run with --apply-local, run OSM first, then recheck Overture and conflicts. These historical selections have already been applied. Never auto-promote a classifier, CSV, proximity or district hit. The ordinary importer uses a separate run ID for --resume and requires its original manifest. Do not repurpose the pilot selection as a production approval.

```powershell
pnpm places:import:staging --leads=.places-data/gis-1216-final/leads.ndjson --osm=.places-data/osm-v3-ba2599db0964.manifest.json --overture=.places-data/overture-v3-ba2599db0964.manifest.json --dry-run
$digests = @{
  osm = '17c9b57554e5e689bcc375a67a7543ba939eed32ecccf4fda16e0d79943eff11'
  overture = '7d2a9e78b416dbb0c47b34527510aaa6278669a4e41b882eb3dccd9cfb861a59'
}
foreach ($s in 'osm','overture') {
  pnpm places:import:staging "--osm=$osm" "--overture=$ot" "--reviewed=$pilot/reviewed-$s.json" "--expected-review=$($digests[$s])" --dry-run
  if ($LASTEXITCODE) { throw 'Pilot verification failed' }
}
pnpm places:import:staging --check-conflicts --dry-run
pnpm places:sync:dry-run --all-governorates --sources=osm,overture "--manifest=osm:$osm,overture:$ot" --mode=incremental --batch-size=200
```

For attested partner submissions, export a UTF-8 CSV with name,latitude,longitude,details and optional categoryId,address,brand,imageUrl,imageCredit,imageLicense. No rating columns. Use a real signed grant reference. The offline command writes pending evidence only. Use the authenticated moderation flow for review. No direct spreadsheet import or image binary transfer.

```powershell
$grant = Read-Host 'Signed grant reference'
pnpm places:submissions .places-data/partner.csv --grant $grant --output .places-data/partner-pending.json
```

## Local benchmarks

For the current full source ingest, branch reconciliation and API checks follow the [isolated replay](../deployment/PLACES_COMPACT_RELEASE.md). The remaining benchmarks use local inputs only.

```powershell
pnpm places:benchmark --scales=0,10000,50000,100000,300000,500000 --samples=100
& "$bin/psql.exe" -X -f scripts/places-capacity.sql
python scripts/places_compact_bench.py --scales 10000,50000,100000,300000,500000
pnpm exec tsc --noEmit
pnpm places:quota-check --usage=.places-data/usage.json --thresholds=70,85,95
```

After confirming no other clients and matching the pilot data directory, stop only this cluster.

```powershell
& "$bin/pg_ctl.exe" -D "$dir/pg" stop -m smart -w -t 120
```

Use the [benchmark protocol](../audit/PLACES_BENCHMARK_REPORT.md) for host runs. For a monthly review, compare source timestamps and checksums, download only changed data, produce a new audit and reconciliation, review differences and rights, check quotas, rehearse import, compare IDs and holds, then verify all deltas before any release decision. Missing in one release does not establish closure. The optional existing worker accepts --interval-seconds=2592000 for a rolling 30-day schedule. Keep it off. Controls are stage-specific. Use --memory-mb=640 for GIS, classification and comparison. Classification and comparison support --batch-size=1000. The GIS replay defaults to two threads and lacks general checkpoint migration. A fully unattended cross-source monthly workflow is not enabled.
