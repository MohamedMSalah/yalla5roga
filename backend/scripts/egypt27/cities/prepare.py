"""Prepare bounded, provider-specific local review files. Never publish phone or URL fields."""
from collections import Counter
from pathlib import Path
from urllib.parse import urlsplit
import csv, hashlib, json, re, sys

base=Path('.places-data/egypt27')
out=base/'cities'
def sha(file):
    with file.open('rb') as f:
        return hashlib.file_digest(f,'sha256').hexdigest()
def digest(value):
    return hashlib.sha256(value.strip().lower().encode()).hexdigest() if value else None
def hostname(url):
    try:
        return urlsplit(url if '://' in url else 'https://'+url).hostname.removeprefix('www.')
    except (ValueError,AttributeError):
        return None
def phone(value):
    digits=re.sub(r'\D','',value or '')[-10:]
    return digest(digits) if len(digits)==10 else None

def features(archive, provider):
    with archive.open(encoding='utf8') as file:
        for line,row in enumerate(file,1):
            item=json.loads(row)
            x=item['record']
            if provider=='overture':
                names=x.get('names') or {}
                alt=names.get('common') or {}
                b=x.get('brand') or {}
                addr=(x.get('addresses') or [{}])[0]
                tax=x.get('taxonomy') or {}
                website=(x.get('websites') or [''])[0]
                licenses=sorted(set(s['license'] for s in x['sources']))
                assert set(licenses)<=set(['CC0-1.0','Apache-2.0','CDLA-Permissive-2.0']) and licenses
                yield (line,'place:'+x['id'],item['region'],names.get('primary'),alt.get('ar'),alt.get('en'),
                       x['longitude'],x['latitude'],tax.get('primary'),x.get('basic_category'),
                       x.get('confidence'),x.get('operating_status'),(b.get('names') or {}).get('primary'),
                       b.get('wikidata'),addr.get('freeform'),addr.get('country'),hostname(website),
                       phone((x.get('phones') or [''])[0]),digest(website),','.join(licenses),
                       ','.join(sorted(set(s['dataset'] for s in x['sources']))),json.dumps(tax.get('alternates') or []))
            else:
                t=x['tags']
                key=next((k for k in ['amenity','shop','leisure','tourism','historic','sport','natural'] if t.get(k)),None)
                addr=t.get('addr:full') or t.get('addr:street')
                website=t.get('website') or t.get('contact:website') or ''
                yield (line,x['type']+':'+str(x['id']),item['region'],t.get('name') or t.get('name:ar') or t.get('name:en'),
                       t.get('name:ar'),t.get('name:en'),x['lon'],x['lat'],key+'='+t[key] if key else None,
                       None,None,None,t.get('brand'),t.get('brand:wikidata'),addr,t.get('addr:country'),
                       hostname(website),phone(t.get('phone') or t.get('contact:phone')),digest(website),
                       'ODbL-1.0','OSM',json.dumps({k:v for k,v in t.items() if k in ['access','access:conditional','disused','abandoned','military','opening_hours','cuisine','alcohol','amenity','shop','building','highway','leisure','tourism','sport','name:en']}))

def branches(folder):
    for member in json.loads((folder/'members.json').read_bytes()):
        name=member['name']
        for x in json.loads((folder/(name+'.json')).read_bytes()):
            p=x['properties']
            lon,lat=x['geometry']['coordinates'][:2]
            yield (name,p.get('ref'),p.get('brand:wikidata'),p.get('brand'),p.get('name'),p.get('name:ar'),
                   p.get('name:en'),p.get('branch'),p.get('addr:full') or p.get('addr:street_address'),
                   p.get('addr:country'),lon,lat,hostname(p.get('@source_uri') or ''),p.get('opening_hours'),
                   phone(p.get('phone')),member['sha256'])

def write(name,src,rows):
    fingerprint=[sha(Path(__file__)),sha(src)]
    dest=out/(name+'.csv')
    state=out/(name+'.state')
    if dest.exists() and state.exists() and json.loads(state.read_bytes())==fingerprint+[sha(dest)]:
        return
    with dest.with_suffix('.tmp').open('w',encoding='utf8',newline='') as f:
        w=csv.writer(f)
        for i,row in enumerate(rows,1):
            w.writerow(row)
    dest.with_suffix('.tmp').replace(dest)
    print(name,i)
    state.write_text(json.dumps(fingerprint+[sha(dest)]))
if __name__=='__main__':
    for provider in sys.argv[1:]:
        if provider=='atp':
            write(provider,out/'atp/members.json',branches(out/'atp'))
            continue
        folder=base/'dec' if provider=='overture' else out/'chunks'
        manifest=json.loads((folder/(provider+'-v3-637a5af927dd.manifest.json')).read_bytes())
        assert manifest['complete'] and set(manifest['records'])=={'EG-C','EG-ALX','EG-GZ'}
        path=Path(manifest['path'])
        assert sha(path)==manifest['sha256']
        if provider=='overture':
            assert manifest['sha256']=='53af0dc70e9962e058ae10cf000b5caa0dd7e584668d8a5445ec1701d8acfa7a'
        elif provider=='osm':
            if manifest['sha256']!='30faf75dce660a90a01ebcc0bd8e57ba4c2ca83adc038c111ec913d8856dcdc3':
                raise ValueError('Unexpected OSM extract')
        else:
            raise ValueError('Unsupported release')
        write(provider,path,features(path,provider))
