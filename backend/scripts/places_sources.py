"""Stream official, boundary-clipped observations into the V2 places importer."""
import argparse
from collections import Counter
from datetime import datetime, timezone
import gc
import hashlib
import json
import math
import os
from pathlib import Path
import re
import sys
import tempfile
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request

import osmium
from shapely.geometry import Point, Polygon, shape
from shapely.strtree import STRtree

ROOT = Path(__file__).resolve().parent.parent
CACHE = Path(os.environ.get("PLACES_DATA_DIR", ROOT / ".places-data"))
REGISTRY_PATH = ROOT / "src/config/egypt-governorates.json"
REGISTRY = json.loads(REGISTRY_PATH.read_text(encoding="utf-8"))
COUNTRY = REGISTRY["country"]
GOVERNORATES = {row["code"]: row for row in REGISTRY["governorates"]}
RELATIONS = {row["osmRelationId"]: code for code, row in GOVERNORATES.items()}
VERSION = 3
PRODUCER_VERSION = "3.0.0"
OSM_URL = "https://download.geofabrik.de/africa/egypt-latest.osm.pbf"
OVERTURE_CATALOG_URL = "https://stac.overturemaps.org/catalog.json"
OVERTURE_ROOT = "s3://overturemaps-us-west-2/release/"
OVERTURE_HTTPS_ROOT = "https://overturemaps-us-west-2.s3.us-west-2.amazonaws.com/release/"
SOURCES = {
    "osm": {
        "dataset": "OpenStreetMap contributors via Geofabrik Egypt",
        "license": ["ODbL-1.0"],
        "attribution": "© OpenStreetMap contributors",
        "upstream_scope": "egypt",
    },
    "overture": {
        "dataset": "Overture Maps Foundation Places",
        "license": ["Apache-2.0", "CC0-1.0", "CDLA-Permissive-2.0"],
        "attribution": "Overture Maps Foundation; see each observation's upstream sources",
        "upstream_scope": "global",
    },
}


def normalized_alias(value):
    decomposed = unicodedata.normalize("NFKD", value.casefold())
    marks_removed = "".join(c for c in decomposed if c != "\u0640" and not unicodedata.category(c).startswith("M"))
    marks_removed = marks_removed.translate(str.maketrans("أإآٱى", "ااااي"))
    return re.sub(r"[\W_]+", " ", marks_removed, flags=re.UNICODE).strip()


def resolve_scope(args):
    if args.all_governorates:
        return sorted(GOVERNORATES)
    requested = args.governorates if args.governorates is not None else args.city
    if requested is None or args.city == "all":
        return sorted(REGISTRY["defaultGovernorates"])
    aliases = {}
    for code, row in GOVERNORATES.items():
        names = [row["nameEn"], *row["aliases"]]
        for alias in [code, row["slug"], *names, *(name + " Governorate" for name in names),
                      row["nameAr"], "محافظة " + row["nameAr"]]:
            aliases[normalized_alias(alias)] = code
    resolved = set()
    for token in requested.split(","):
        code = aliases.get(normalized_alias(token))
        if code is None:
            raise ValueError(f"Unknown governorate: {token.strip() or '(empty)'}")
        resolved.add(code)
    return sorted(resolved)


def utc_now():
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def digest(path, algorithm="sha256"):
    with Path(path).open("rb") as data:
        return hashlib.file_digest(data, algorithm).hexdigest()


def read_json(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))


def atomic_json(path, payload):
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent,
                                     prefix=path.name + "-", suffix=".part", delete=False) as output:
        partial = Path(output.name)
        try:
            json.dump(payload, output, ensure_ascii=False, separators=(",", ":"), allow_nan=False)
        except BaseException:
            output.close()
            partial.unlink(missing_ok=True)
            raise
    try:
        os.replace(partial, path)
    finally:
        partial.unlink(missing_ok=True)


