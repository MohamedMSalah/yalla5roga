"""Freeze the second, isolated recovery cohort before either import."""
import csv
from pathlib import Path
from places_sources import read_json, atomic_json, digest
out = Path(".places-data/national-pilot/compact")
for provider in ("osm", "overture"):
    dest = out/(provider+"-isolated.ndjson.selection.json")
    if not dest.exists():
        sel = read_json(out/(provider+".ndjson.selection.json"))
        with (out/"outcomes.csv").open(encoding="utf8") as rows:
            sel["ids"] = [r["id"] for r in csv.DictReader(rows)
                          if r["provider"]==provider and r["outcome"]=="isolated"]
        atomic_json(dest,sel)
        atomic_json(out/(provider+"-isolated.ndjson.json"),dict(selection=digest(dest)))
    print(provider,digest(dest))
