"""Build and operate immutable Egypt routing graph releases in Docker."""

from contextlib import contextmanager
from datetime import datetime, timezone
import fcntl
import hashlib
import json
import math
import os
from pathlib import Path
import re
import resource
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory
import time
from urllib.error import URLError
from urllib.request import Request, urlopen


GRAPH_ROOT = Path("/graphs")
RELEASES = GRAPH_ROOT / "releases"
STATE = GRAPH_ROOT / "active.json"
VERSION = "3.9.3"
SOURCE = "https://download.geofabrik.de/africa/egypt-latest.osm.pbf"
LOCAL_URL = "http://127.0.0.1:8002"
CAIRO = {"lat": 30.0444, "lon": 31.2357}
GIZA = {"lat": 30.0259, "lon": 31.2156}
ALEXANDRIA = {"lat": 31.2001, "lon": 29.9187}
CAIRO_NEARBY = {"lat": 30.0432, "lon": 31.2385}


def read_json(path):
    return json.loads(path.read_text())


def write_json(path, data):
    path.write_text(json.dumps(data, indent=2) + "\n")


def state():
    return read_json(STATE) if STATE.exists() else {"active": None, "previous": None}


@contextmanager
def graph_lock():
    with (GRAPH_ROOT / ".graph.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        yield


def releases_path(release_id):
    if not release_id or not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9._-]{0,80}", release_id):
        raise ValueError("Specify a valid graph release ID")
    return RELEASES / release_id


def verified_release(release_id):
    release = releases_path(release_id)
    manifest = read_json(release / "manifest.json")
    if manifest["release"] != release_id or manifest["valhalla_version"] != VERSION:
        raise ValueError("Graph manifest does not match the release ID and engine version")
    for artifact in ("tiles.tar", "admin.sqlite", "timezones.sqlite"):
        size = manifest["artifacts_bytes"][artifact]
        if size <= 0 or (release / artifact).stat().st_size != size:
            raise ValueError(f"Missing or incomplete graph artifact: {artifact}")
    return release, manifest


def config_file(work, artifacts, *, building=False, local=False, exploration=False, quiet=False):
    config = json.loads(subprocess.check_output(["valhalla_build_config"]))
    config["mjolnir"].update(
        tile_dir=str(work / "tiles"),
        tile_extract=str(artifacts / "tiles.tar"),
        admin=str(artifacts / "admin.sqlite"),
        timezone=str(artifacts / "timezones.sqlite"),
        concurrency=2,
        max_cache_size=128 * 1024 * 1024,
    )
    config["mjolnir"].pop("traffic_extract", None)
    config["loki"]["actions"] = ["status", "route", "sources_to_targets", "expansion", "isochrone"]
    config["service_limits"]["status"]["allow_verbose"] = True
    for profile in ("auto", "motorcycle", "pedestrian", "bicycle", "motor_scooter", "taxi"):
        limits = config["service_limits"][profile]
        # The full Egypt extract fits inside these straight-line service guards.
        limits["max_distance"] = 2_000_000
        limits["max_matrix_distance"] = 2_000_000
        limits["max_matrix_location_pairs"] = 2500
    if not building:
        # Do not keep expensive abandoned matrix searches running well beyond
        # the 15-second matrix budget. Keep the device default unchanged.
        seconds = int(os.environ.get("YALLA_VALHALLA_HTTP_SECONDS", "20"))
        if not 1 <= seconds <= 20:
            raise ValueError("Invalid Valhalla HTTP timeout")
        config["httpd"]["service"]["timeout_seconds"] = seconds
        if local:
            config["httpd"]["service"]["listen"] = "tcp://127.0.0.1:8002"
        if not local or quiet:
            # Requests contain private coordinates. Keep the release ID in service logs.
            config["logging"]["type"] = ""
    if exploration:
        config["loki"]["actions"] = ["status", "expansion"]
        config["service_limits"]["isochrone"].update(
            max_locations=1, max_contours=1, max_time_contour=1, max_distance_contour=0,
        )
        config["service_limits"].update(max_radius=100, max_reachability=0)
        config["httpd"]["service"]["timeout_seconds"] = 3
    config_path = work / "valhalla.json"
    write_json(config_path, config)
    return str(config_path)