def remote(url, dest):
    """Refresh a release atomically. Resume only with an unchanged strong ETag."""
    meta = dest.with_suffix(dest.suffix + ".http.json")
    partial = dest.with_suffix(dest.suffix + ".part")
    checkpoint = dest.with_suffix(dest.suffix + ".resume.json")
    headers = {"User-Agent": "Yalla5roga-Places/3.0 (official open data importer)", "Accept-Encoding":"identity"}
    if dest.exists() and meta.exists():
        old = read_json(meta)
        if old.get("url") == url and old.get("sha256") == digest(dest):
            if old.get("etag"):
                headers["If-None-Match"] = old["etag"]
            if old.get("modified"):
                headers["If-Modified-Since"] = old["modified"]
    for attempt in range(4):
        state = read_json(checkpoint) if checkpoint.exists() else {}
        offset = partial.stat().st_size if partial.exists() else 0
        resume = (offset and state.get("url")==url and state.get("etag")
                  and offset < state.get("size",0))
        request = dict(headers)
        if resume:
            request.pop("If-None-Match", None)
            request.pop("If-Modified-Since", None)
            request.update({"Range":f"bytes={offset}-","If-Range":state["etag"]})
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=request), timeout=120) as response:
                etag = response.headers.get("ETag")
                length = response.headers.get("Content-Length")
                size = int(length) if length is not None else None
                if response.status == 206:
                    match = re.fullmatch(r"bytes (\d+)-(\d+)/(\d+)", response.headers.get("Content-Range",""))
                    if not (resume and etag==state["etag"] and match and
                            tuple(map(int,match.groups()))==(offset,state["size"]-1,state["size"])):
                        checkpoint.unlink(missing_ok=True)
                        raise OSError("Unverified partial response")
                    size = state["size"]
                    mode = "ab"
                elif response.status == 200:
                    checkpoint.unlink(missing_ok=True)
                    mode = "wb"
                else:
                    raise OSError("Unexpected download response")
                with partial.open(mode) as out:
                    if size and etag and etag.startswith('"') and etag.endswith('"'):
                        atomic_json(checkpoint,dict(url=url,etag=etag,size=size))
                    while chunk := response.read(1024*1024):
                        out.write(chunk)
                if not partial.stat().st_size or size is not None and partial.stat().st_size != size:
                    raise OSError("Incomplete download")
                sha = digest(partial)
                os.replace(partial,dest)
                checkpoint.unlink(missing_ok=True)
                atomic_json(meta,dict(url=url,etag=etag,modified=response.headers.get("Last-Modified"),sha256=sha))
                return
        except urllib.error.HTTPError as error:
            if error.code == 304 and dest.exists() and not resume and ("If-None-Match" in request or "If-Modified-Since" in request):
                return
            if error.code == 416:
                checkpoint.unlink(missing_ok=True)
            if attempt == 3 or error.code not in {408,416,425,429,500,502,503,504}:
                raise
        except (OSError, TimeoutError):
            if attempt == 3:
                raise
        time.sleep(2**attempt)


def osm_snapshot(pbf, publisher_checksum):
    checksum = publisher_checksum.read_text(encoding="ascii").split()
    if not checksum or not re.fullmatch(r"[0-9a-fA-F]{32}", checksum[0]) or digest(pbf, "md5") != checksum[0].lower():
        raise ValueError("Geofabrik publisher checksum mismatch; retry with a stable release")
    fingerprint = digest(pbf)
    reader = osmium.io.Reader(str(pbf))
    try:
        header = reader.header()
        timestamp = header.get("osmosis_replication_timestamp")
        sequence = header.get("osmosis_replication_sequence_number")
        base_url = header.get("osmosis_replication_base_url")
    finally:
        reader.close()
    try:
        snapshot = datetime.fromisoformat(timestamp.replace("Z", "+00:00"))
        if snapshot.tzinfo is None:
            raise ValueError("Timezone missing")
    except (AttributeError, ValueError) as error:
        raise ValueError("Missing or invalid Geofabrik snapshot timestamp in the PBF header") from error
    return {
        "upstream_sha256": fingerprint,
        "snapshot_at": snapshot.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "replication_sequence": int(sequence) if sequence and sequence.isdecimal() else None,
        "replication_base_url": base_url or None,
    }


def polygon_from_geometry(raw, label):
    try:
        polygon = shape(raw)
        if polygon.geom_type not in {"Polygon", "MultiPolygon"} or polygon.is_empty or not polygon.is_valid:
            raise ValueError("non-polygonal, empty, or invalid geometry")
        west, south, east, north = polygon.bounds
        if polygon.has_z or not (-180 <= west < east <= 180 and -90 <= south < north <= 90):
            raise ValueError("geometry is outside the WGS84 coordinate range")
        return polygon
    except (AttributeError, KeyError, TypeError, ValueError) as error:
        raise ValueError(f"Invalid administrative boundary {label}: {error}") from error


class GovernorateClipper:
    def __init__(self, features, scope):
        self.scope = set(scope)
        self.polygons = {}
        for feature in features:
            code = feature["properties"]["region"]
            if code in self.polygons:
                raise ValueError(f"Duplicate governorate boundary: {code}")
            self.polygons[code] = polygon_from_geometry(feature["geometry"], code)
        if missing := self.scope.difference(self.polygons):
            raise ValueError("Missing verified governorate boundaries: " + ", ".join(sorted(missing)))
        self.regions = list(self.polygons)
        self.tree = STRtree(list(self.polygons.values()))

    def covering(self, geometry):
        return [self.regions[index] for index in self.tree.query(geometry, predicate="covered_by")]

    def classify(self, lon, lat):
        if (not isinstance(lon, (float, int)) or not isinstance(lat, (float, int))
                or not math.isfinite(lon) or not math.isfinite(lat) or not -180 <= lon <= 180 or not -90 <= lat <= 90):
            return None, "invalid_coordinates"
        matches = self.covering(Point(lon, lat))
        if not matches:
            return None, "missing_governorate"
        if not self.scope.intersection(matches):
            return None, "outside_scope"
        if len(matches) > 1:
            return None, "ambiguous_governorate"
        return matches[0], None


