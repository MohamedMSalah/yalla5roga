"""Prepare representative points only. CC BY 3.0 Pleiades contributors, https://pleiades.stoa.org/downloads."""
from pathlib import Path
import csv
import gzip
import hashlib

root = Path('.places-data/egypt27/audit')
archive = root / 'ancient.csv.gz'
if hashlib.sha256(archive.read_bytes()).hexdigest() != '80476890ee997c840b14a864f58ca06b7bb4847aa5d872fb7eb9b3c70a074b3f':
    raise ValueError('Unexpected Pleiades snapshot. Review and version before use.')
with gzip.open(archive, 'rt', encoding='utf8') as src, (root / 'heritage.csv').open('w', encoding='utf8', newline='') as dst:
    writer = csv.writer(dst)
    rows = 0
    for rows, row in enumerate(csv.DictReader(src), 1):
        if not row['reprLat'] or not row['reprLong']:
            continue
        lat, lon = float(row['reprLat']), float(row['reprLong'])
        if 21.5 <= lat <= 32 and 24.5 <= lon <= 37:
            writer.writerow([row[k] for k in ('id','title','featureTypes','locationPrecision','modified','authors','path')] + [lon, lat])
    print('World records', rows)