def request(action, payload=None, max_bytes=4_194_304):
    body = json.dumps(payload).encode() if payload is not None else None
    req = Request(f"{LOCAL_URL}/{action}", data=body, headers={"Content-Type": "application/json"})
    with urlopen(req, timeout=25 if payload is not None else 3) as response:
        raw = response.read(max_bytes + 1)
    if len(raw) > max_bytes:
        raise ValueError(f"{action} response exceeded the probe byte limit")
    return json.loads(raw)


def version_matches(version):
    return isinstance(version, str) and re.fullmatch(rf"{re.escape(VERSION)}(?:[-+].+)?", version)


def healthy():
    status = request("status", max_bytes=65536)
    if not version_matches(status.get("version")) or not status.get("tileset_last_modified", 0) > 0:
        raise ValueError("Valhalla status has no pinned version or graph timestamp")
    return status


def positive(*values):
    return all(isinstance(value, (float, int)) and math.isfinite(value) and value > 0 for value in values)


def smoke():
    status = healthy()
    detailed = request("status", {"verbose": True})
    if not all(detailed.get(field) is True for field in ("has_tiles", "has_admins", "has_timezones")):
        raise ValueError("No usable graph, administrative data, or time zones reported")
    routes = []
    for mode, origin in [(mode, CAIRO) for mode in ("auto", "motorcycle", "pedestrian", "bicycle", "motor_scooter", "taxi")] + [
        ("auto", ALEXANDRIA),
    ]:
        trip = request("route", {"locations": [origin, GIZA], "costing": mode, "units": "kilometers",
                                 "directions_type": "none"})["trip"]
        summary = trip["summary"]
        if (trip["status"] != 0 or trip["units"] != "kilometers" or
                not positive(summary["length"], summary["time"]) or not trip["legs"][0]["shape"]):
            raise ValueError(f"Invalid route for costing {mode}")
        routes.append({"costing": mode, "from": "Alexandria" if origin == ALEXANDRIA else "Cairo",
                       "to": "Giza", "km": summary["length"], "seconds": summary["time"]})
    matrices = {}
    for mode in ("auto", "motorcycle", "pedestrian", "bicycle", "motor_scooter", "taxi"):
        matrix = request("sources_to_targets", {"sources": [CAIRO, CAIRO_NEARBY], "targets": [GIZA, CAIRO],
                                                 "costing": mode, "units": "kilometers", "verbose": False})
        contents = matrix["sources_to_targets"]
        distances, durations = contents["distances"], contents["durations"]
        if (matrix["units"] != "kilometers" or [len(row) for row in distances] != [2, 2] or
                [len(row) for row in durations] != [2, 2] or not positive(distances[0][0], durations[0][0]) or
                distances[0][1] != 0 or durations[0][1] != 0):
            raise ValueError(f"Invalid {mode} matrix dimensions, indexing, or units")
        matrices[mode] = {"km": distances[0][0], "seconds": durations[0][0]}
    expansion = request("expansion", {"action": "route", "costing": "pedestrian", "locations": [CAIRO, CAIRO_NEARBY],
                                      "dedupe": True, "expansion_properties": ["distance", "duration"]})
    if expansion["type"] != "FeatureCollection" or not expansion["features"]:
        raise ValueError("Expansion returned no edges")
    if any(edge["geometry"]["type"] != "LineString" or
           not {"distance", "duration"} <= edge["properties"].keys() for edge in expansion["features"]):
        raise ValueError("Expansion returned an unexpected edge contract")
    isochrone = request("isochrone", {"locations": [CAIRO], "costing": "pedestrian", "contours": [{"time": 15}],
                                     "polygons": True, "denoise": 0, "generalize": 0, "show_locations": False},
                        max_bytes=2 * 1024 * 1024)
    if (isochrone["type"] != "FeatureCollection" or not isochrone["features"] or
            any(feature["geometry"]["type"] not in {"Polygon", "MultiPolygon"} or
                feature["properties"].get("contour") != 15 or feature["properties"].get("metric") != "time"
                for feature in isochrone["features"])):
        raise ValueError("Isochrone returned invalid polygon features")
    return {"status": status, "has_transit_tiles": detailed.get("has_transit_tiles"),
            "routes": routes, "cairo_to_giza_matrix": matrices,
            "expansion_edges": len(expansion["features"]), "isochrone_features": len(isochrone["features"])}


