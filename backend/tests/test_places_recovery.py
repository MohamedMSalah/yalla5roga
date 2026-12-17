from pathlib import Path
from tempfile import TemporaryDirectory
from unittest import TestCase
import sys

import duckdb
from shapely.geometry import Polygon, mapping

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
from places_classify import classify, Districts, ROOT
from places_submissions import convert


class RecoveryTest(TestCase):
    def test_missing_taxonomy_is_reviewable_without_optional_fields(self):
        with TemporaryDirectory() as directory, duckdb.connect() as db:
            p = Path(directory)
            d = Districts([dict(properties=dict(shapeGroup="EGY",shapeID="d",shapeName="D",shapeType="ADM2"),
                                geometry=mapping(Polygon([(30,29),(32,29),(32,31),(30,31)])))])
            db.execute("""COPY (SELECT 'overture' AS source,i AS line,i::varchar AS id,'place' AS type,
                'EG-C' AS region,reason,NULL::varchar category,token,'no_taxonomy' detail,
                title AS name,30.0 latitude,31.0 longitude,0.95 confidence,NULL::varchar brand,
                title normalized_name,NULL::varchar decision,true coordinates,NULL::varchar name_issue,
                NULL::varchar operating_status,NULL::varchar name_en,NULL::varchar name_ar
                FROM (VALUES (1,'مطعم تجريبي',NULL,'unmapped_overture_taxonomy'),
                  (2,'Cafe Example',NULL,'unmapped_overture_taxonomy'),
                  (3,'Cafe bar',NULL,'unmapped_overture_taxonomy'),
                  (4,'Sample','tea_room','unmapped_overture_taxonomy'),
                  (5,'Coffee shop',NULL,'prohibited_primary_source'),
                  (6,'Museum Cafe',NULL,'unmapped_overture_taxonomy'),
                  (7,'Cinema',NULL,'low_confidence')) t(i,title,token,reason))
                TO ? (FORMAT PARQUET)""", [str(p/"test.normalized.parquet")])
            classify(db,p,p,d,1)
            self.assertEqual(db.execute("SELECT line,evidence,proposed_category FROM review ORDER BY line").fetchall(),
                             [(1,"name_only","restaurants"),(2,"name_only","cafes"),
                              (4,"exact_mapping","cafes"),(6,"conflict",None),
                              (7,"provider_confidence_hold","cinemas")])

    def test_private_branch_csv_rejects_ratings_and_preserves_separate_coordinates(self):
        cache=ROOT/".places-data"
        cache.mkdir(exist_ok=True)
        with TemporaryDirectory(dir=cache) as directory:
            source=Path(directory)/"list.csv"
            out=Path(directory)/"review.json"
            header="name,latitude,longitude,details"
            source.write_text(header+",rating\nCafe,30,31,Test location,5\n")
            with self.assertRaises(ValueError):
                convert(source,out,"grant01")
            source.write_text(header+"\nCafe,30,31,Test location\nCafe,30,32,Test location\n")
            self.assertEqual(convert(source,out,"grant01")["pending"],2)
            self.assertEqual(convert(source,out,"grant01")["pending"],2)
            self.assertNotIn("possible_duplicate",out.read_text())
            self.assertIn("classify",out.read_text())
    def test_resume_requires_etag_and_content_range(self):
        import io
        from unittest.mock import patch
        from places_sources import remote, atomic_json
        url="https://example.invalid/test"
        with TemporaryDirectory() as root:
            path=Path(root)/"test.bin"
            path.write_bytes(b"stable")
            path.with_suffix(".bin.part").write_bytes(b"abc")
            atomic_json(path.with_suffix(".bin.resume.json"),dict(url=url,etag='"a"',size=6))
            first=io.BytesIO(b"BAD")
            first.status=206
            first.headers={"ETag":'"b"',"Content-Range":"bytes 3-5/6"}
            second=io.BytesIO(b"abcdef")
            second.status=200
            second.headers={"ETag":'"b"',"Content-Length":"6"}
            with patch("places_sources.urllib.request.urlopen",side_effect=[first,second]) as request, patch("places_sources.time.sleep"):
                remote(url,path)
            self.assertEqual(request.call_args_list[0].args[0].get_header("Range"),"bytes=3-")
            self.assertIsNone(request.call_args_list[1].args[0].get_header("Range"))
            self.assertEqual(path.read_bytes(),b"abcdef")

    def test_valid_range_appends_and_checks_length(self):
        import io
        from unittest.mock import patch
        from places_sources import remote, atomic_json
        url="https://example.invalid/test"
        with TemporaryDirectory() as root:
            path=Path(root)/"test.bin"
            path.with_suffix(".bin.part").write_bytes(b"abc")
            atomic_json(path.with_suffix(".bin.resume.json"),dict(url=url,etag='"a"',size=6))
            tail=io.BytesIO(b"def")
            tail.status=206
            tail.headers={"ETag":'"a"',"Content-Range":"bytes 3-5/6","Content-Length":"3"}
            with patch("places_sources.urllib.request.urlopen",return_value=tail):
                remote(url,path)
            self.assertEqual(path.read_bytes(),b"abcdef")
            self.assertFalse(path.with_suffix(".bin.resume.json").exists())
