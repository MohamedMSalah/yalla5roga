# Run from backend on the dedicated clone of the accepted Egypt checkpoint.
$ErrorActionPreference='Stop'
$env:PGHOST='127.0.0.1'
$env:PGPORT='15469'
$env:PGUSER='fixture'
$env:PGDATABASE='yalla_test_egypt27_review'
$env:PGCLIENTENCODING='UTF8'
$env:PYTHONUTF8='1'
$env:NODE_ENV='test'
$env:DATABASE_URL='postgresql://fixture@127.0.0.1:15469/yalla_test_egypt27_review?sslmode=disable'
$env:DIRECT_URL=$env:DATABASE_URL
$cache='.places-data/egypt27/review'
$psql='.places-data/v2-rehearsal/pgsql/bin/psql.exe'
$folder='scripts/egypt27/review'
New-Item -ItemType Directory -Force $cache,../docs/audit/egypt27/review | Out-Null
foreach ($step in 'start','evidence','geography','assess','match','screen','branches','publish','finalize') {
    if($step -eq 'evidence') {
        & .places-data/venv/Scripts/python.exe "$folder/features.py"
        if($LASTEXITCODE){throw 'Pinned evidence failed'}
    }
    & $psql -X -v ON_ERROR_STOP=1 -f "$folder/$step.sql"
    if($LASTEXITCODE){throw "Review failed at $step"}
}
node "$folder/report.mjs"
if($LASTEXITCODE){throw 'Final audit failed'}
node --import tsx "$folder/verify.mjs"
if($LASTEXITCODE){throw 'API regression failed'}
