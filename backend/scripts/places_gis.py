"""Recheck existing nationwide evidence locally. Writes private review files only."""
import argparse
from collections import Counter, defaultdict
import gzip
import json
from pathlib import Path
import subprocess
import time

import duckdb
from shapely import STRtree, Point, prepare
from shapely.geometry import shape

from places_sources import GOVERNORATES, ROOT, GovernorateClipper, atomic_json, digest, read_json


def require(ok, message):
    if not ok:
        raise ValueError(message)


def checked(path, expected):
    require(digest(path) == expected, f"Digest mismatch: {path.name}")
    return path


def rows(path):
    with path.open(encoding="utf8") as stream:
        for line in stream:
            yield json.loads(line)


def emit(file, row):
    file.write(json.dumps(row, ensure_ascii=False, separators=(",", ":"), allow_nan=False) + "\n")


def verify(source, path, report, audit):
    m = read_json(path)
    require(m["source"] == source and m["country"] == "EG" and m["complete"] is True
            and m["schema_version"] == 3 and m["format"] == "ndjson"
            and m["governorates"] == sorted(GOVERNORATES) == sorted(m["records"])
            and m["records"] == report["raw"] and m["release"] == report["release"]
            and m["sha256"] == report["sha256"] and m["boundary_sha256"] == report["boundary"],
            "Unexpected V3 scope, release or evidence")
    return (m, checked(path.parent / m["path"], m["sha256"]),
            checked(audit / f"{source}.ndjson", report["evidence_sha256"]),
            checked(path.parent / m["boundary_path"], m["boundary_sha256"]))


class Districts:
    def __init__(self, features):
        self.ids = []
        self.names = {}
        shapes = []
        for f in features:
            p, g = f["properties"], shape(f["geometry"])
            key = p["shapeID"]
            require(p["shapeGroup"] == "EGY" and p["shapeType"] == "ADM2" and key not in self.names
                    and g.geom_type in ("Polygon", "MultiPolygon") and g.is_valid and not g.is_empty,
                    "Invalid district inventory")
            self.ids.append(key)
            self.names[key] = p["shapeName"]
            prepare(g)
            shapes.append(g)
        self.tree = STRtree(shapes)

    def classify(self, point):
        matches = [self.ids[i] for i in self.tree.query(point) if self.tree.geometries[i].covers(point)]
        if len(matches) != 1:
            return {"adm2_status": "ambiguous" if matches else "missing", "adm2_id": None,
                    "adm2_name": None, "adm2_matches": sorted(matches)}
        return {"adm2_status": "unique", "adm2_id": matches[0], "adm2_name": self.names[matches[0]]}


def identity(r):
    return r["source"], r["type"], str(r["id"])


def helper(mode, raw, evidence, out):
    subprocess.run(["node", "--import", "tsx", "scripts/places-gis-analysis.mjs",
                    mode, raw, evidence, out], check=True, cwd=ROOT)


def compare(out, leads, points):
    tree = STRtree(points)
    pairs = 0
    with (out / "pairs.ndjson").open("x", encoding="utf8") as stream:
        for i, point in enumerate(points):
            for j in sorted(tree.query(point, predicate="dwithin", distance=0.0007)):
                if j > i:
                    emit(stream, [i, int(j)])
                    pairs += 1
    helper("pairs", out / "candidates.ndjson", out / "pairs.ndjson", out)
    flags = defaultdict(set)
    counts = Counter()
    for row in rows(out / "matches.ndjson"):
        counts[row["match"]] += 1
        for idx in (row["i"], row["j"]):
            flags[idx].add(row["match"])
    with (out / "leads.ndjson").open("x", encoding="utf8") as stream:
        for i, lead in enumerate(leads):
            lead["duplicate_review"] = sorted(flags.get(i, ()))
            emit(stream, lead)
    return dict(pairs=pairs, matches=counts, flagged=len(flags))


def common_region(clips, point, expected):
    for clip in clips:
        regions = [clip.regions[i] for i in clip.tree.query(point)
                   if clip.tree.geometries[i].covers(point)]
        require(regions == [expected], "Governorate conflict between releases")