def run_osmium(handler, pbf, scratch_root, filters=()):
    # Each run owns its disk-backed node index. Windows may retain a mapping until
    # the process exits. Attempt one cleanup rather than retrying a mapped file.
    scratch = Path(tempfile.mkdtemp(prefix="osm-nodes-", dir=scratch_root))
    index = scratch / "nodes.idx"
    try:
        handler.apply_file(str(pbf), locations=True, idx=f"sparse_file_array,{index}",
                           filters=list(filters))
    finally:
        gc.collect()
        try:
            index.unlink(missing_ok=True)
            scratch.rmdir()
        except PermissionError:
            print(f"Temporary Osmium node index will be releasable after this process exits: {index}",
                  file=sys.stderr, flush=True)


def scope_key(scope):
    return hashlib.sha256(",".join(sorted(scope)).encode()).hexdigest()[:12]


def collect_boundaries(pbf, snapshot, cache):
    fingerprint = snapshot["upstream_sha256"]
    registry_hash = digest(REGISTRY_PATH)
    master = cache / f"boundaries-v{VERSION}-{fingerprint[:16]}-{registry_hash[:8]}-inventory.geojson"
    if master.exists():
        prior = read_json(master)
        if prior.get("extract_sha256") != fingerprint or prior.get("registry_sha256") != registry_hash:
            raise ValueError("Cached boundary inventory fingerprint mismatch")
        return prior

    features = {}
    issues = {}
    area_candidates = {}
    factory = osmium.geom.GeoJSONFactory()
    locality_tags = {"city", "town", "village", "suburb", "quarter", "neighbourhood", "hamlet", "locality"}

    def candidate(tags):
        return ((tags.get("boundary") == "administrative" and tags.get("admin_level") in {"5", "6", "7", "8", "9", "10"})
                or tags.get("place") in locality_tags) and any(tags.get(key) for key in ("name", "name:en", "name:ar"))

    class BoundaryReader(osmium.SimpleHandler):
        def observe_area(self, obj, kind, external_id):
            tags = obj.tags
            if not candidate(tags):
                return
            key = (kind, external_id)
            if key not in area_candidates:
                area_candidates[key] = {
                    "object_type": kind, "external_id": external_id, "version": obj.version,
                    "name": tags.get("name"), "name_en": tags.get("name:en"), "name_ar": tags.get("name:ar"),
                    "place": tags.get("place"), "admin_level": tags.get("admin_level"),
                    "geometry": None, "reason": "missing_area_boundary",
                }

        def node(self, node):
            if node.tags.get("place") in locality_tags and node.location.valid() and candidate(node.tags):
                self.observe_area(node, "node", node.id)
                area_candidates[("node", node.id)]["coordinates"] = [node.lon, node.lat]

        def relation(self, relation):
            if relation.id not in RELATIONS:
                self.observe_area(relation, "relation", relation.id)

        def area(self, area):
            kind = "way" if area.from_way() else "relation"
            external_id = area.orig_id()
            code = RELATIONS.get(external_id) if kind == "relation" else None
            if not code and not candidate(area.tags):
                return
            if code and (area.tags.get("boundary") != "administrative" or area.tags.get("admin_level") != "4"
                         or area.tags.get("ISO3166-2", code) != code):
                issues[code] = "governorate_identity_or_admin_level_changed"
                return
            try:
                geometry = json.loads(factory.create_multipolygon(area))
                polygon_from_geometry(geometry, code or f"{kind}/{external_id}")
            except (RuntimeError, ValueError):
                if code:
                    issues[code] = "invalid_governorate_boundary"
                else:
                    self.observe_area(area, kind, external_id)
                    area_candidates[(kind, external_id)]["reason"] = "invalid_area_geometry"
                return
            if code:
                if code in features:
                    raise ValueError(f"Duplicate administrative relation for {code}")
                features[code] = {"type": "Feature", "properties": {"region": code, "osm_relation_id": external_id,
                                  "osm_version": area.version}, "geometry": geometry}
            else:
                self.observe_area(area, kind, external_id)
                area_candidates[(kind, external_id)].update(geometry=geometry, reason=None)

    run_osmium(BoundaryReader(), pbf, cache)
    for code in GOVERNORATES.keys() - features.keys():
        issues.setdefault(code, "governorate_boundary_not_assembled")
    boundary = {
        "type": "FeatureCollection", "country": COUNTRY, "source": "osm", "extract_sha256": fingerprint,
        "registry_sha256": registry_hash, "snapshot_at": snapshot["snapshot_at"],
        "license": SOURCES["osm"]["license"], "attribution": SOURCES["osm"]["attribution"],
        "features": [features[code] for code in sorted(features)], "issues": issues,
        "area_candidates": [area_candidates[key] for key in sorted(area_candidates)],
    }
    atomic_json(master, boundary)
    return boundary


def prepare_boundaries(pbf, snapshot, scope, cache):
    inventory = collect_boundaries(pbf, snapshot, cache)
    selected = set(scope)
    expected = {feature["properties"]["region"] for feature in inventory["features"]}
    if absent := selected - expected:
        details = {code: inventory["issues"].get(code) for code in sorted(absent)}
        raise ValueError(f"Missing verified governorate boundaries: {json.dumps(details)}")
    clipper = GovernorateClipper(inventory["features"], scope)
    stem = f"boundaries-v{VERSION}-{snapshot['upstream_sha256'][:16]}-{inventory['registry_sha256'][:8]}-{scope_key(scope)}"
    path = cache / (stem + ".geojson")
    data = {key: value for key, value in inventory.items() if key not in {"features", "area_candidates"}}
    data.update(
        governorates=sorted(scope),
        features=[feature for feature in inventory["features"] if feature["properties"]["region"] in selected],
    )
    atomic_json(path, data)
    return path, clipper, inventory, stem


