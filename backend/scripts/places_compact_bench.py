"""Synthetic capacity experiment only. No catalogue connections or publication paths."""
import argparse
import gzip
import json
from pathlib import Path
import random
import sqlite3
import tempfile
import time


def bench(n):
    root=Path(__file__).resolve().parents[1]/".places-data"
    root.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=root) as work:
        p=Path(work)/"synthetic.db"
        rng=random.Random(151)
        db=sqlite3.connect(p)
        try:
            db.execute("""CREATE TABLE p(id BLOB PRIMARY KEY, name TEXT, alias TEXT, lat INTEGER, lng INTEGER,
                cat INTEGER, brand INTEGER, region INTEGER, area INTEGER)""")
            db.execute("PRAGMA cache_size=-24000")
            start=time.monotonic()
            def points():
                for i in range(n):
                    yield (rng.randbytes(16),("مقهى تجريبي " if i%2 else "Test cafe ")+str(i),
                           "Synthetic "+str(i),rng.randrange(22000000,31500000),rng.randrange(25000000,35500000),
                           i%30,None if i%10 else i%100,i%27,i%365)
            db.executemany("INSERT INTO p VALUES(?,?,?,?,?,?,?,?,?)",points())
            db.commit()
            base=p.stat().st_size
            db.executescript("""
              CREATE VIRTUAL TABLE geo USING rtree_i32(i,x1,x2,y1,y2);
              INSERT INTO geo SELECT rowid,lng,lng,lat,lat FROM p;
              CREATE VIRTUAL TABLE terms USING fts5(label,content='',detail=none,columnsize=0);
              INSERT INTO terms(rowid,label) SELECT rowid,name||' '||alias FROM p;
              INSERT INTO terms(terms) VALUES ('optimize');
              CREATE INDEX region ON p(region,cat);
            """)
            db.commit()
            elapsed=time.monotonic()-start
            size=p.stat().st_size
            results={}
            for name,sql in [
                ("viewport","SELECT p.* FROM geo JOIN p ON p.rowid=i WHERE x1>=31100000 AND x2<=31350000 AND y1>=29950000 AND y2<=30160000 LIMIT 50"),
                ("search","SELECT p.* FROM terms JOIN p ON p.rowid=terms.rowid WHERE terms MATCH 'تجريبي*' LIMIT 50")]:
                timings=[]
                for i in range(101):
                    t=time.perf_counter()
                    rows=db.execute(sql).fetchall()
                    if i:
                        timings.append((time.perf_counter()-t)*1000)
                    if len(rows)>50:
                        raise ValueError("Unbounded results")
                timings.sort()
                results[name]=dict(p50=timings[49],p95=timings[94],p99=timings[98],qps=100000/sum(timings))
        finally:
            db.close()
        archive=p.with_suffix(".gz")
        with p.open("rb") as f, gzip.open(archive,"wb",compresslevel=6) as dest:
            while chunk:=f.read(1048576):
                dest.write(chunk)
        print(json.dumps(dict(synthetic=True,n=n,bytes=size,index_delta=size-base,seconds=elapsed,
                              rows_per_second=n/elapsed,gzip=archive.stat().st_size,queries=results)),flush=True)


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--scales",default="10000,50000,100000,300000,500000")
    for count in map(int,parser.parse_args().scales.split(",")):
        if count<1000 or count>500000:
            raise ValueError("Unsupported size")
        bench(count)