def geography(inputs, audit, cache, out):
    info = read_json(audit / "supplementary.json")
    metadata = read_json(cache / "gb.json")
    require(metadata["boundaryID"] == info["boundary"]["boundaryID"] == "EGY-ADM2-37247803",
            "Unexpected administrative release")
    districts = Districts(read_json(checked(cache / "adm2.geojson", info["district_sha256"]))["features"])
    require(len(districts.ids) == int(metadata["admUnitCount"]) == 365 and districts.names == info["districts"],
            "District inventory differs from the audit")
    boundaries = {entry[0]["boundary_sha256"]: entry[3] for entry in inputs.values()}
    clips = [GovernorateClipper(read_json(path)["features"], GOVERNORATES) for path in boundaries.values()]
    for clip in clips:
        for polygon in clip.polygons.values():
            prepare(polygon)
    queue = {}
    prior = read_json(audit / "reconciliation.json")
    for entry in rows(audit / "reconciliation.ndjson"):
        if "source" in entry:
            key = identity(entry)
            require(key not in queue, "Duplicate reconciliation record")
            queue[key] = entry
    require(Counter(e["reason"] for e in queue.values()) == prior["decisions"], "Queue counts changed")
    leads, points = [], []
    with (out / "candidates.ndjson").open("x", encoding="utf8") as stream:
        for source, (manifest, _, evidence, _) in inputs.items():
            counts = Counter()
            for row in rows(evidence):
                if not (c := row.get("candidate")):
                    continue
                row["source"] = source
                old = queue.pop(identity(row))
                point = Point(c["longitude"], c["latitude"])
                require(row["region"] == old["region"], "Governorate conflict")
                common_region(clips, point, row["region"])
                district = districts.classify(point)
                counts[district["adm2_id"] or "unresolved"] += 1
                row.update(district, release=manifest["release"], sha256=manifest["sha256"],
                           boundary_sha256=manifest["boundary_sha256"], adm2_sha256=info["district_sha256"],
                           decision=old["reason"], place_id=old["place_id"])
                emit(stream, row)
                leads.append(row)
                points.append(point)
            require(counts == info[source], "District counts changed")
    require(not queue and len(leads) == prior["candidates"], "Candidate count mismatch")
    comparison = compare(out, leads, points)
    require(comparison["pairs"] == prior["pairs"], "Pair inventory changed")
    return dict(comparison, decisions=prior["decisions"], district_sha256=info["district_sha256"],
                verified_boundaries=sorted(boundaries))


