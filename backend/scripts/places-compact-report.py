"""Publish aggregates only. No observation IDs or private names in the report."""
import csv
from pathlib import Path
import duckdb

p = Path(".places-data/national-pilot/compact")
def rows(file):
    with (p/file).open(encoding="utf8") as stream:
        yield from csv.DictReader(stream)
db = duckdb.connect()
db.execute("SET threads=2")
db.execute(f"create view evidence as select * from '{p.as_posix()}/cohort.parquet'")
db.execute(f"create view result as select * from '{p.as_posix()}/outcomes.csv'")
def distribution(field):
    return {k: list(values) for k,*values in db.execute(f"""
    select {field},count(*),count(*) filter(where decision='eligible'),
    count(*) filter(where decision='review'),count(*) filter(where decision='excluded')
    from evidence group by 1""").fetchall()}

lines = ["# Compact discovery evidence by geography and category",
         "", "December replay. [Interpretation and release limits](PLACES_COMPACT_REPLAY.md). Counts before identity resolution are observations. Visible and added count canonical staging IDs. The area column includes prior ambiguous area decisions. A source region does not establish an application area.", ""]
def table(headers, data):
    lines.append("| "+" | ".join(headers)+" |")
    lines.append("|"+"---|"*len(headers))
    for row in data:
        lines.append("| "+" | ".join(str(x or 0) for x in row)+" |")
    lines.append("")
areas = dict(db.execute("select region,count(*) from result where outcome in ('area','unverified_or_ambiguous_area') group by region").fetchall())
regions=distribution("region")
categories=distribution("category")
assert sum(a[0] for a in regions.values())==625420
assert sum(areas.values())==22795
assert sum(int(r['visible']) for r in rows("regions.csv"))==8999
headers=["Observations","Eligible","Review","Excluded"]
table(["Governorate","Code"]+headers+["Area pending","Visible","Added"],
      ([r['name_en'],r['region'],*regions[r['region']],areas.get(r['region']),r['visible'],r['added']] for r in rows("regions.csv")))
table(["Category","English","Arabic"]+headers+["Stored","Visible","Added"],
      [[r["id"],r["name_en"],r["name_ar"],*categories.get(r["id"],[0]*4),r["stored"],r["visible"],r["added"]] for r in rows("categories.csv")]+
      [["Unmapped","—","—",*categories[None],0,0,0]])
table(["Provider","Decision","Reason","Count"],db.execute("select provider,decision,reason,count(*) from evidence group by all order by all").fetchall())
table(["Provider","Eligible outcome","Count"],db.execute("select provider,outcome,count(*) from result group by all order by all").fetchall())
lines.extend(["## Source signals for eligible activity", "", "The OSM token is the first recorded activity tag. Other tags can determine the mapping. Overture can inherit from a taxonomy ancestor. See taxonomy.ts and overture-taxonomy.ts for precedence.", ""])
table(["Provider","Primary signal","Assigned category","Observations"],db.execute("select provider, coalesce(token,'other'),category,count(*) from evidence where decision='eligible' group by all order by all").fetchall())
Path("../docs/audit/PLACES_COMPACT_COUNTS.md").write_text("\n".join(lines)+"\n",encoding="utf8")