def geographic_report(data, clipper, path):
    scope = clipper.scope
    overlaps = []
    codes = sorted(clipper.polygons)
    for left_index, left in enumerate(codes):
        for right in codes[left_index + 1:]:
            if scope.isdisjoint((left, right)):
                continue
            if clipper.polygons[left].intersection(clipper.polygons[right]).area > 0:
                overlaps.append([left, right])
    areas = []
    counts = {code: Counter() for code in sorted(scope)}
    unresolved = []
    area_polygons = {code: [] for code in sorted(scope)}
    for file_record in data["area_candidates"]:
        row = dict(file_record)
        geometry = None
        if row["geometry"]:
            geometry = shape(row["geometry"])
            matched = clipper.covering(geometry)
            if not matched:
                matched = [clipper.regions[index] for index in clipper.tree.query(geometry, predicate="intersects")]
                row["reason"] = "parent_governorate_does_not_cover_area"
        elif coordinates := row.get("coordinates"):
            matched = clipper.covering(Point(*coordinates))
        else:
            unresolved.append(row)
            continue
        if not matched:
            row["reason"] = row["reason"] or "missing_governorate"
            unresolved.append(row)
            continue
        if scope.isdisjoint(matched):
            continue
        row["governorates"] = sorted(matched)
        if len(matched) != 1 and not row["reason"]:
            row["reason"] = "ambiguous_governorate"
        for code in scope.intersection(matched):
            counts[code][row["reason"] or "geometry_and_parent_verified"] += 1
            if not row["reason"]:
                area_polygons[code].append((f"{row['object_type']}/{row['external_id']}", geometry))
        areas.append(row)

    area_relationships = []
    for code, ranked in area_polygons.items():
        polygons = [polygon for _, polygon in ranked]
        tree = STRtree(polygons)
        for i, (left, polygon) in enumerate(ranked):
            for j in sorted(tree.query(polygon, predicate="intersects")):
                if j <= i or polygon.touches(polygons[j]):
                    continue
                right, other = ranked[j]
                if polygon.equals(other):
                    relation = "duplicate"
                elif polygon.covers(other) or other.covers(polygon):
                    relation = "nested"
                else:
                    relation = "overlap"
                area_relationships.append({"governorate": code, "left": left, "right": right, "relation": relation})
    report = {
        "country": COUNTRY, "governorates": sorted(scope), "boundary_version": data["extract_sha256"],
        "overlapping_governorates": overlaps, "governorate_issues": data["issues"],
        "area_counts": counts, "unscoped_area_issues": Counter(row["reason"] for row in unresolved),
        "unscoped_areas": unresolved, "area_boundary_relationships": area_relationships,
        "areas": areas,
    }
    encoded = json.dumps(report, ensure_ascii=False, separators=(",", ":"), allow_nan=False).encode("utf-8")
    fingerprint = hashlib.sha256(encoded).hexdigest()[:16]
    archive = path.with_name(f"{path.stem.removesuffix('.geography')}-{fingerprint}.geography.json")
    if not archive.exists():
        atomic_json(archive, report)
    return archive


def source_url(source, release):
    if source == "osm":
        return OSM_URL
    return f"{OVERTURE_HTTPS_ROOT}{release}/theme=places/type=place/"


class ArtifactWriter:
    def __init__(self, cache, source, scope):
        self.cache = cache
        self.source = source
        self.scope = sorted(scope)
        self.counts = dict.fromkeys(self.scope, 0)
        self.name = f"{source}-v{VERSION}-{scope_key(scope)}"

    def __enter__(self):
        self.file = tempfile.NamedTemporaryFile(dir=self.cache, prefix=self.name + "-", suffix=".part",
                                                mode="w", encoding="utf-8", newline="\n", delete=False)
        return self

    def __exit__(self, *_):
        self.file.close()
        Path(self.file.name).unlink(missing_ok=True)

    def emit(self, region, record):
        self.counts[region] += 1
        json.dump({"region": region, "record": record}, self.file, ensure_ascii=False,
                  separators=(",", ":"), allow_nan=False, default=str)
        self.file.write("\n")

    def complete(self, boundary, boundary_version, release, upstream, parameters):
        self.file.close()
        output = Path(self.file.name)
        artifact_hash = digest(output)
        boundary_hash = digest(boundary)
        fingerprint = json.dumps([release, boundary_hash, artifact_hash, upstream, parameters.get("acquisition")],
                                 sort_keys=True, separators=(",", ":"))
        identity = hashlib.sha256(fingerprint.encode()).hexdigest()
        archive = self.cache / f"{self.name}-{identity[:24]}.ndjson"
        archived_manifest = archive.with_suffix(".manifest.json")
        if archive.exists():
            if digest(archive) != artifact_hash:
                raise ValueError("Existing immutable artifact checksum mismatch")
        else:
            os.replace(output, archive)
        generated = utc_now()
        metadata = {
            "source": self.source, "country": COUNTRY, "governorates": self.scope, "release": release,
            "schema_version": VERSION, "format": "ndjson", "producer_version": PRODUCER_VERSION,
            "records": self.counts, "path": str(archive.resolve()), "boundary_path": str(boundary.resolve()),
            "boundary_version": boundary_version, "boundary_sha256": boundary_hash, "sha256": artifact_hash,
            "generated_at": generated, "fetched_at": generated, "complete": True, "url": source_url(self.source, release),
            "extraction_parameters": parameters, **upstream, **SOURCES[self.source],
        }
        if parameters.get("acquisition") == "review_only_missing_primary_keys":
            metadata["complete"] = False
            review = archive.with_suffix(".review.json")
            atomic_json(review, metadata)
            return review.resolve()
        if not archived_manifest.exists():
            atomic_json(archived_manifest, metadata)
        atomic_json(self.cache / f"{self.name}.manifest.json", read_json(archived_manifest))
        return archived_manifest.resolve()


