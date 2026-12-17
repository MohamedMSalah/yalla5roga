import json,csv,hashlib,re
from pathlib import Path
raw=Path('.places-data/nationwide-1216/wikidata.json').read_bytes()
assert hashlib.sha256(raw).hexdigest()=='2b0e4145e180ea7c01bbf0f22dfa90d4a58a6dd1e9f8b10291a26c66a0ea5097'
categories={'Q33506':'museums','Q207694':'museums','Q22698':'parks','Q46169':'parks','Q24354':'theaters'}
with Path('.places-data/egypt27/wiki.csv').open('w',newline='',encoding='utf8') as f:
    w=csv.writer(f)
    for i,x in enumerate(json.loads(raw)['results']['bindings'],1):
        t=x['type']['value'].split('/')[-1]
        lon,lat=re.fullmatch(r'Point\(([-.0-9]+) ([-.0-9]+)\)',x['point']['value']).groups()
        w.writerow([i,x['item']['value'].split('/')[-1],t,categories[t],x.get('ar',{}).get('value'),x.get('en',{}).get('value'),lon,lat])
