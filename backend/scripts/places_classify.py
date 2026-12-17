"""Review-only recovery from hash-checked GIS evidence. Never writes to a catalogue."""
from pathlib import Path
import argparse
from collections import Counter
import io
import json
import re
import time
import zipfile
import duckdb
from places_sources import ROOT, GOVERNORATES, GovernorateClipper, atomic_json, digest, read_json, remote
from places_gis import checked, require, emit, Districts

EXACT = {
    "smoothie_juice_bar": "cafes", "bubble_tea_shop": "cafes", "tea_room": "cafes",
    "food_truck_stand": "fast_food", "food_court": "restaurants", "fondue_restaurant": "restaurants",
    "skate_park": "sports_centers", "amenity=food_court": "restaurants", "shop=ice_cream": "ice_cream",
    "leisure=amusement_arcade": "arcades", "tourism=picnic_site": "picnic_areas",
}
KEYWORDS = {
    "cafes": "coffee shop|cafe|كافيه|كافية|مقهى|مقهي|عصائر|juice shop",
    "restaurants": "restaurant|مطعم|مطاعم|food court",
    "fast_food": "pizzeria|بيتزا|برجر",
    "bakeries": "bakery|مخبز|مخبوزات",
    "dessert_shops": "حلواني|حلويات|patisserie",
    "ice_cream": "ice cream|ايس كريم",
    "cinemas": "cinema|سينما", "museums": "museum|متحف",
    "theaters": "theatre|theater|مسرح", "cultural_centers": "مركز ثقافي|cultural center",
    "escape_rooms": "escape room", "bowling": "bowling alley|بولينج",
    "karting": "go karting|go kart", "billiards": "billiards|بلياردو",
    "shopping_malls": "shopping mall|مول تجاري", "amusement_parks": "ملاهي|theme park",
}
FEATURE = {"MUS":"museums", "ZOO":"zoos", "PRK":"parks", "GDN":"gardens", "BCH":"beaches",
           "AMTH":"theaters", "THTR":"theaters", "REST":"restaurants", "ARCH":"historical_attractions",
           "ANS":"historical_attractions", "RUIN":"historical_attractions", "MNMT":"historical_attractions",
           "HSTS":"historical_attractions", "CSTL":"historical_attractions", "AMUS":"amusement_parks"}
GEO_URL = "https://download.geonames.org/export/dump/EG.zip"


def geonames(path, boundary, out):
    clip = GovernorateClipper(read_json(boundary)["features"], GOVERNORATES)
    counts = Counter()
    with zipfile.ZipFile(path) as archive, out.open("w", encoding="utf8") as dest:
        item = archive.getinfo("EG.txt")
        require(item.file_size < 250_000_000, "Unexpected archive size")
        with archive.open(item) as raw:
            for text in io.TextIOWrapper(raw, encoding="utf8"):
                row = text.rstrip("\r\n").split("\t")
                require(len(row) == 19 and row[8] == "EG" and row[0].isdigit(), "Bad country row")
                feature = row[7]
                counts["total"] += 1
                if feature not in FEATURE:
                    counts["other"] += 1
                    continue
                lat, lon = float(row[4]), float(row[5])
                region, issue = clip.classify(lon, lat)
                counts[issue or "review"] += 1
                emit(dest, dict(id=row[0], name=row[1], latitude=lat, longitude=lon, region=region, issue=issue,
                                source="GeoNames", license="CC-BY-4.0", feature=feature, category=FEATURE[feature],
                                modified=row[-1], url="https://www.geonames.org/" + row[0]))
    return counts


