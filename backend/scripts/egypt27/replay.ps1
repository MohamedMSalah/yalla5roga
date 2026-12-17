# From backend. Requires the pre-cutover compact clone, never a live server.
$ErrorActionPreference='Stop'
$env:PGHOST='127.0.0.1'
$env:PGPORT='15469'
$env:PGDATABASE='yalla_test_egypt27_final'
$env:PGUSER='fixture'
$env:PGCLIENTENCODING='UTF8'
$env:PYTHONUTF8='1'
$env:NODE_ENV='test'
$env:DATABASE_URL='postgresql://fixture@127.0.0.1:15469/yalla_test_egypt27_final?sslmode=disable'
$env:DIRECT_URL=$env:DATABASE_URL
$python='.places-data/venv/Scripts/python.exe'
$psql='.places-data/v2-rehearsal/pgsql/bin/psql.exe'
$cache='.places-data/egypt27'
New-Item -ItemType Directory -Force $cache | Out-Null
function Get-CheckedArtifact($path,$uri,$sha){
    if(!(Test-Path -LiteralPath $path)){
        $part=$path+'.part'
        Invoke-WebRequest -Uri $uri -OutFile $part -MaximumRetryCount 2 -RetryIntervalSec 10 -TimeoutSec 120
        if((Get-FileHash -LiteralPath $part).Hash -ne $sha){throw "Release changed. Reassess $path"}
        Rename-Item -LiteralPath $part -NewName (Split-Path $path -Leaf)
    }
    if((Get-FileHash -LiteralPath $path).Hash -ne $sha){throw "Unexpected artifact $path"}
}
Get-CheckedArtifact "$cache/EG.zip" 'https://download.geonames.org/export/dump/EG.zip' '639d13662273d9420b1d2af3322f2ac7eb51c08ed42c9cda9eb87b4d57c40f5c'
Get-CheckedArtifact "$cache/adm1.geojson" 'https://www.geoboundaries.org/data/snapshots/1c423398df24ddf6e730b116567d2181c9782778d0459c3f3b76ca2f9f12b6bc/gbOpen/EGY/ADM1/geoBoundaries-EGY-ADM1.geojson' '4ba8c1be29e9b41231790a8959a8d04ecd9fb19a92a558f5c555f76edc74e564'
foreach($step in 'prepare','adm1','wikidata','geonames'){
    & $python "scripts/egypt27/$step.py"
    if($LASTEXITCODE){throw "Failed $step"}
}
$hashes=@{
    osm='e5046d5af355cdbf93e3fc15d3c7f464a3749505347116d1926f223ae4514b9f'
    supplement='ea49854ca0eb6d9070af817c57491657eca00ae5907b6c23249a8e9615f1b0ea'
    overture='f382e8318bcab8a949b3dbaaa61680f6e7ee1372c36d7b6e0d909b76c075cacb'
}
foreach($item in $hashes.Keys){
    $stamp=Get-Content -Raw "$cache/$item.json" | ConvertFrom-Json
    if($stamp[0][1] -ne $hashes[$item]){throw "Wrong input $item"}
}
foreach($step in 'stage','areas','classify','publish','quality','geonames','index'){
    & $psql -X -v ON_ERROR_STOP=1 -f "scripts/egypt27/$step.sql"
    if($LASTEXITCODE){throw "Failed $step"}
}
node scripts/egypt27/report.mjs
if($LASTEXITCODE){throw 'Failed report'}
node --import tsx scripts/egypt27/probe.mjs
if($LASTEXITCODE){throw 'Failed governorate probes'}
