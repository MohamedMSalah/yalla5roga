# Run from backend on the dedicated clone of the accepted Egypt checkpoint.
$ErrorActionPreference='Stop'
$env:PGHOST='127.0.0.1'
$env:PGPORT='15469'
$env:PGUSER='fixture'
$env:PGDATABASE='yalla_test_egypt27_metro'
$env:PGCLIENTENCODING='UTF8'
$env:PYTHONUTF8='1'
$env:NODE_ENV='test'
$env:DATABASE_URL='postgresql://fixture@127.0.0.1:15469/yalla_test_egypt27_metro?sslmode=disable'
$env:DIRECT_URL=$env:DATABASE_URL
$cache='.places-data/egypt27/metro'
$psql='.places-data/v2-rehearsal/pgsql/bin/psql.exe'
$folder='scripts/egypt27/metro'
New-Item -ItemType Directory -Force $cache,../docs/audit/egypt27/metro | Out-Null
& .places-data/venv/Scripts/python.exe "$folder/extract.py"
if($LASTEXITCODE){throw 'Invalid release'}
foreach ($step in 'stage','publish','branches') {
    & $psql -X -v ON_ERROR_STOP=1 -f "$folder/$step.sql"
    if($LASTEXITCODE){throw "Metro validation failed at $step"}
}
node --import tsx "$folder/verify.mjs"
if($LASTEXITCODE){throw 'API regression failed'}
