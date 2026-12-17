"""Index only potential outing features from the CC BY 4.0 Egyptian gazetteer."""
import csv, hashlib, zipfile
from pathlib import Path

root=Path('.places-data/egypt27')
archive=root/'EG.zip'
if hashlib.sha256(archive.read_bytes()).hexdigest()!='639d13662273d9420b1d2af3322f2ac7eb51c08ed42c9cda9eb87b4d57c40f5c':
    raise ValueError('Unexpected GeoNames release. Review provenance before changing the pinned hash.')
features=dict(MUS='museums',MALL='shopping_malls',LIBR='libraries',THTR='theaters',ZOO='zoos',
              PRK='parks',GDN='gardens',BCH='beaches',REST='restaurants',MKT='markets',
              HSTS='historical_attractions',PYR='historical_attractions',MNMT='historical_attractions',
              TMPL='historical_attractions',CSTL='historical_attractions')
with zipfile.ZipFile(archive) as z, (root/'geonames.csv').open('w',newline='',encoding='utf8') as f:
    w=csv.writer(f)
    for row in z.open('EG.txt'):
        fields=row.decode('utf8').strip().split('\t')
        if fields[7] not in features or fields[8]!='EG':
            continue
        w.writerow([fields[0],fields[1],fields[2],fields[3],fields[4],fields[5],fields[7],features[fields[7]],fields[18]])
