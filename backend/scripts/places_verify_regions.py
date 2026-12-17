"""Offline verification of locally exported regional transports against their source packs."""
import argparse
import gzip
import hashlib
import json
from collections import Counter
from pathlib import Path
import sqlite3
from urllib.parse import urlparse
import zlib

from places_gis import checked, require
from places_sources import read_json


def pack_path(directory, pack):
    path = directory / Path(urlparse(pack["url"]).path).name
    require(path.stat().st_size == pack["byte_count"], "Pack length")
    return checked(path, pack["sha256"])


def records(directory, pack):
    with gzip.open(pack_path(directory, pack), "rt", encoding="utf8") as f:
        header = json.loads(next(f))
        data = {}
        for line in f:
            x = json.loads(line)
            key = (x["kind"], x["id"])
            require(key not in data, "Duplicate key")
            if x["kind"] == "place" and x["record"]:
                x["record"].pop("revision", None)
            data[key] = x["record"]
        require(len(data) == pack["record_count"], "Count")
        return header, data


def verify(directory, expected, previous):
    manifest = read_json(checked(directory/"manifest.json", expected))
    history = read_json(previous/"manifest.json")
    require(history["generation"] == manifest["generation"], "Wrong generation")
    previous_packs = {p["governorate_ids"][0]:p for p in history["governorates"]}
    packs = {p["governorate_ids"][0]:p for p in manifest["governorates"]}
    require(len(packs)==len(manifest["regions"])==27, "Incomplete inventory")
    summary = []
    totals = Counter()
    seen = set()
    for region in manifest["regions"]:
        key = region["governorate_id"]
        pack, transport = packs.pop(key),region["sqlite"]
        require([key]==transport["governorate_ids"]==pack["governorate_ids"], "Bad region")
        require(transport["expanded_bytes"]<=768*1024*1024, "Expansion bound")
        with gzip.open(pack_path(directory,transport)) as stream:
            raw = stream.read(transport["expanded_bytes"]+1)
        require(len(raw)==transport["expanded_bytes"],"Expansion")
        db = sqlite3.connect(":memory:")
        try:
            db.deserialize(raw)
            db.execute("PRAGMA trusted_schema=OFF")
            db.execute("PRAGMA query_only=ON")
            require(db.execute("PRAGMA integrity_check").fetchone()==("ok",),"Integrity")
            with gzip.open(pack_path(directory,pack),"rt",encoding="utf8") as stream:
                count = 0
                for i, payload in db.execute("SELECT seq,payload FROM catalog_rows ORDER BY seq"):
                    require(count==i and next(stream).rstrip("\n")==payload, "Pack mismatch")
                    count+=1
                require(next(stream,None) is None and count==transport["record_count"]+1, "Extra row")
        finally:
            db.close()
        header, data = records(directory,pack)
        require(header["revision"]==manifest["revision"] and header["attribution"],"Missing version or credit")
        ids = {i for (kind,i),p in data.items() if kind=="place" and p["governorate_id"]==key}
        require(len(ids)==transport["place_count"]==pack["place_count"] and not seen.intersection(ids), "Branch mismatch")
        seen.update(ids)
        edge = next((d for d in region["deltas"] if d["from_revision"]==history["revision"]),None)
        if edge:
            _, old = records(previous,previous_packs[key])
            delta, changes = records(directory,edge)
            require(delta["from_revision"]==history["revision"] and delta["revision"]==header["revision"],"Delta endpoint")
            for k,v in changes.items():
                if v is None:
                    del old[k]
                else:
                    old[k]=v
            require(old==data,"Delta does not reconstruct package")
        row=dict(places=len(ids),gzip=transport["byte_count"],expanded=len(raw),
                 delta=edge["byte_count"] if edge else 0,ndjson=pack["byte_count"],
                 gzip1=len(zlib.compress(raw,1,wbits=31)),gzip9=len(zlib.compress(raw,9,wbits=31)))
        totals.update(row)
        summary.append(dict(region=region["name_en"],**row))
    require(len(seen)==manifest["full"]["place_count"] and not packs, "Missing place")
    full = pack_path(directory,manifest["full"])
    with gzip.open(full) as lines:
        next(lines)
        for line in lines:
            r=json.loads(line)
            if r["kind"]=="place":
                seen.remove(r["id"])
    require(not seen,"Missing from full")
    print(json.dumps(dict(revision=manifest["revision"],total=totals,regions=summary)))


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("directory", type=Path)
    p.add_argument("--expected",required=True)
    p.add_argument("--previous",type=Path,required=True)
    a=p.parse_args()
    verify(a.directory,a.expected,a.previous)
