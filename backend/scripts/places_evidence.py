"""Supplementary evidence only. Never write a V3 manifest or publish these inputs."""
import argparse
from collections import Counter
import json
from pathlib import Path
import re
from urllib.parse import quote
import duckdb
from shapely.geometry import Point, shape
from shapely.strtree import STRtree
from places_sources import CACHE, GOVERNORATES, GovernorateClipper, atomic_json, digest, read_json, remote

SPIDERS = ("burger_king_eg", "dominos_pizza_eg", "mcdonalds_eg")
QUERY = 'SELECT ?item ?type ?point ?ar ?en WHERE { VALUES ?type { wd:Q33506 wd:Q570116 wd:Q22698 wd:Q24354 wd:Q46169 wd:Q207694 wd:Q515111 } ?item wdt:P17 wd:Q79; wdt:P31 ?type; wdt:P625 ?point. OPTIONAL { ?item rdfs:label ?ar FILTER(LANG(?ar)="ar") } OPTIONAL { ?item rdfs:label ?en FILTER(LANG(?en)="en") } }'
GB = "https://www.geoboundaries.org/api/current/gbOpen/EGY/ADM2/"
ATP = "https://data.alltheplaces.xyz/runs/latest"


def acquire(root):
    remote(GB, root / "gb.json")
    metadata = read_json(root / "gb.json")
    url = metadata["gjDownloadURL"]
    if not re.fullmatch(r"https://www\.geoboundaries\.org/data/snapshots/[0-9a-f]+/gbOpen/EGY/ADM2/geoBoundaries-EGY-ADM2\.geojson", url):
        raise ValueError("Unrecognized Egypt boundary source")
    remote(url, root / "adm2.geojson")
    remote("https://query.wikidata.org/sparql?format=json&query=" + quote(QUERY, safe=""), root / "wikidata.json")
    remote(ATP + ".json", root / "atp.json")
    for spider in SPIDERS:
        remote(f"{ATP}/output/{spider}.geojson", root / f"{spider}.geojson")


def wikidata(data):
    for row in data["results"]["bindings"]:
        item = row["item"]["value"].split("/")[-1]
        point = re.fullmatch(r"Point\(([-0-9.]+) ([-0-9.]+)\)", row["point"]["value"])
        if not re.fullmatch(r"Q[0-9]+", item) or not point:
            raise ValueError("Unexpected Wikidata result")
        yield item, float(point[1]), float(point[2]), row, "review_type_and_identity"


def all_the_places(data, spider):
    attrs = data["dataset_attributes"]
    if attrs["@spider"] != spider or spider not in SPIDERS:
        raise ValueError("Unexpected spider")
    reason = "rights_review" if attrs.get("spider:robots_txt") == "ignored" else "review_branch_and_identity"
    for feature in data["features"]:
        if feature["geometry"]["type"] != "Point":
            raise ValueError("Expected branch point")
        lon, lat = feature["geometry"]["coordinates"]
        yield feature["id"], lon, lat, feature, reason


def foursquare(path):
    # Only a locally obtained, reviewed OS Places Parquet release is supported.
    with duckdb.connect(config={"threads": "2", "memory_limit": "512MB"}) as db:
        rows = db.execute("""SELECT fsq_place_id, longitude, latitude, name, fsq_category_labels, date_closed
          FROM read_parquet(?) WHERE country='EG'""", [str(path.resolve(strict=True))])
        while batch := rows.fetchmany(1000):
            for key, lon, lat, name, labels, closed in batch:
                yield key, lon, lat, {"name": name, "categories": labels, "closed": closed}, (
                    "closure_evidence" if closed else "review_type_and_identity")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("audit", type=Path)
    parser.add_argument("manifest", type=Path)
    parser.add_argument("--cache", type=Path, default=CACHE / "supplementary")
    parser.add_argument("--download", action="store_true")
    parser.add_argument("--fsq", type=Path)
    parser.add_argument("--fsq-release")
    args = parser.parse_args()
    root = args.cache
    root.mkdir(parents=True, exist_ok=True)
    if args.download:
        acquire(root)
    manifest = read_json(args.manifest)
    boundary = args.manifest.parent / manifest["boundary_path"]
    if digest(boundary) != manifest["boundary_sha256"]:
        raise ValueError("Changed governorate boundaries")
    clip = GovernorateClipper(read_json(boundary)["features"], GOVERNORATES)
    meta = read_json(root / "gb.json")
    features = read_json(root / "adm2.geojson")["features"]
    if len(features) != int(meta["admUnitCount"]) or any(
            f["properties"]["shapeGroup"] != "EGY" or f["properties"]["shapeType"] != "ADM2" for f in features):
        raise ValueError("Unexpected administrative layer")
    shapes = [shape(f["geometry"]) for f in features]
    ids = [f["properties"]["shapeID"] for f in features]
    if len(ids) != len(set(ids)) or any(not g.is_valid for g in shapes):
        raise ValueError("Invalid district inventory")
    tree = STRtree(shapes)
    report = {"boundary": {k: meta[k] for k in ("boundaryID", "boundaryLicense", "boundarySource", "boundaryYear")},
              "district_sha256": digest(root / "adm2.geojson"), "sources": {}}

    def district(lon, lat):
        matches = tree.query(Point(lon, lat), predicate="covered_by")
        return ids[matches[0]] if len(matches) == 1 else None

    def review(key, path, release, license_id, rows):
        counts = Counter()
        with (args.audit / (key + ".review.ndjson")).open("w", encoding="utf8") as out:
            for source_id, lon, lat, raw, reason in rows:
                region, issue = clip.classify(lon, lat)
                counts[issue or reason] += 1
                record = dict(source_id=source_id, region=region, reason=issue or reason,
                              status="INVALID" if issue else "NEEDS_REVIEW", raw=raw, lon=lon, lat=lat)
                out.write(json.dumps(record, ensure_ascii=False, default=str) + "\n")
        report["sources"][key] = dict(sha256=digest(path), release=release, license=license_id, counts=counts)
    path = root / "wikidata.json"
    review("wikidata", path, digest(path), "CC0-1.0", wikidata(read_json(path)))
    for spider in SPIDERS:
        path = root / (spider + ".geojson")
        data = read_json(path)
        review(spider, path, data["dataset_attributes"]["spider:collection_time"], "CC0-1.0",
               all_the_places(data, spider))
    if args.fsq:
        if not args.fsq_release or args.fsq.suffix != ".parquet":
            raise ValueError("Supply --fsq-release for the reviewed OS Places parquet")
        review("foursquare", args.fsq, args.fsq_release, "Apache-2.0", foursquare(args.fsq))
    # Count candidates by independent district layer, never assign a V2 area ID.
    for entry in read_json(args.audit / "report.json"):
        evidence = args.audit / (entry["source"] + ".ndjson")
        if digest(evidence) != entry["evidence_sha256"]:
            raise ValueError("Changed audit evidence")
        counts = Counter()
        with evidence.open(encoding="utf8") as stream:
            for line in stream:
                candidate = json.loads(line).get("candidate")
                if candidate:
                    counts[district(candidate["longitude"], candidate["latitude"]) or "unresolved"] += 1
        report[entry["source"]] = counts
    report["districts"] = {f["properties"]["shapeID"]: f["properties"]["shapeName"] for f in features}
    atomic_json(args.audit / "supplementary.json", report)
    print(json.dumps(report["sources"]))


if __name__ == "__main__":
    main()
