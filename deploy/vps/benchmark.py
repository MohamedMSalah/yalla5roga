"""Read-only private Valhalla 3.9.3 benchmark. Run from the isolated staging host."""
import argparse
import concurrent.futures
import hashlib
import http.client
import ipaddress
import json
import math
import os
import statistics
import threading
import time

parser = argparse.ArgumentParser()
parser.add_argument("--ip", default="127.0.0.1")
parser.add_argument("--port", type=int, default=8002)
parser.add_argument("--label", required=True, choices=["native-arm64", "native-amd64", "emulated-arm64"])
parser.add_argument("--suite", choices=["core", "load", "profiles", "batch", "all"], default="core")
parser.add_argument("--samples", type=int, default=5)
args = parser.parse_args()
ip = ipaddress.IPv4Address(args.ip)
if not ip.is_private or not 1 <= args.samples <= 200:
    parser.error("Use a private IP and 1 to 200 samples")
if args.label == "native-arm64" and (not hasattr(os, "uname") or os.uname().machine != "aarch64"):
    parser.error("Native ARM64 requires an aarch64 host. Verify the Docker daemon and CPU separately.")

def emit(**record):
    print(json.dumps(dict(runtime=args.label, **record)), flush=True)

state = threading.local()
def request(path, payload, timeout):
    if not getattr(state, "http", None):
        state.http = http.client.HTTPConnection(args.ip, args.port, timeout=timeout)
    conn = state.http
    conn.timeout = timeout
    if conn.sock:
        conn.sock.settimeout(timeout)
    started = time.perf_counter()
    try:
        conn.request("POST" if payload else "GET", "/" + path,
                     json.dumps(payload) if payload else None, {"Content-Type": "application/json"})
        res = conn.getresponse()
        raw = res.read()
        elapsed = 1000 * (time.perf_counter() - started)
        if res.status != 200:
            return elapsed, str(res.status), None
        data = json.loads(raw)
        if path == "route":
            sig = data["trip"]["summary"]
            if not sig["length"] or not sig["time"]:
                raise ValueError()
            sig = [sig["length"], sig["time"]]
        elif path == "sources_to_targets":
            sig = data["sources_to_targets"]
            for key in ("distances", "durations"):
                if len(sig[key]) != len(payload["sources"]) or any(
                    len(row) != len(payload["targets"]) or any(v is None or v < 0 for v in row) for row in sig[key]
                ):
                    raise ValueError()
            sig = hashlib.sha256(json.dumps(sig, sort_keys=True).encode()).hexdigest()[:16]
        elif path == "isochrone":
            polygons = [f["geometry"] for f in data["features"] if f["properties"]["contour"] == payload["contours"][0]["time"]]
            if not polygons or not all(g["type"] in ("Polygon","MultiPolygon") and g["coordinates"] for g in polygons):
                raise ValueError()
            sig = [len(raw), hashlib.sha256(json.dumps(polygons, sort_keys=True).encode()).hexdigest()[:16]]
        else:
            sig = [data["version"], data["tileset_last_modified"]]
        return elapsed, "ok", sig
    except (OSError, http.client.HTTPException, ValueError, KeyError, TypeError) as err:
        conn.close()
        return (time.perf_counter() - started) * 1000, type(err).__name__, None

cairo = dict(lat=30.0444, lon=31.2357)
giza = dict(lat=30.0259, lon=31.2156)
alex = dict(lat=31.2001, lon=29.9187)
pyramids = dict(lat=29.9753, lon=31.1376)

def route(start=cairo, end=giza, mode="auto"):
    return "route", dict(locations=[start,end], costing=mode, directions_type="none"), 4

def matrix(sources=None, targets=None, mode="auto"):
    return "sources_to_targets", dict(sources=sources or [cairo], targets=targets or [giza],
        costing=mode, units="kilometers", verbose=False), 4

def contour(minutes=10, mode="auto", **options):
    return "isochrone", dict(locations=[cairo], contours=[{"time":minutes}], polygons=True, costing=mode, **options), 12

def run(name, cases, width=1, count=None):
    count = count or args.samples
    started = time.perf_counter()
    def one(i):
        return request(*cases[i % len(cases)])
    if width == 1:
        rows = [one(i) for i in range(count)]
    else:
        with concurrent.futures.ThreadPoolExecutor(max_workers=width) as pool:
            rows = list(pool.map(one, range(count)))
    duration = time.perf_counter()-started
    times = sorted(r[0] for r in rows if r[1]=="ok")
    errors = [r[1] for r in rows if r[1]!="ok"]
    emit(case=name, width=width, n=count, success=len(times), errors={e:errors.count(e) for e in set(errors)},
         timeouts=sum(e in ("504","TimeoutError") for e in errors), errorPct=round(100*len(errors)/count,2),
         successfulRps=round(len(times)/duration,2), firstMs=round(rows[0][0],2),
         medianMs=round(statistics.median(times),2) if times else None,
         p95Ms=round(times[math.ceil(.95*len(times))-1],2) if times else None,
         p99Ms=round(times[math.ceil(.99*len(times))-1],2) if times else None,
         firstResult=rows[0][2], uniqueResults=len({str(r[2]) for r in rows if r[1]=="ok"}))

status = request("status",None,4)
if status[1]!="ok" or status[2]!=["3.9.3",1797009142]:
    raise SystemExit("Unexpected graph or engine")
emit(graph=status[2])
if args.suite in ("core","all"):
    run("first-route",[route()],count=1)
    for title, case in [("urban",route()),("medium",route(end=pyramids)),("long",route(alex)),
                        ("matrix",matrix()),("long-matrix",matrix([alex])),("default10",contour()),
                        ("exact10",contour(denoise=0,generalize=0,show_locations=False))]:
        run(title,[case])
if args.suite in ("profiles","all"):
    for mode in ("pedestrian","bicycle","motorcycle","taxi","motor_scooter"):
        run(mode,[route(mode=mode)])
        run(mode+"-matrix",[matrix(mode=mode)])
    for mode in ("pedestrian","bicycle"):
        run("cross-"+mode,[matrix([alex],mode=mode)],count=1)

if args.suite in ("batch","all"):
    points = [dict(lat=30.0444-i*.001,lon=31.2357+i*.001) for i in range(20)]
    targets = [dict(lat=30.0259+i*.001,lon=31.2156-i*.001) for i in range(20)]
    for n in (2,4,8,10,20):
        for m in (1,10,min(20,300//n)):
            run(f"matrix-{n}x{m}",[matrix(points[:n],targets[:m])])
if args.suite in ("load","all"):
    for width in (1,5,10,20):
        run("burst",[route(),matrix(),route(alex),matrix([alex])], width, max(width,args.samples))
        run("mixed",[contour(3,denoise=0,generalize=0),matrix(),route(),matrix(),route(alex)],
            width, max(5,width,args.samples))