def classify(db, src, dest, districts, batch):
    # Literal rules only. No user input in SQL expressions. Keep the original reason for every row.
    mapping = "CASE " + " ".join(f"WHEN token='{key}' THEN '{val}'" for key, val in EXACT.items()) + " END"
    words = ", ".join(f"CASE WHEN regexp_matches(label,'(^| )({key})( |$)') THEN '{cat}' END"
                      for cat, key in KEYWORDS.items())
    db.execute("""CREATE TEMP TABLE base AS SELECT source,line,id,type,region,reason,category,token,detail,
        name,latitude,longitude,confidence,brand,normalized_name,decision,coordinates,name_issue,operating_status,
        lower(regexp_replace(concat_ws(' ', normalized_name,name_ar,name_en,brand),'[^\\p{L}0-9]+',' ','g')) label
        FROM read_parquet(?)""", [str(src / "*.normalized.parquet")])
    # Require at least three uncontested examples within one provider before using a structured brand clue.
    db.execute(f"""CREATE TEMP TABLE suggestions AS WITH brands AS (
        SELECT source,lower(brand) b,min(category) inferred FROM base WHERE decision IS NOT NULL AND len(brand)>=4
        GROUP BY 1,2 HAVING count(*)>=3 AND count(DISTINCT category)=1
      ), evidence AS (
        SELECT base.*, {mapping} mapped, inferred, list_filter([{words}], lambda x: x IS NOT NULL) hits
        FROM base LEFT JOIN brands ON brands.source=base.source AND brands.b=lower(base.brand)
        WHERE decision IS NULL AND category IS NULL AND coordinates AND name_issue IS NULL
        AND reason IN ('unmapped_overture_taxonomy','invalid_or_unmapped_osm','low_confidence')
        AND NOT regexp_matches(coalesce(token,''),'^(highway=|place=|landuse=|office=|building=(residential|apartments)|man_made=)')
        AND NOT regexp_matches(label,'(^| )(bar|pub|disco|casino|nightclub|wine|liquor|beer|خمور|بار|شارع|طريق|تجهيزات|equipment|supplies|wholesale|closed)( |$)')
      ) SELECT *,list_distinct(list_concat(hits,[mapped,inferred])) cats FROM evidence
        WHERE mapped IS NOT NULL OR inferred IS NOT NULL OR len(hits)>0""")
    db.execute("""CREATE TEMP TABLE classified AS SELECT *,
        CASE WHEN len(cats)<>1 THEN 'conflict'
          WHEN reason='low_confidence' THEN 'provider_confidence_hold'
          WHEN mapped IS NOT NULL THEN 'exact_mapping'
          WHEN inferred IS NOT NULL AND len(hits)>0 THEN 'brand_and_name'
          WHEN inferred IS NOT NULL THEN 'brand_only' ELSE 'name_only' END evidence,
        CASE WHEN len(cats)=1 THEN cats[1] END proposed_category
        FROM suggestions""")
    # An exact nearby name is a review signal only. It never authorizes a branch merge.
    db.execute("""CREATE TEMP TABLE review AS SELECT c.*,
        EXISTS (SELECT 1 FROM base b WHERE b.normalized_name=c.normalized_name AND b.region=c.region
          AND (b.source,b.type,b.id)<>(c.source,c.type,c.id)
          AND abs(b.latitude-c.latitude)<0.00035 AND abs(b.longitude-c.longitude)<0.0004) nearby_name,
        CASE evidence WHEN 'exact_mapping' THEN 90 WHEN 'brand_and_name' THEN 80
          WHEN 'brand_only' THEN 55 WHEN 'name_only' THEN 45 ELSE 0 END score
        FROM classified c""")
    cursor = db.execute("SELECT source,line,longitude,latitude FROM review ORDER BY source,line")
    with (dest / "districts.ndjson").open("w", encoding="utf8") as output:
        while records := cursor.fetchmany(batch):
            for source, line, x, y in records:
                from shapely.geometry import Point
                emit(output, dict(source=source, line=line, **districts.classify(Point(x, y))))
    db.execute("""COPY (SELECT r.*, d.adm2_status,d.adm2_id,d.adm2_name,'NEEDS_REVIEW' status
        FROM review r JOIN read_ndjson(?,columns={'source':'VARCHAR','line':'BIGINT','adm2_status':'VARCHAR',
        'adm2_id':'VARCHAR','adm2_name':'VARCHAR'}) d USING(source,line) ORDER BY source,line)
        TO ? (FORMAT PARQUET,COMPRESSION ZSTD)""", [str(dest / "districts.ndjson"), str(dest / "review.parquet")])
    db.execute("""COPY (SELECT source, region,adm2_id,brand,proposed_category,evidence,nearby_name,count(*) observations
        FROM read_parquet(?) GROUP BY ALL ORDER BY ALL) TO ? (FORMAT PARQUET)""",
               [str(dest / "review.parquet"), str(dest / "coverage.parquet")])
    return db.execute("""SELECT source,evidence,count(*),sum(nearby_name),count(adm2_id)
        FROM read_parquet(?) GROUP BY ALL ORDER BY ALL""", [str(dest / "review.parquet")]).fetchall()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for option in ("gis","cache","manifest","output","geonames"):
        parser.add_argument("--"+option, type=Path, required=True)
    parser.add_argument("--fetch", action="store_true")
    parser.add_argument("--memory-mb", type=int, default=768)
    parser.add_argument("--batch-size", type=int, default=1000)
    args = parser.parse_args()
    start = time.monotonic()
    dest, src = args.output.resolve(), args.gis.resolve()
    for path in (dest,args.geonames.resolve()):
        require(path.is_relative_to((ROOT/".places-data").resolve()), "Private output required")
    require(128 <= args.memory_mb <= 8192 and 1 <= args.batch_size <= 10000, "Invalid resources")
    dest.mkdir(exist_ok=True, parents=True)
    complete = read_json(src / "complete.json")
    for source in ("osm","overture"):
        name = source + ".normalized.parquet"
        checked(src / name, complete["outputs"][name]["sha256"])
    m = read_json(args.manifest)
    require(m["boundary_sha256"] == complete["providers"]["osm"]["manifest"]["boundary_sha256"], "Different clips")
    boundary = checked(args.manifest.parent / m["boundary_path"], m["boundary_sha256"])
    adm = checked(args.cache/"adm2.geojson",complete["geography"]["district_sha256"])
    if args.fetch:
        remote(GEO_URL, args.geonames)
    inputs = [digest(src/"complete.json"),digest(args.geonames),digest(Path(__file__))]
    done = dest/"complete.json"
    if done.exists():
        report = read_json(done)
        require(report["inputs"] == inputs, "Use a fresh output for new releases or changed rules")
        for name, sha in report["files"].items():
            checked(dest/name,sha)
        print(json.dumps(report))
        return
    geo = geonames(args.geonames, boundary, dest/"geonames.ndjson")
    with duckdb.connect(config={"memory_limit":f"{args.memory_mb}MB","threads":"2",
                                "temp_directory":str(dest/"spill")}) as db:
        review = classify(db, src, dest, Districts(read_json(adm)["features"]), args.batch_size)
        overlap = db.execute("""SELECT count(distinct g.id) FROM read_ndjson_auto(?) g JOIN base b
             ON g.region=b.region AND lower(g.name)=lower(b.name)
             AND abs(g.latitude-b.latitude)<0.00035 AND abs(g.longitude-b.longitude)<0.0004""",
             [str(dest/"geonames.ndjson")]).fetchone()[0]
    report = dict(inputs=inputs, geonames=geo, geonames_name_nearby=overlap, review=review,
                  elapsed_seconds=round(time.monotonic()-start,3),
                  files={p.name:digest(p) for p in dest.iterdir() if p.is_file()})
    atomic_json(done,report)
    print(json.dumps(report))


if __name__ == "__main__":
    main()
