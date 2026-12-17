"""Convert a rights-attested first-party CSV into private, pending evidence. Never send or publish."""
import argparse
import csv
import json
import math
from pathlib import Path
import re
from urllib.parse import urlsplit

from places_sources import ROOT, digest, atomic_json, normalized_alias

FIELDS = {"name", "latitude", "longitude", "categoryId", "address", "details", "brand", "imageUrl",
          "imageCredit", "imageLicense"}


def convert(path, output, grant):
    if not re.fullmatch(r"[A-Za-z0-9_-]{4,100}", grant):
        raise ValueError("Provide the internal reference of a signed grant")
    if not output.resolve().is_relative_to((ROOT/".places-data").resolve()) or path.stat().st_size > 4_000_000:
        raise ValueError("Private directory and at most 4 MB required")
    sha = digest(path)
    items, seen = [], set()
    with path.open(encoding="utf-8-sig", newline="") as stream:
        reader = csv.DictReader(stream)
        cols = reader.fieldnames or []
        if set(cols)-FIELDS or len(set(cols))!=len(cols) or not {"name","latitude","longitude","details"}<=set(cols):
            raise ValueError("Unexpected columns or rating data")
        for i, raw in enumerate(reader,2):
            if len(items)>=5000 or None in raw or None in raw.values():
                raise ValueError(f"Invalid row or limit at line {i}")
            row = {k:v.strip() for k,v in raw.items() if v.strip()}
            if any(len(v)>1000 or re.search(r"[\x00-\x1f\u202a-\u202e\u2066-\u2069]",v) for v in row.values()):
                raise ValueError(f"Unsafe field on line {i}")
            name, details = row.get("name",""), row.get("details","")
            if not 2<=len(name)<=200 or not normalized_alias(name) or len(details)<10 or len(row.get("categoryId",""))>64:
                raise ValueError(f"Invalid submission on line {i}")
            flags = []
            if "categoryId" not in row:
                flags.append("classify")
            for key,low,high in (("latitude",21,32),("longitude",24,37)):
                if key not in row:
                    flags.append("missing_"+key)
                    continue
                value = float(row[key])
                if not math.isfinite(value) or not low<=value<=high:
                    raise ValueError(f"Invalid coordinate on line {i}")
                row[key] = value
            identity = (normalized_alias(name),row.get("latitude"),row.get("longitude"))
            if identity in seen:
                flags.append("possible_duplicate")
            seen.add(identity)
            if "imageUrl" in row:
                url = urlsplit(row["imageUrl"])
                if url.scheme!="https" or not url.hostname or url.username or url.password or url.query or url.fragment:
                    raise ValueError(f"Only unsigned public HTTPS references on line {i}")
                flags.append("verify_image_rights_and_origin")
            items.append(dict(status="pending",kind="new_place",ownerClaim=True,line=i,evidence=row,
                              flags=flags+["verify_grant","verify_location","check_policy_and_duplicates"]))
    if not items or digest(path)!=sha:
        raise ValueError("Empty or changed input")
    output.parent.mkdir(parents=True,exist_ok=True)
    if output.exists():
        old=json.loads(output.read_text(encoding="utf8"))
        if old!=dict(sha256=sha,grant=grant,items=items):
            raise ValueError("Keep the existing submission and choose a new path")
    else:
        atomic_json(output,dict(sha256=sha,grant=grant,items=items))
    return dict(pending=len(items),sha256=sha)


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("csv",type=Path)
    p.add_argument("--output",type=Path,required=True)
    p.add_argument("--grant",required=True)
    args=p.parse_args()
    print(json.dumps(convert(args.csv,args.output,args.grant)))