def cached_artifact(cache, source, scope):
    manifest_path = cache / f"{source}-v{VERSION}-{scope_key(scope)}.manifest.json"
    if not manifest_path.exists():
        return None
    manifest = read_json(manifest_path)
    if (manifest.get("schema_version") != VERSION or manifest.get("source") != source
            or manifest.get("country") != COUNTRY or manifest.get("governorates") != sorted(scope)
            or not manifest.get("complete") or set(manifest.get("records", {})) != set(scope)
            or digest(manifest["path"]) != manifest.get("sha256")
            or digest(manifest["boundary_path"]) != manifest.get("boundary_sha256")):
        raise ValueError("Cached artifact scope or checksum mismatch")
    return Path(manifest["path"]).with_suffix(".manifest.json").resolve()


def osm_observations(pbf, callback, report, cache, *, missing_tags_only=False):
    factory = osmium.geom.GeoJSONFactory()
    keys = {"amenity", "shop", "leisure", "tourism", "historic", "sport", "natural",
            "office", "club", "waterway", "man_made", "landuse", "highway"}

    def relevant(tags):
        named = any(tags.get(key) for key in ("name", "name:en", "name:ar"))
        # A provider classification is not required for raw collection. The
        # supplement option replays the previously skipped subset separately.
        return named and (not missing_tags_only or not any(
            key.split(":")[-1] in keys for key in tags))

    class PoiReader(osmium.SimpleHandler):
        def save(self, obj, kind, external_id, lon, lat, tags):
            record = {"type": kind, "id": external_id, "lat": lat, "lon": lon, "tags": tags}
            if obj.version > 0:
                record["version"] = obj.version
            timestamp = obj.timestamp
            if timestamp.year > 1970:
                record["timestamp"] = timestamp.isoformat()
            callback(lon, lat, record)

        def node(self, node):
            report["named_objects_scanned"] += 1
            if not (node.tags.get("name") or node.tags.get("name:en") or node.tags.get("name:ar")):
                return
            tags = dict(node.tags)
            if relevant(tags):
                if node.location.valid():
                    self.save(node, "node", node.id, node.lon, node.lat, tags)
                else:
                    report["invalid_coordinates"] += 1

        def way(self, way):
            report["named_objects_scanned"] += 1
            tags = dict(way.tags)
            if not relevant(tags):
                return
            try:
                line = shape(json.loads(factory.create_linestring(way)))
                if line.is_ring and tags.get("area") != "no" and not any(k in tags for k in ("highway", "waterway")):
                    polygon = Polygon(line.coords)
                    if not polygon.is_valid:
                        raise ValueError("Invalid closed venue way")
                    point = polygon.representative_point()
                else:
                    point = line.interpolate(0.5, normalized=True)
                self.save(way, "way", way.id, point.x, point.y, tags)
            except (RuntimeError, ValueError):
                report["invalid_way_geometry"] += 1

        def relation(self, relation):
            report["named_objects_scanned"] += 1

        def area(self, area):
            if area.from_way():
                return
            tags = dict(area.tags)
            if not relevant(tags):
                return
            try:
                geometry = shape(json.loads(factory.create_multipolygon(area)))
                if not geometry.is_valid:
                    raise ValueError("Invalid venue multipolygon")
                point = geometry.representative_point()
                self.save(area, "relation", area.orig_id(), point.x, point.y, tags)
            except (RuntimeError, ValueError):
                report["invalid_relation_geometry"] += 1

    run_osmium(PoiReader(), pbf, cache, [osmium.filter.KeyFilter("name", "name:en", "name:ar")])


def validate_overture_release(release):
    if not re.fullmatch(r"\d{4}-\d{2}-\d{2}\.\d+", release or ""):
        raise ValueError("Invalid Overture release identifier")
    datetime.strptime(release.split(".")[0], "%Y-%m-%d")
    return release


