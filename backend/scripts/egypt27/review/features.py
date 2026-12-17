"""Extract additional evidence from the pinned local files, without a network request."""
import csv, hashlib, json
from pathlib import Path
from urllib.parse import urlsplit
import duckdb

root = Path('.places-data')
out = root/'egypt27/review'
pins = {
    'osm':'e5046d5af355cdbf93e3fc15d3c7f464a3749505347116d1926f223ae4514b9f',
    'supplement':'ea49854ca0eb6d9070af817c57491657eca00ae5907b6c23249a8e9615f1b0ea',
    'overture':'f382e8318bcab8a949b3dbaaa61680f6e7ee1372c36d7b6e0d909b76c075cacb',
}
def sha(path):
    with path.open('rb') as f:
        return hashlib.file_digest(f,'sha256').hexdigest()

def domain(url):
    try:
        host=urlsplit(url if '://' in url else 'https://'+url).hostname
        if host and '.' in host:
            return host.lower().removeprefix('www.')
    except ValueError:
        return None

def extract(provider, path):
    scope={}
    with (out/'scope.csv').open(encoding='utf8') as f:
        for p,source_id,line in csv.reader(f):
            if p==provider:
                scope[int(line)]=source_id
    cur=duckdb.connect().execute('select line,payload from read_parquet(?) order by line',[str(path)])
    while rows:=cur.fetchmany(2048):
        for line,payload in rows:
            if line not in scope:
                continue
            x=json.loads(payload)['record']
            tags=x.get('tags') or {}
            ident=('place' if provider=='overture' else x['type'])+':'+str(x['id'])
            if ident!=scope.pop(line):
                raise ValueError('Observation mismatch')
            taxonomy=x.get('taxonomy') or {}
            sites=x.get('websites') or [tags.get('website') or tags.get('contact:website')]
            addr=(x.get('addresses') or [{}])[0]
            names=(x.get('names') or {}).get('common') or {}
            aliases=[tags.get(k) for k in ('alt_name','name:ar','name:en','int_name','official_name','short_name')]
            aliases += [names.get('en'),names.get('ar')]
            aliases=[a for a in aliases if isinstance(a,str) and 2<=len(a)<=180]
            features={k:tags[k] for k in ('amenity','shop','leisure','tourism','place','landuse','highway','public_transport','railway','bus','aeroway','power','man_made','waterway','historic','building','natural','office','craft','sport','cuisine','access','disused','abandoned','construction','military','dine_in','club','industrial','boundary','religion') if k in tags}
            yield (provider,ident,line,json.dumps(features),x.get('basic_category'),taxonomy.get('primary'),
                   json.dumps(taxonomy.get('alternates') or []),json.dumps(aliases),
                   domain(sites[0]) if sites and sites[0] else None,addr.get('country'),
                   tags.get('wikidata'),tags.get('brand:wikidata') or (x.get('brand') or {}).get('wikidata'),
                   bool(tags.get('opening_hours')),bool(x.get('socials')))
    if scope:
        raise ValueError('Missing source rows')

for provider,expected in pins.items():
    path=root/('gis-1216-final' if provider=='overture' else 'national-pilot/comparison')/(provider+'.raw.parquet')
    if sha(path)!=expected:
        raise ValueError('Wrong archive')
    key=[sha(Path(__file__)),sha(out/'scope.csv'),expected]
    stamp=out/(provider+'.json')
    target=out/(provider+'.csv')
    if stamp.exists() and target.exists() and json.loads(stamp.read_text())==[key,sha(target)]:
        continue
    part=target.with_suffix('.part')
    with part.open('w',newline='',encoding='utf8') as f:
        csv.writer(f).writerows(extract(provider,path))
    part.replace(target)
    stamp.write_text(json.dumps([key,sha(target)]))
    print(provider,target.stat().st_size,flush=True)
