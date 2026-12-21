"""Pinned CC0 query result. Coordinates are source venues only."""
import csv, hashlib, json, re
from pathlib import Path
root = Path('.places-data/egypt27/audit')
data = (root/'institutions.json').read_bytes()
if hashlib.sha256(data).hexdigest() != '5e15e80ce30c56e85269f8548398d48b2859a5be769d5c6f88b860e486d6126e':
    raise ValueError('Unexpected Wikidata release')
with (root/'institutions.csv').open('w', encoding='utf8', newline='') as f:
    w = csv.writer(f)
    for i, row in enumerate(json.loads(data)['results']['bindings'], 1):
        def get(k):
            return row.get(k, {}).get('value', '')
        lon, lat = re.fullmatch(r'Point\(([-.0-9]+) ([-.0-9]+)\)', get('coord')).groups()
        w.writerow([i, get('item').split('/')[-1],get('type').split('/')[-1],get('en'),get('ar'),lon,lat,get('website'),get('osm')])