def overture_release(cache, pinned):
    if pinned:
        return validate_overture_release(pinned)
    path = cache / "overture-catalog.json"
    remote(OVERTURE_CATALOG_URL, path)
    catalog = read_json(path)
    latest = next((link["href"].split("/")[-2] for link in catalog["links"] if link.get("latest")), None)
    if latest and catalog.get("latest") and latest != catalog["latest"]:
        raise ValueError("Conflicting Overture latest release metadata")
    return validate_overture_release(catalog.get("latest") or latest)


def select_overture_index_assets(rows, ids, release, bounds):
    if not ids or len(rows) != len(ids) or {row[0] for row in rows} != set(ids):
        raise ValueError("STAC index does not cover the complete Places item set")
    prefix = source_url("overture", release)
    assets = set()
    selected = []
    for item_id, item_type, href, west, east, south, north in rows:
        filename = href.removeprefix(prefix) if isinstance(href, str) else ""
        if (item_type != "Feature" or not isinstance(href, str) or not href.startswith(prefix)
                or not re.fullmatch(r"[A-Za-z0-9_.-]+\.parquet", filename) or href in assets):
            raise ValueError(f"STAC item {item_id} does not identify a distinct official release asset")
        coordinates = (west, south, east, north)
        if (not all(isinstance(value, (int, float)) and math.isfinite(value) for value in coordinates)
                or not (-180 <= west <= east <= 180 and -90 <= south <= north <= 90)):
            raise ValueError(f"Invalid bounding box on STAC item {item_id}")
        assets.add(href)
        if any(west <= e and east >= w and south <= n and north >= s for w, s, e, n in bounds):
            selected.append(href)
    return sorted(selected)


def overture_data_paths(db, release, bounds, cache, report):
    import duckdb

    root = f"https://stac.overturemaps.org/{release}/"
    # Read and validate one compact, release-wide index plus the Places item
    # inventory, instead of opening remote footers or one STAC JSON per file.
    release_catalog = cache / f"overture-{release}-catalog.json"
    collection_catalog = cache / f"overture-{release}-places.json"
    index_path = cache / f"overture-{release}-collections.parquet"
    try:
        remote(root + "catalog.json", release_catalog)
        catalog = read_json(release_catalog)
        index = [link for link in catalog["links"] if link.get("rel") == "index"]
        expected_index = root + "collections.parquet"
        if (catalog.get("id") != release or len(index) != 1
                or index[0].get("type") != "application/vnd.apache.parquet"
                or urllib.parse.urljoin(root, index[0].get("href", "")) != expected_index):
            raise ValueError("No verified STAC item index advertised for this release")
        remote(root + "places/place/collection.json", collection_catalog)
        collection = read_json(collection_catalog)
        if collection.get("id") != "place":
            raise ValueError("Unexpected STAC Places collection identity")
        item_ids = set()
        for link in collection["links"]:
            if link.get("rel") != "item":
                continue
            item_url = urllib.parse.urljoin(root + "places/place/", link.get("href", ""))
            item = re.fullmatch(re.escape(root) + r"places/place/([0-9]+)/\1\.json", item_url)
            if not item or item[1] in item_ids:
                raise ValueError("Invalid or duplicate STAC Places item link")
            item_ids.add(item[1])
        remote(expected_index, index_path)
        rows = db.execute("""SELECT id,type,assets.aws.href,bbox.xmin,bbox.xmax,bbox.ymin,bbox.ymax
            FROM read_parquet(?) WHERE collection='place'""", [str(index_path)]).fetchall()
        selected = select_overture_index_assets(rows, item_ids, release, bounds)
        report["indexed_place_files"] = len(item_ids)
        report["candidate_place_files"] = len(selected)
        print(f"Official STAC index selected {len(selected)} of {len(item_ids)} Places files", file=sys.stderr, flush=True)
        return selected
    except (AttributeError, KeyError, OSError, TypeError, ValueError, duckdb.Error) as error:
        report["file_selection_fallbacks"] += 1
        print(f"STAC index unavailable or incomplete; using release GeoParquet bbox filtering: {error}",
              file=sys.stderr, flush=True)
        return f"{OVERTURE_ROOT}{release}/theme=places/type=place/*.parquet"


