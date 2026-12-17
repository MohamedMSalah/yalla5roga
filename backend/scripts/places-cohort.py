"""Build the private staging input, with checkpoint hashes and no network."""
import json
from pathlib import Path
from collections import Counter
import duckdb
from places_classify import geonames
from places_sources import digest, read_json, atomic_json

root = Path(".places-data")
pilot = root/"national-pilot"
out = pilot/"compact"
audit = root/"audit-eg-7oYzFz"
manifest = read_json(pilot/"sources/osm-v3-ba2599db0964.manifest.json")
geo = pilot/"sources/EG.zip"
if digest(geo) != read_json(pilot/"recovery/complete.json")["inputs"][1]:
    raise ValueError("Changed GeoNames")
other = {"GeoNames": dict(geonames(geo, Path(manifest["boundary_path"]), out/"geo.ndjson"))}
for provider, source in read_json(audit/"supplementary.json")["sources"].items():
    counts = Counter()
    with (audit/(provider+".review.ndjson")).open(encoding="utf8") as f:
        for text in f:
            row = json.loads(text)
            counts[row["reason"]] += 1
    if counts != source["counts"]:
        raise ValueError(provider)
    other[provider] = dict(counts)
db = duckdb.connect()
db.execute("set threads=2")
db.execute("set memory_limit='640MB'")
queries = []
for name in ("osm","supplement","overture"):
    raw = (root/"gis-1216-final" if name=="overture" else pilot/"comparison")/(name+".normalized.parquet")
    checkpoint = read_json(raw.parent/"complete.json")
    expected = checkpoint["outputs"][raw.name]["sha256"] if name=="overture" else checkpoint["files"][raw.name]
    replay = out/(name+".ndjson")
    if digest(raw)!=expected or digest(replay)!=read_json(out/(replay.name+".json"))["hash"]:
        raise ValueError(name)
    queries.append(f"""select '{name}' provider,r.id,r.region,r.category,r.decision,r.reason,r.previous,r.token,
       n.latitude,n.longitude,n.normalized_name,n.brand,n.address,n.confidence,n.sha256,n.line,n.release_id,n.name,n.name_ar,n.name_en,n.operating_status
       from read_json_auto('{replay.as_posix()}',columns={{'line':'BIGINT','id':'VARCHAR','region':'VARCHAR','category':'VARCHAR','decision':'VARCHAR','reason':'VARCHAR','previous':'VARCHAR','token':'VARCHAR'}}) r
       join '{raw.as_posix()}' n on r.line=n.line and r.id=n.type||':'||n.id and r.region=n.region""")
db.execute("create temp table cohort as "+" union all ".join(queries))
if db.execute("select count(*) from cohort").fetchone()[0]!=625420:
    raise ValueError("source alignment")
db.execute(f"copy (select * exclude(release_id,name,name_ar,name_en,operating_status) from cohort) to '{out.as_posix()}/cohort.parquet' (format parquet)")
db.execute(f"""copy (select * exclude(release_id,name,name_ar,name_en,operating_status) from cohort where decision='eligible' order by provider,id) to '{out.as_posix()}/eligible.csv' (header)""")
db.execute(f"""copy (select provider,id,reason from cohort where decision='excluded'
  and token in ('bar_and_grill_restaurant','swimming_instructor') and reason in ('prohibited_primary_source','irrelevant_activity'))
  to '{out.as_posix()}/policy.csv' (header)""")
# Keep the full source corpus private, including out-of-scope features and unknown types.
db.execute(f"""copy (select *, case when category is not null then 'outing:'||category
  when nullif(trim(token),'') is not null then 'source:'||token else 'unclassified:'||coalesce(reason,'unknown') end classification
  from cohort order by provider,id) to '{out.as_posix()}/observations.csv' (header)""")
atomic_json(out/"other.json",other)
print(other, digest(out/"eligible.csv"))