def exploration_smoke():
    status = healthy()
    roads = []
    for costing in ("pedestrian", "auto"):
        started = time.monotonic()
        data = request("expansion", {"action": "isochrone", "costing": costing,
                                    "locations": [{**CAIRO, "radius": 100, "search_cutoff": 200,
                                                   "minimum_reachability": 0}],
                                    "contours": [{"time": 1}], "dedupe": True,
                                    "expansion_properties": ["edge_id", "pred_edge_id", "cost"]})
        by_id = {row["properties"]["edge_id"]: row for row in data["features"]}
        linked = 0
        for row in by_id.values():
            parent = by_id.get(row["properties"]["pred_edge_id"])
            points = row["geometry"]["coordinates"]
            if row["geometry"]["type"] != "LineString" or len(points) < 2:
                raise ValueError("Invalid expansion edge shape")
            if parent:
                other = parent["geometry"]["coordinates"]
                linked += int(points[0] in (other[0], other[-1]) or points[-1] in (other[0], other[-1]))
        if not linked:
            raise ValueError("Expansion did not return connected predecessor edges")
        roads.append({"costing": costing, "edges": len(by_id), "connected_predecessors": linked,
                      "request_ms": round((time.monotonic() - started) * 1000)})
    return {"version": status["version"], "networks": roads}


def check_candidate(config):
    with subprocess.Popen(["valhalla_service", config, "2"]) as server:
        try:
            for _ in range(60):
                if server.poll() is not None:
                    raise ValueError("Candidate Valhalla exited before it became ready")
                try:
                    healthy()
                    break
                except (URLError, TimeoutError, ValueError):
                    time.sleep(1)
            else:
                raise ValueError("Candidate Valhalla did not become ready")
            return smoke()
        finally:
            if server.poll() is None:
                server.terminate()
                try:
                    server.wait(timeout=35)
                except subprocess.TimeoutExpired:
                    server.kill()


def build(release_id):
    release = releases_path(release_id)
    RELEASES.mkdir(exist_ok=True)
    if release.exists():
        raise ValueError("Graph release already exists")
    started = time.monotonic()
    with TemporaryDirectory(prefix=".build-", dir=GRAPH_ROOT) as scratch:
        work = Path(scratch)
        artifacts = work / "artifacts"
        artifacts.mkdir()
        pbf = work / "egypt-latest.osm.pbf"
        download = ["curl", "--fail", "--silent", "--show-error", "--location", "--proto", "=https",
                    "--proto-redir", "=https", "--retry", "3", "--connect-timeout", "15", "--max-time", "900"]
        resolved_source, last_modified = subprocess.check_output(
            [*download, "--write-out", "%{url_effective}\n%header{last-modified}", "--output", str(pbf), SOURCE],
            text=True,
        ).split("\n", 1)
        expected = subprocess.check_output([*download, f"{SOURCE}.md5"], text=True).split()[0].lower()
        with pbf.open("rb") as rows:
            if hashlib.file_digest(rows, "md5").hexdigest() != expected:
                raise ValueError("Geofabrik MD5 mismatch. Retry to fetch a consistent snapshot.")
            rows.seek(0)
            sha256 = hashlib.file_digest(rows, "sha256").hexdigest()
        source_bytes = pbf.stat().st_size
        cfg = config_file(work, artifacts, building=True)
        subprocess.run(["valhalla_build_admins", "--config", cfg, str(pbf)], cwd=work, check=True)
        with (artifacts / "timezones.sqlite").open("wb") as output:
            subprocess.run(["valhalla_build_timezones"], cwd=work, stdout=output, check=True)
        subprocess.run(["valhalla_build_tiles", "--config", cfg, "--concurrency", "2", str(pbf)], cwd=work, check=True)
        subprocess.run(["valhalla_build_extract", "--config", cfg, "-v"], cwd=work, check=True)
        build_artifacts_bytes = sum(path.stat().st_size for path in work.rglob("*") if path.is_file())
        pbf.unlink()
        shutil.rmtree(work / "tiles")
        report = check_candidate(config_file(work, artifacts, local=True))
        sizes = {name: (artifacts / name).stat().st_size for name in ("tiles.tar", "admin.sqlite", "timezones.sqlite")}
        if min(sizes.values()) <= 0:
            raise ValueError("Graph build produced an empty artifact")
        manifest = {
            "release": release_id, "valhalla_version": VERSION, "built_utc": datetime.now(timezone.utc).isoformat(),
            "source": SOURCE, "resolved_source": resolved_source, "source_last_modified": last_modified.strip() or None,
            "source_bytes": source_bytes, "data_license": "ODbL 1.0", "attribution": "© OpenStreetMap contributors",
            "source_md5": expected, "source_sha256": sha256, "artifacts_bytes": sizes,
            "storage_at_packaging_bytes": build_artifacts_bytes,
            "largest_child_peak_rss_kib": resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss,
            "elapsed_build_and_smoke_seconds": round(time.monotonic() - started, 1),
            "smoke": report,
        }
        write_json(artifacts / "manifest.json", manifest)
        artifacts.rename(release)
    print(json.dumps(manifest, indent=2), flush=True)


