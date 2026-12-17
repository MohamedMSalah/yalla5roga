import hashlib,csv,json
from pathlib import Path
root=Path('.places-data/egypt27')
data=(root/'adm1.geojson').read_bytes()
assert hashlib.sha256(data).hexdigest()=='4ba8c1be29e9b41231790a8959a8d04ecd9fb19a92a558f5c555f76edc74e564'
with (root/'adm1.csv').open('w',newline='',encoding='utf8') as f:
    csv.writer(f).writerows((x['properties']['shapeISO'],json.dumps(x['geometry'])) for x in json.loads(data)['features'])
