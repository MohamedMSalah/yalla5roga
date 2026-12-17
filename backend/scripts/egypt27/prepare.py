"""Run from backend against the pinned nationwide replay archives. No network."""
import csv, hashlib, json, re
from pathlib import Path
import duckdb

base = Path('.places-data')
out = base/'egypt27'
out.mkdir(exist_ok=True)
def digest(path):
    with path.open('rb') as f:
        return hashlib.file_digest(f,'sha256').hexdigest()
def write(name, sources, rows):
    file = out/(name+'.csv')
    state = out/(name+'.json')
    key = [digest(Path(__file__)), *map(digest,sources)]
    if file.exists() and state.exists() and json.loads(state.read_text()) == [key,digest(file)]:
        return
    with file.with_suffix('.part').open('w',encoding='utf8',newline='') as f:
        csv.writer(f).writerows(rows())
    file.with_suffix('.part').replace(file)
    state.write_text(json.dumps([key,digest(file)]))
    print(name, file.stat().st_size,flush=True)

geo, = (base/'national-pilot/sources').glob('*geography.json')
adm = base/'nationwide-1216/adm2.geojson'
assert digest(geo)=='a51a12bc5898ee3ca7f6bc54baee5b20ca4c995cd162780c0bf0071a40c2e6a2'
assert digest(adm)=='af2775ca22cebe4b59cb64e86cbfb725c47a674aa7a9348c3f39687bb8df2b2d'
def shapes():
    for x in json.loads(geo.read_text(encoding='utf8'))['areas']:
        if x['reason'] or not x.get('geometry') or len(x['governorates'])!=1:
            continue
        def label(lang, regex):
            v = x.get('name_'+lang) or x.get('name') or ''
            if re.search(regex,v):
                return v.strip()
        yield ('osm',x['object_type'],x['external_id'],x['version'],x['governorates'][0],x.get('place'),label('ar','[ء-ي]'),label('en','[A-Za-z]'),json.dumps(x['geometry']))
    for x in json.loads(adm.read_text(encoding='utf8'))['features']:
        p=x['properties']
        yield ('geoboundaries','adm2',p['shapeID'],'EGY-ADM2-37247803',None,'district',None,p['shapeName'],json.dumps(x['geometry']))
write('shapes',[geo,adm],shapes)

def fingerprint(s):
    if s:
        return hashlib.sha256(s.strip().lower().encode()).hexdigest()
def raw(path,provider):
    cur=duckdb.connect().execute("select line,payload from read_parquet(?)",[str(path)])
    while batch:=cur.fetchmany(2048):
        for line,payload in batch:
            x=json.loads(payload)['record']
            tags=x.get('tags') or {}
            def first(k):
                return (x.get(k) or [None])[0]
            phone=first('phones') or tags.get('phone') or tags.get('contact:phone')
            digits=re.sub(r'\D','',phone or '')[-10:]
            website=first('websites') or tags.get('website') or tags.get('contact:website')
            licenses=sorted(set(s.get('license') or 'unknown' for s in x.get('sources',[])))
            datasets=sorted(set(s.get('dataset') or 'unknown' for s in x.get('sources',[])))
            oid=('place' if provider=='overture' else x['type'])+':'+str(x['id'])
            yield (provider,line,oid,','.join(licenses),','.join(datasets),fingerprint(digits) if len(digits)==10 else None,fingerprint(website),tags.get('brand:wikidata'),tags.get('access'),tags.get('highway'),tags.get('building'),tags.get('disused'),tags.get('tourism'),tags.get('amenity'))
for provider in ['osm','supplement','overture']:
    path=base/('gis-1216-final' if provider=='overture' else 'national-pilot/comparison')/(provider+'.raw.parquet')
    write(provider,[path],lambda: raw(path,provider))