def select(release_id):
    current = state()
    _, manifest = verified_release(release_id)
    if release_id != current["active"]:
        temporary_state = STATE.with_suffix(".next")
        with temporary_state.open("w") as file:
            json.dump({"active": release_id, "previous": current["active"]}, file)
            file.flush()
            os.fsync(file.fileno())
        temporary_state.replace(STATE)
        directory = os.open(GRAPH_ROOT, os.O_DIRECTORY)
        try:
            os.fsync(directory)
        finally:
            os.close(directory)
    print(json.dumps(manifest, indent=2))


def serve(exploration=False, loopback=False):
    release, manifest = verified_release(state()["active"])
    workers = "1" if exploration else os.environ.get("YALLA_VALHALLA_WORKERS", "2")
    if workers not in {"1", "2", "3", "4", "5", "6"}:
        raise ValueError("Invalid Valhalla worker count")
    with TemporaryDirectory(prefix="valhalla-", dir="/tmp") as temporary:
        cfg = config_file(Path(temporary), release, local=loopback, exploration=exploration, quiet=True)
        print(f"Serving graph {manifest['release']} with Valhalla {VERSION}", flush=True)
        os.execlp("valhalla_service", "valhalla_service", cfg, workers)


def main(args):
    os.umask(0o022)
    match args:
        case ["build", release_id]:
            with graph_lock():
                build(release_id)
        case ["activate", release_id]:
            with graph_lock():
                select(release_id)
        case ["rollback"]:
            with graph_lock():
                select(state()["previous"])
        case ["current"]:
            current = state()
            current["manifest"] = verified_release(current["active"])[1] if current["active"] else None
            print(json.dumps(current, indent=2))
        case ["prune", release_id]:
            with graph_lock():
                current = state()
                if release_id in (current["active"], current["previous"]):
                    raise ValueError("Active and previous graph releases are retained")
                shutil.rmtree(releases_path(release_id))
        case ["serve"]:
            serve()
        case ["serve", "--loopback"]:
            serve(loopback=True)
        case ["serve-exploration"]:
            serve(exploration=True)
        case ["health"]:
            print(json.dumps(healthy()))
        case ["smoke"]:
            print(json.dumps(smoke(), indent=2))
        case ["smoke-exploration"]:
            print(json.dumps(exploration_smoke(), indent=2))
        case _:
            raise ValueError("Use build ID, activate ID, rollback, current, prune ID, serve [--loopback], serve-exploration, health, smoke, or smoke-exploration")


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as failure:
        sys.exit(f"Valhalla operation failed: {failure}")