def overture_observations(release, clipper, callback, report, cache):
    import duckdb

    with tempfile.TemporaryDirectory(prefix="overture-duckdb-", dir=cache, ignore_cleanup_errors=True) as scratch:
        with duckdb.connect() as db:
            db.execute("SET memory_limit='512MB'; SET threads=4;")
            db.execute("SET temp_directory=?", [scratch])
            for extension in ("httpfs", "spatial"):
                try:
                    db.load_extension(extension)
                except duckdb.IOException:
                    db.install_extension(extension)
                    db.load_extension(extension)
            db.execute("SET s3_region='us-west-2';")
            # Keep simple predicates for Parquet pushdown even if a group of
            # per-governorate OR predicates cannot be pushed down by the engine.
            bounds = [clipper.polygons[code].bounds for code in sorted(clipper.scope)]
            path = overture_data_paths(db, release, bounds, cache, report)
            if not path:
                return
            bbox = "bbox.xmin >= ? AND bbox.xmax <= ? AND bbox.ymin >= ? AND bbox.ymax <= ?"
            params = [path, min(b[0] for b in bounds), max(b[2] for b in bounds),
                      min(b[1] for b in bounds), max(b[3] for b in bounds)]
            constraints = bbox
            if len(bounds) > 1:
                constraints += " AND (" + " OR ".join(f"({bbox})" for _ in bounds) + ")"
                for west, south, east, north in bounds:
                    params.extend((west, east, south, north))
            cursor = db.execute("""SELECT id,names,brand,basic_category,taxonomy,confidence,addresses,phones,websites,
                socials,sources,operating_status,version,ST_X(geometry) AS longitude,ST_Y(geometry) AS latitude
                FROM read_parquet(?) WHERE """ + constraints, params)
            columns = [column[0] for column in cursor.description]
            while rows := cursor.fetchmany(500):
                report["scanned"] += len(rows)
                for values in rows:
                    row = dict(zip(columns, values))
                    callback(row["longitude"], row["latitude"], row)


