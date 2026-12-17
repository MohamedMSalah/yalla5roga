"""Run from backend. Only complete, digest-pinned local responses may enter the review."""
import csv
import hashlib
import json
import re
from pathlib import Path

root = Path('.places-data/egypt27/metro')
query = """SELECT ?item ?type ?point ?en ?ar WHERE {
 { SELECT DISTINCT ?item ?type ?point WHERE {
 VALUES ?type {wd:Q7075 wd:Q11315 wd:Q41253 wd:Q30022 wd:Q1329623 wd:Q4989906 wd:Q16560 wd:Q24699794 wd:Q23413 wd:Q11707 wd:Q11756 wd:Q570116 wd:Q126793 wd:Q22698 wd:Q46169 wd:Q24354}
 ?item wdt:P17 wd:Q79; wdt:P31 ?type; wdt:P625 ?point .
 } LIMIT 400 }
 FILTER NOT EXISTS { ?item wdt:P576 ?end }
 OPTIONAL { ?item rdfs:label ?ar FILTER(lang(?ar)="ar") }
 OPTIONAL { ?item rdfs:label ?en FILTER(lang(?en)="en") }
}"""
# https://query.wikidata.org/sparql?format=json&query=...
# https://cdn.jsdelivr.net/npm/name-suggestion-index@9.0.20261121/dist/json/nsi.min.json
def pinned(file, digest):
    raw = (root / file).read_bytes()
    if hashlib.sha256(raw).hexdigest() != digest:
        raise ValueError(f'Review new release before use: {file}')
    return json.loads(raw)

venues = pinned('venues.json', 'c89a91ae68dee0a45eeea61dcf1cc8ddb780a5ad2896b817da8e3db5b07fe56b')
index = pinned('nsi.min.json', '3ee52cb76f1058cd47198310f098bc20c08af1ca765d1de599d0da0139235c32')
categories = dict(Q7075='libraries', Q11315='shopping_malls', Q41253='cinemas',
                  Q30022='cafes', Q1329623='cultural_centers', Q24699794='museums',
                  Q11707='restaurants', Q22698='parks', Q24354='theaters')
with (root / 'facts.csv').open('w', newline='', encoding='utf8') as f:
    writer = csv.writer(f)
    for item in venues['results']['bindings']:
        qid = item['item']['value'].split('/')[-1]
        kind = item['type']['value'].split('/')[-1]
        lon, lat = re.fullmatch(r'Point\(([-.0-9]+) ([-.0-9]+)\)', item['point']['value']).groups()
        writer.writerow([qid,kind,categories.get(kind),item.get('en',{}).get('value'),
                         item.get('ar',{}).get('value'),lon,lat])
with (root / 'brands.csv').open('w', newline='', encoding='utf8') as f:
    writer = csv.writer(f)
    for path, group in index['nsi'].items():
        if not path.startswith('brands/'):
            continue
        for record in group['items']:
            tags = record['tags']
            qid = tags.get('brand:wikidata')
            scope = record['locationSet']
            if (qid and any(x in ('eg','001') for x in scope.get('include',[]))
                    and 'eg' not in scope.get('exclude',[])):
                writer.writerow([record['id'],path,qid,tags.get('brand'),tags.get('brand:ar'),tags.get('brand:en')])