def materialize(db, source, inputs, report, out):
    manifest, raw, evidence, _ = inputs
    provenance = [source, manifest["release"], manifest["sha256"], report["evidence_sha256"],
                  manifest["boundary_sha256"], manifest["attribution"], ",".join(manifest["license"])]
    provenance_columns = """?::VARCHAR as source, ?::VARCHAR as release_id,
        ?::VARCHAR as sha256, ?::VARCHAR as evidence_sha256, ?::VARCHAR as boundary_sha256,
        ?::VARCHAR as attribution, ?::VARCHAR as license_scope"""
    raw_file = out / f"{source}.raw.parquet"
    norm_file = out / f"{source}.normalized.parquet"
    db.execute(f"""COPY (SELECT {provenance_columns}, ordinality AS line, json AS payload
        FROM read_ndjson_objects(?) WITH ORDINALITY)
        TO ? (FORMAT PARQUET, COMPRESSION ZSTD, ROW_GROUP_SIZE 16384)""",
               [*provenance, str(raw), str(raw_file)])
    # Explicit types avoid numeric coercion of IDs and inference from sparse tags.
    db.execute(f"""COPY (SELECT {provenance_columns}, r.*, l.decision, l.place_id, l.adm2_id,
          l.adm2_name, l.adm2_status, l.duplicate_review, l.adm2_sha256
        FROM read_ndjson(?, columns={{
            'line':'BIGINT','id':'VARCHAR','type':'VARCHAR','region':'VARCHAR',
            'status':'VARCHAR','reason':'VARCHAR','name':'VARCHAR','name_ar':'VARCHAR',
            'name_en':'VARCHAR','normalized_name':'VARCHAR','name_issue':'VARCHAR',
            'fallback_name':'BOOLEAN','latitude':'DOUBLE','longitude':'DOUBLE','coordinates':'BOOLEAN',
            'category':'VARCHAR','detail':'VARCHAR','token':'VARCHAR','brand':'VARCHAR',
            'brand_wikidata':'VARCHAR','confidence':'DOUBLE','operating_status':'VARCHAR',
            'address':'VARCHAR','locality':'VARCHAR'}}) r
        LEFT JOIN read_ndjson(?, columns={{
            'source':'VARCHAR','line':'BIGINT','decision':'VARCHAR','place_id':'VARCHAR',
            'adm2_id':'VARCHAR','adm2_name':'VARCHAR','adm2_status':'VARCHAR',
            'duplicate_review':'VARCHAR[]','adm2_sha256':'VARCHAR'}}) l
        ON l.source=? AND l.line=r.line)
        TO ? (FORMAT PARQUET, COMPRESSION ZSTD, ROW_GROUP_SIZE 16384)""",
               [*provenance, str(out / f"{source}.diagnostics.ndjson"), str(out / "leads.ndjson"),
                source, str(norm_file)])
    db.execute("CREATE OR REPLACE TEMP TABLE diagnostics AS SELECT * FROM read_parquet(?)", [str(norm_file)])
    for field, key in (("reason", "reasons"), ("region", "raw"), ("status", "totals")):
        observed = dict(db.execute(f"SELECT {field}, count(*) FROM diagnostics GROUP BY 1").fetchall())
        require(observed == report[key], f"{source} {field} counts changed")
    size = db.execute("SELECT count(*) FROM read_parquet(?)", [str(raw_file)]).fetchone()[0]
    ids, errors = db.execute("""SELECT count(distinct (type,id)),
      count(*) FILTER (WHERE (decision IS NOT NULL) <> (reason='pending_area_and_identity'))
      FROM diagnostics""").fetchone()
    require(ids == size == sum(manifest["records"].values()) and not errors, "Row integrity mismatch")
    require(digest(raw) == manifest["sha256"] and digest(evidence) == report["evidence_sha256"],
            "Inputs changed during processing")
    return {"records": size, "manifest": {k: manifest[k] for k in
            ("source", "sha256", "release", "fetched_at", "url", "license", "attribution", "boundary_sha256")},
            "evidence_sha256": report["evidence_sha256"]}


def summarize(db, out, baseline):
    db.execute("CREATE TEMP TABLE candidates AS SELECT * FROM read_parquet(?) WHERE decision IS NOT NULL",
               [str(out / "*.normalized.parquet")])
    coverage_tables(db, out, baseline)


def coverage_tables(db, out, baseline):
    for dim in ("region", "adm2_id, adm2_name", "category", "brand", "region, adm2_id, category, brand"):
        # Parquet preserves non-Latin labels without CSV formula interpretation.
        label = dim.replace(", ", "-")
        db.execute(f"""COPY (SELECT source, {dim}, decision, adm2_status,
          len(duplicate_review)>0 AS paired, count(*) AS observations
          FROM candidates GROUP BY ALL ORDER BY ALL) TO ? (FORMAT PARQUET, COMPRESSION ZSTD)""",
                   [str(out / f"counts-{label}.parquet")])
    if baseline:
        metadata = read_json(baseline)
        full = metadata["full"]
        archive = checked(baseline.parent / Path(full["url"]).name, full["sha256"])
        stats = defaultdict(Counter)
        seen = set()
        with gzip.open(archive, "rt", encoding="utf8") as stream:
            header = json.loads(next(stream))
            require(all(metadata[k] == header[k] for k in ("revision", "generation")), "Wrong baseline")
            for line in stream:
                row = json.loads(line)
                if row["kind"] == "place":
                    place = row["record"]
                    require(place["id"] not in seen, "Duplicated baseline identity")
                    seen.add(place["id"])
                    for k in ("category_id", "brand_name", "area", "area_id", "governorate_id"):
                        stats[k][place[k] or "(none)"] += 1
        require(len(seen) == full["place_count"], "Baseline size mismatch")
        atomic_json(out / "baseline.json", dict(revision=header["revision"], sha256=full["sha256"],
                    counts=stats, places=len(seen)))