class SourceReplay:
    """Reclip an already verified source artifact without expanding its scope."""
    def __init__(self, manifest_path, source, scope, boundary_version):
        manifest = read_json(manifest_path)
        legacy_osm = source == "osm" and "schema_version" not in manifest
        if (manifest.get("source") != source or (not legacy_osm and manifest.get("country") != COUNTRY)
                or manifest.get("complete") is not True):
            raise ValueError(f"Expected a complete Egyptian {source} source manifest")
        self.source = source
        self.release = manifest.get("release")
        if source == "osm":
            verified_release = self.release == boundary_version if legacy_osm else (
                manifest.get("schema_version") == VERSION and manifest.get("snapshot_at") == self.release
                and manifest.get("upstream_sha256") == boundary_version
            )
            if not verified_release or manifest.get("url") != OSM_URL:
                raise ValueError("Cached OSM release or upstream checksum differs from the pinned PBF")
        else:
            validate_overture_release(self.release)
            expected_urls = {source_url("overture", self.release),
                             f"{OVERTURE_ROOT}{self.release}/theme=places/type=place/"}
            if manifest.get("url") not in expected_urls:
                raise ValueError("Cached Overture URL is inconsistent with its release")
        self.counts = manifest.get("records")
        if (not isinstance(self.counts, dict) or set(self.counts) - GOVERNORATES.keys()
                or any(type(count) is not int or count < 0 for count in self.counts.values())
                or set(scope) - self.counts.keys()):
            raise ValueError("Cached source coverage must include every requested governorate")
        self.scope = set(scope)
        def evidence_path(value):
            path = manifest_path.parent / value
            if path.exists():
                return path
            # Older release receipts may contain the original workspace path.
            return manifest_path.parent / Path(value).name

        self.path = evidence_path(manifest["path"])
        boundary_path = evidence_path(manifest["boundary_path"])
        self.checksum = digest(self.path)
        if self.checksum != manifest.get("sha256") or digest(boundary_path) != manifest.get("boundary_sha256"):
            raise ValueError("Cached source artifact checksum mismatch")
        boundary = read_json(boundary_path)
        if (boundary.get("type") != "FeatureCollection" or "crs" in boundary
                or boundary.get("extract_sha256") != boundary_version
                or {feature["properties"]["region"] for feature in boundary["features"]} != set(self.counts)):
            raise ValueError("Cached source coverage uses a different boundary dataset")
        self.old_clipper = GovernorateClipper(boundary["features"], self.counts)

    def stream(self, callback, report):
        observed = dict.fromkeys(self.counts, 0)
        longitude, latitude = ("lon", "lat") if self.source == "osm" else ("longitude", "latitude")
        with self.path.open(encoding="utf-8") as observations:
            for line, text in enumerate(observations, start=1):
                envelope = json.loads(text)
                region = envelope["region"]
                row = envelope["record"]
                lon, lat = row[longitude], row[latitude]
                if (region not in observed or not isinstance(lon, (float, int)) or not isinstance(lat, (float, int))
                        or not math.isfinite(lon) or not math.isfinite(lat)
                        or not self.old_clipper.polygons[region].covers(Point(lon, lat))):
                    raise ValueError(f"Cached source record outside declared governorate at line {line}")
                observed[region] += 1
                report["scanned"] += 1
                if region in self.scope:
                    callback(lon, lat, row)
        if observed != self.counts:
            raise ValueError("Cached source artifact record counts differ from its manifest")
        if digest(self.path) != self.checksum:
            raise ValueError("Cached source input changed during replay")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", choices=tuple(SOURCES))
    scope_args = parser.add_mutually_exclusive_group()
    scope_args.add_argument("--governorate", "--governorates", dest="governorates")
    scope_args.add_argument("--all-governorates", action="store_true")
    scope_args.add_argument("--city", choices=("cairo", "giza", "alexandria", "all"))
    parser.add_argument("--reuse", action="store_true", help="Reuse a checksum-verified completed artifact or cached PBF")
    parser.add_argument("--missing-tags-only", action="store_true", help="Separate OSM review supplement only")
    parser.add_argument("--osm-pbf", type=Path, help="Use a pinned local Geofabrik extract")
    parser.add_argument("--osm-publisher-checksum", type=Path, help="Publisher MD5 file for the pinned Geofabrik extract")
    source_args = parser.add_mutually_exclusive_group()
    source_args.add_argument("--overture-release", help="Pin an official compatible Overture release")
    source_args.add_argument("--input-manifest", type=Path,
                             help="Reclip a reviewed, checksum-verified local artifact from the selected source")
    parser.add_argument("--boundaries-only", action="store_true", help="Write exact-scope GeoJSON and a geographic report")
    args = parser.parse_args()
    if args.missing_tags_only and (args.source != "osm" or args.input_manifest or args.reuse):
        parser.error("Use a dedicated OSM supplement cache with the pinned PBF")
    if not (args.source or args.boundaries_only) or args.source and args.boundaries_only:
        parser.error("Select exactly one of --source and --boundaries-only")
    if bool(args.osm_pbf) != bool(args.osm_publisher_checksum):
        parser.error("--osm-pbf and --osm-publisher-checksum must be provided together")
    if args.overture_release and args.source != "overture":
        parser.error("--overture-release requires --source=overture")
    if args.input_manifest and not args.source:
        parser.error("--input-manifest requires --source")
    try:
        scope = resolve_scope(args)
        if args.overture_release:
            validate_overture_release(args.overture_release)
    except ValueError as error:
        parser.error(str(error))
    CACHE.mkdir(parents=True, exist_ok=True)
    if args.reuse and args.source and not (args.osm_pbf or args.overture_release or args.input_manifest):
        if path := cached_artifact(CACHE, args.source, scope):
            print(path)
            return
    pbf = args.osm_pbf or CACHE / "egypt-latest.osm.pbf"
    checksum_path = args.osm_publisher_checksum or CACHE / "egypt-latest.osm.pbf.md5"
    if not args.osm_pbf and not (args.reuse and pbf.exists() and checksum_path.exists()):
        print("Fetching/checking official Geofabrik Egypt extract", file=sys.stderr, flush=True)
        remote(OSM_URL, pbf)
        remote(OSM_URL + ".md5", checksum_path)
    snapshot = osm_snapshot(pbf, checksum_path)
    print(f"Preparing {len(scope)} requested governorate boundaries from {snapshot['snapshot_at']}",
          file=sys.stderr, flush=True)
    boundary_path, clipper, inventory, stem = prepare_boundaries(pbf, snapshot, scope, CACHE)
    geography = geographic_report(inventory, clipper, CACHE / f"{stem}.geography.json")
    if args.boundaries_only:
        print(f"Geographic coverage report: {geography.resolve()}", file=sys.stderr, flush=True)
        print(boundary_path.resolve())
        return
    report = Counter()
    started = time.monotonic()
    with ArtifactWriter(CACHE, args.source, scope) as writer:
        def emit_if_in_scope(lon, lat, record):
            region, reason = clipper.classify(lon, lat)
            if region:
                writer.emit(region, record)
            else:
                report[reason] += 1

        replay = SourceReplay(args.input_manifest, args.source, scope, snapshot["upstream_sha256"]) if args.input_manifest else None
        input_evidence = {"input_artifact_sha256": replay.checksum} if replay else {}
        if args.source == "osm":
            release = snapshot["snapshot_at"]
            upstream = snapshot
            if replay:
                if replay.release not in {release, snapshot["upstream_sha256"]}:
                    raise ValueError("Cached OSM release does not match the pinned snapshot timestamp")
                acquisition = "checksum_pinned_osm_artifact_reclip"
                replay.stream(emit_if_in_scope, report)
            else:
                acquisition = "official_geofabrik_pbf"
                if args.missing_tags_only:
                    acquisition = "review_only_missing_primary_keys"
                osm_observations(pbf, emit_if_in_scope, report, CACHE, missing_tags_only=args.missing_tags_only)
        else:
            upstream = {"upstream_catalog_url": OVERTURE_CATALOG_URL}
            if replay:
                acquisition = "checksum_pinned_overture_artifact_reclip"
                release = replay.release
                upstream["upstream_sha256"] = replay.checksum
                replay.stream(emit_if_in_scope, report)
            else:
                acquisition = "official_overture_geoparquet"
                release = overture_release(CACHE, args.overture_release)
                print(f"Querying official Overture release {release}", file=sys.stderr, flush=True)
                overture_observations(release, clipper, emit_if_in_scope, report, CACHE)
            upstream["release_date"] = release.split(".")[0]
        path = writer.complete(boundary_path, snapshot["upstream_sha256"], release, {**upstream, **input_evidence}, {
            "clip": "unique_covers_wgs84",
            "scope": sorted(scope),
            "acquisition": acquisition,
            "source_counts": dict(report),
            "extract_duration_seconds": round(time.monotonic() - started, 3),
            "outside_scope_and_invalid_records_published": 0,
            "geographic_report": str(geography.resolve()),
            "geographic_report_sha256": digest(geography),
        })
    print(path, flush=True)


if __name__ == "__main__":
    main()
