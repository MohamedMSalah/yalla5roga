"""Resume a local release comparison, reusing unchanged Overture evidence. No database or network."""
import argparse
from collections import Counter
from pathlib import Path
import time

import duckdb
from places_classify import classify
from places_gis import checked, require, helper, verify, Districts
from places_sources import ROOT, read_json, digest, atomic_json


def main():
    p = argparse.ArgumentParser(description=__doc__)
    for key in ("baseline","audit","osm","supplement","cache","output"):
        p.add_argument("--"+key,type=Path,required=True)
    p.add_argument("--memory-mb",type=int,default=768)
    p.add_argument("--batch-size",type=int,default=1000)
    args=p.parse_args()
    out=args.output.resolve()
    start=time.monotonic()
    require(out.is_relative_to((ROOT/".places-data").resolve()),"Private cache required")
    require(128<=args.memory_mb<=8192 and 1<=args.batch_size<=10000,"Unsupported resource budget")
    out.mkdir(exist_ok=True,parents=True)
    history=read_json(args.baseline/"complete.json")
    reports={row["source"]:row for row in read_json(args.audit/"report.json")}
    osm,raw,evidence,_=verify("osm",args.osm,reports["osm"],args.audit)
    extra=read_json(args.supplement)
    require(extra["source"]=="osm" and extra["complete"] is False and
            extra["extraction_parameters"]["acquisition"]=="review_only_missing_primary_keys" and
            all(extra[k]==osm[k] for k in ("country","boundary_sha256","upstream_sha256","release")),
            "Not a supplement for this PBF")
    supplement=checked(args.supplement.parent/extra["path"],extra["sha256"])
    require(reports["overture"]["sha256"]==history["providers"]["overture"]["manifest"]["sha256"] and
            reports["overture"]["evidence_sha256"]==history["providers"]["overture"]["evidence_sha256"],
            "New Overture data needs a separate GIS pass")
    old=checked(args.baseline/"osm.normalized.parquet",history["outputs"]["osm.normalized.parquet"]["sha256"])
    polygons=checked(args.cache/"adm2.geojson",history["geography"]["district_sha256"])
    key=[digest(f) for f in (args.osm,args.supplement,args.audit/"report.json",args.baseline/"complete.json",
                            Path(__file__),Path(__file__).with_name("places_classify.py"),
                            Path(__file__).with_name("places-gis-analysis.mjs"))]
    done=out/"complete.json"
    if done.exists():
        report=read_json(done)
        require(report["key"]==key,"Release changed. Choose a fresh output")
        for name,sha in report["files"].items():
            checked(out/name,sha)
        print("Verified existing checkpoint", report["summary"])
        return
    # Work in unique subdirectories. A partial NDJSON is never reused.
    with duckdb.connect(config={"memory_limit":f"{args.memory_mb}MB","threads":"2",
                                "temp_directory":str(out/"spill")}) as db:
        for label,source,m in [("osm",raw,osm),("supplement",supplement,extra)]:
            marker=out/(label+".json")
            norm=out/(label+".normalized.parquet")
            raw_file=out/(label+".raw.parquet")
            if marker.exists():
                stage=read_json(marker)
                require(stage["key"]==key,"Changed inputs")
                checked(norm,stage["normalized"])
                checked(raw_file,stage["raw"])
                continue
            from tempfile import mkdtemp
            scratch=Path(mkdtemp(prefix=label+"-",dir=out))
            helper(label,source,evidence,scratch)
            db.execute("""COPY (SELECT ? AS sha256, ? AS release_id, 'osm' AS source, ? AS boundary_sha256,
              'ODbL-1.0' AS license, ordinality AS line,json AS payload FROM read_ndjson_objects(?) WITH ORDINALITY)
              TO ? (FORMAT PARQUET,COMPRESSION ZSTD)""",
                       [m["sha256"],m["release"],m["boundary_sha256"],str(source),str(raw_file)])
            db.execute("""COPY (SELECT 'osm' AS source,? AS sha256,? AS release_id, r.*,
              CASE WHEN reason='pending_area_and_identity' THEN 'preliminary' END AS decision
              FROM read_ndjson(?,columns={'line':'BIGINT','id':'VARCHAR','type':'VARCHAR','region':'VARCHAR',
              'status':'VARCHAR','reason':'VARCHAR','name':'VARCHAR','name_ar':'VARCHAR','name_en':'VARCHAR',
              'normalized_name':'VARCHAR','name_issue':'VARCHAR','latitude':'DOUBLE','longitude':'DOUBLE',
              'coordinates':'BOOLEAN','category':'VARCHAR','detail':'VARCHAR','token':'VARCHAR','brand':'VARCHAR',
              'confidence':'DOUBLE','operating_status':'VARCHAR','address':'VARCHAR'}) r)
              TO ? (FORMAT PARQUET,COMPRESSION ZSTD)""",
                       [m["sha256"],m["release"],str(scratch/(label+".diagnostics.ndjson")),str(norm)])
            count=db.execute("SELECT count(*) FROM read_parquet(?)",[str(norm)]).fetchone()[0]
            require(count==sum(m["records"].values()) and digest(source)==m["sha256"],"Incomplete provider")
            atomic_json(marker,dict(key=key,normalized=digest(norm),raw=digest(raw_file)))
            print(label,count,flush=True)
        db.execute("CREATE TEMP TABLE recent AS SELECT * FROM read_parquet(?)",[str(out/"*.normalized.parquet")])
        n,unique=db.execute("SELECT count(*),count(distinct (type,id)) FROM recent").fetchone()
        require(n==unique,"Repeated OSM identity")
        db.execute("CREATE TEMP TABLE prior AS SELECT type,id,decision FROM read_parquet(?)",[str(old)])
        delta=dict(db.execute("""SELECT CASE WHEN p.id IS NULL THEN 'first_seen_in_comparison'
                WHEN r.id IS NULL THEN 'absent_not_closed' ELSE 'shared' END, count(*)
                FROM recent r FULL JOIN prior p USING(type,id) GROUP BY 1""").fetchall())
        candidates=dict(db.execute("""SELECT CASE WHEN p.id IS NULL THEN 'new_id'
            WHEN p.decision IS NULL THEN 'previously_filtered' ELSE 'previous_candidate' END,count(*)
            FROM recent r LEFT JOIN prior p USING(type,id) WHERE r.decision IS NOT NULL GROUP BY 1""").fetchall())
        report=classify(db,out,out,Districts(read_json(polygons)["features"]),args.batch_size)
        subset=db.execute("""SELECT evidence,count(*) FROM read_parquet(?) r JOIN recent s USING(type,id)
            WHERE s.sha256=? GROUP BY 1 ORDER BY 1""",[str(out/"review.parquet"),extra["sha256"]]).fetchall()
        summary=dict(osm=n,changes=delta,preliminary=candidates,recovery=report,supplement=subset,
                     seconds=round(time.monotonic()-start,3))
        atomic_json(done,dict(key=key,summary=summary,files={f.name:digest(f) for f in out.glob("*.parquet")}))
        print(summary)


if __name__=="__main__":
    main()
