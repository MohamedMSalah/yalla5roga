# From backend. Requires the isolated metro clone, validated local extracts and 26 migrations.
$ErrorActionPreference='Stop'
$bin=(Resolve-Path .places-data/v2-rehearsal/pgsql/bin).Path
 $env:PGUSER="fixture"
$env:PGHOST="127.0.0.1"
$env:PGPORT="15469"
$env:PGDATABASE="yalla_test_egypt27_cities"
$env:PGCLIENTENCODING='UTF8'
$env:PYTHONUTF8='1'
$env:DATABASE_URL='postgresql://fixture@127.0.0.1:15469/yalla_test_egypt27_cities?sslmode=disable'
$env:DIRECT_URL=$env:DATABASE_URL
$env:NODE_ENV='test'

$path='scripts/egypt27/cities'
$cache='.places-data/egypt27/cities'
$pins=@{
    'osm.csv'='0D3D70556ED08451F4702637B01DE16BA13FC2458875A2ECA66A2D16510E745A'
    'atp.csv'='3E7BE254115428F7277BB7331F2630D8DE0851DC6E18DEF7128C366261E8064E'
    'overture.csv'='7A8F61C8E08C0D005F683E4C3394AA3BF2E1FBC1E6C7F626046C215DE1D2714A'
}
foreach($file in $pins.Keys){
    if((Get-FileHash -LiteralPath (Join-Path $cache $file) -Algorithm SHA256).Hash -ne $pins[$file]){
        throw "Changed source file $file. Start a separate reviewed release."
    }
}
foreach($name in 'stage','classify','resolve','publish','units','osm','relations','enrich','libraries','validate'){
    & "$bin/psql.exe" -X -v ON_ERROR_STOP=1 -f "$path/$name.sql"
    if($LASTEXITCODE){throw "City validation failed in $name"}
}
node --import tsx "$path/verify.mjs"
if($LASTEXITCODE){throw 'City API verification failed'}
node --import tsx "$path/repeated.mjs"
if($LASTEXITCODE){throw 'Repeated discovery failed'}
node "$path/report.mjs"
if($LASTEXITCODE){throw 'City metrics failed'}
