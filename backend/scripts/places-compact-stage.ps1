# Only for a disposable clone of the December pilot. No environment profiles.
param([switch]$ApplyLocal)
$ErrorActionPreference='Stop'
$PSNativeCommandUseErrorActionPreference=$true
Set-Location (Join-Path $PSScriptRoot '..')
$bin=(Resolve-Path '.places-data/v2-rehearsal/pgsql/bin').Path
$env:PGHOST='127.0.0.1'
$env:PGPORT='15469'
$env:PGDATABASE='yalla_test_compact'
$env:PGUSER='fixture'
$env:PGCLIENTENCODING='UTF8'
$env:PYTHONUTF8='1'
$env:NODE_ENV='test'
$env:YALLA_TEST_DATABASE_URL='postgresql://fixture@127.0.0.1:15469/yalla_test_compact?sslmode=disable'
$env:DATABASE_URL=$env:YALLA_TEST_DATABASE_URL
$env:DIRECT_URL=$env:DATABASE_URL
$pilot='.places-data/national-pilot'
$dir="$pilot/compact"
$py='.places-data/venv/Scripts/python.exe'
$psql="$bin/psql.exe"
$target=& $psql -X -At -c "SELECT current_setting('data_directory') FROM catalog_state WHERE current_database()='yalla_test_compact' AND inet_server_port()=15469 AND host(inet_server_addr())='127.0.0.1' AND catalog_key='places'"
if(!$target -or (Resolve-Path $target).Path -ne (Resolve-Path '.places-data/nationwide-1216/pg').Path){throw 'Wrong cluster'}
$digests=@{
 osm='b2a443399dcdc1ad627a76825e455089f5f6f338e02dfb1456fac4c1eff38d4c'
 overture='004c0cff1fff01f65683c4cdcc6154409adea9af8ecbe7a9d96ae5eb603f8761'
 'osm-isolated'='293003c617906f8a7a6057a2602a0b7b0fe0c067b5134da7dd68efe8160daef8'
 'overture-isolated'='59ae157e3ba441e258f3e16d0e771d3a96864bc424078d30dddc0e5821318f6c'
}
node --import tsx scripts/places-replay.mjs
& $py scripts/places-cohort.py
$mode=if($ApplyLocal){'--apply-local'}else{'--dry-run'}
if($ApplyLocal){
 $baseline=& $psql -X -At -c "SELECT to_regclass('compact_audit.original') IS NOT NULL OR ((SELECT count(*) FROM places)=8053 AND (SELECT count(*) FROM discoverable_places)=7674 AND (SELECT revision FROM catalog_state WHERE catalog_key='places')=9690)"
 if($baseline -ne 't'){throw 'Expected the December pilot clone'}
 & $psql -X -f scripts/places-cohort.sql
}
foreach($name in 'osm','overture','osm-isolated','overture-isolated'){
 if($name -eq 'osm-isolated' -and $ApplyLocal){
  & $psql -X -f scripts/places-cohort.sql
  & $py scripts/places-isolated.py
 }
 $file="$dir/$name.ndjson.selection.json"
 if(!(Test-Path $file) -and !$ApplyLocal){Write-Output 'Second cohort requires first cohort on the isolated clone';break}
 node --import tsx scripts/places-staging.mjs --batch-size=2000 "--osm=$pilot/sources/osm-v3-ba2599db0964.manifest.json" --overture=.places-data/overture-v3-ba2599db0964.manifest.json "--reviewed=$file" "--expected-review=$($digests[$name])" $mode
}
node --import tsx scripts/places-staging.mjs --check-conflicts $mode
if($ApplyLocal){
 & $psql -X -f scripts/places-cohort.sql
 & $psql -X -v ON_ERROR_STOP=1 -c "\copy (SELECT k.id,k.name_en,k.name_ar,count(distinct p.id) stored,count(distinct d.id) visible,count(distinct d.id) filter(where o.id is null) added FROM place_categories k LEFT JOIN places p ON p.category_id=k.id LEFT JOIN discoverable_places d ON p.id=d.id LEFT JOIN compact_audit.original o ON p.id=o.id WHERE k.is_active GROUP BY k.id ORDER BY k.id) TO '$dir/categories.csv' CSV HEADER" -c "\copy (SELECT g.administrative_code region,g.name_en,count(d.id) visible,count(d.id) filter(where o.id is null) added FROM governorates g LEFT JOIN areas a ON g.id=a.governorate_id LEFT JOIN discoverable_places d ON a.id=d.area_id LEFT JOIN compact_audit.original o ON d.id=o.id GROUP BY g.id ORDER BY 1) TO '$dir/regions.csv' CSV HEADER"
 & $py scripts/places-compact-report.py
}