def analyze(out, inputs, reports, start, geo, baseline, memory_mb=640):
    results = {}
    with duckdb.connect(config={"memory_limit": f"{memory_mb}MB", "threads": "2",
                                "temp_directory": str(out / "scratch")}) as db:
        for source, entry in inputs.items():
            before = time.perf_counter()
            helper(source, entry[1], entry[2], out)
            results[source] = materialize(db, source, entry, reports[source], out)
            results[source]["seconds"] = round(time.perf_counter() - before, 3)
            print(source, "diagnostics complete", flush=True)
        summarize(db, out, baseline)
    atomic_json(out / "complete.json", dict(providers=results, geography=geo,
                elapsed_seconds=round(time.perf_counter() - start, 3),
                outputs={p.name: dict(sha256=digest(p), bytes=p.stat().st_size)
                         for p in out.iterdir() if p.is_file()}))


def reuse_normalized(db, out, inputs, geo, osm_cache, overture_cache):
    # Recompute all spatial decisions against this audit, including unchanged providers.
    # Only the source diagnostics can be reused. Prior match decisions can be stale.
    files = []
    for source, folder in (("osm", osm_cache), ("overture", overture_cache)):
        name = source + ".normalized.parquet"
        marker = read_json(folder / "complete.json")
        expected = marker["files"][name] if "files" in marker else marker["outputs"][name]["sha256"]
        file = checked(folder / name, expected)
        manifest = inputs[source][0]
        result = db.execute("""SELECT count(*), count(distinct line),
            count(*) FILTER (WHERE source IS DISTINCT FROM ? OR sha256 IS DISTINCT FROM ?)
            FROM read_parquet(?)""", [source, manifest["sha256"], str(file)]).fetchone()
        require(result == (sum(manifest["records"].values()),)*2 + (0,), "Stale normalized release")
        files.append(str(file))
    db.execute("""CREATE TEMP TABLE candidates AS
        SELECT r.source,r.region,r.category,r.brand,l.decision,l.adm2_id,l.adm2_name,l.adm2_status,l.duplicate_review
        FROM read_parquet(?,union_by_name=true) r
        JOIN read_ndjson(?,columns={'source':'VARCHAR','line':'BIGINT','region':'VARCHAR','id':'VARCHAR',
          'decision':'VARCHAR','adm2_id':'VARCHAR','adm2_name':'VARCHAR','adm2_status':'VARCHAR',
          'duplicate_review':'VARCHAR[]'}) l USING(source,line,region,id)
        WHERE r.reason='pending_area_and_identity'""", [files, str(out / "leads.ndjson")])
    counts = dict(db.execute("SELECT decision,count(*) FROM candidates GROUP BY decision").fetchall())
    require(counts == geo["decisions"], "Inconsistent candidate coverage")
    coverage_tables(db, out, None)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ("audit", "osm", "overture"):
        parser.add_argument(key, type=Path)
    parser.add_argument("--cache", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--baseline", type=Path, help="Local full snapshot manifest for separate baseline counts")
    parser.add_argument("--memory-mb", type=int, default=640)
    parser.add_argument("--reuse-normalized", nargs=2, type=Path, metavar=("OSM_CACHE","OVERTURE_CACHE"))
    args = parser.parse_args()
    require(not (args.reuse_normalized and args.baseline), "Coverage reuse does not rebuild the baseline")
    require(128 <= args.memory_mb <= 8192, "Unsupported resource budget")
    out, audit, cache = args.output.resolve(), args.audit.resolve(), args.cache.resolve()
    require(out.is_relative_to((ROOT / ".places-data").resolve()), "Keep evidence in .places-data")
    start = time.perf_counter()
    reports = {r["source"]: r for r in read_json(audit / "report.json")}
    inputs = {s: verify(s, getattr(args, s).resolve(), reports[s], audit) for s in ("osm", "overture")}
    out.mkdir(parents=True, exist_ok=False)
    geo = geography(inputs, audit, cache, out)
    geo["seconds"] = round(time.perf_counter() - start, 3)
    print(json.dumps(geo), flush=True)
    atomic_json(out / "geography.json", geo)
    if args.reuse_normalized:
        with duckdb.connect(config={"memory_limit": f"{args.memory_mb}MB", "threads": "2",
                                    "temp_directory": str(out / "scratch")}) as db:
            reuse_normalized(db, out, inputs, geo, *args.reuse_normalized)
        atomic_json(out / "coverage.json", dict(geography=geo, seconds=round(time.perf_counter()-start, 3),
                    files={p.name:digest(p) for p in out.glob("*.parquet")}))
        return
    analyze(out, inputs, reports, start, geo, args.baseline, args.memory_mb)


if __name__ == "__main__":
    main()
