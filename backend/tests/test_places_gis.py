"""Private, synthetic files only. No external data or credentials required."""
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

import duckdb
from shapely.geometry import Point, Polygon, mapping

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
from places_gis import Districts, GovernorateClipper, checked, common_region, compare, digest, emit, helper, materialize, rows


def feature(key, x=0):
    polygon = Polygon([(x, 0), (x+2, 0), (x+2, 2), (x, 2)],
                      [[(x+.5, .5), (x+1, .5), (x+1, 1), (x+.5, 1)]])
    return {"properties": dict(shapeID=key, shapeName="same", shapeGroup="EGY", shapeType="ADM2"),
            "geometry": mapping(polygon)}


class GISReviewTests(unittest.TestCase):
    def test_boundary_versions_require_unanimous_unique_assignment(self):
        def clip(x):
            shape = feature("area", x)
            shape["properties"]["region"] = "EG-C"
            return GovernorateClipper([shape], ["EG-C"])
        versions = [clip(0), clip(.1)]
        common_region(versions, Point(.4, 1), "EG-C")
        with self.assertRaisesRegex(ValueError, "Governorate conflict"):
            common_region(versions, Point(.05, 1), "EG-C")
        with self.assertRaisesRegex(ValueError, "Governorate conflict"):
            common_region(versions, Point(.4, 1), "EG-GZ")

    def test_shared_edge_holes_and_same_name_districts(self):
        d = Districts([feature("a"), feature("b", 2)])
        self.assertEqual(d.classify(Point(2, 1))["adm2_matches"], ["a", "b"])
        self.assertEqual(d.classify(Point(.75, .75))["adm2_status"], "missing")
        self.assertEqual(d.classify(Point(3.5, .5))["adm2_id"], "b")
        self.assertEqual(d.classify(Point(0, 1))["adm2_id"], "a")
        with self.assertRaises(ValueError):
            Districts([feature("a"), feature("a", 2)])

    def test_duplicate_endpoints_and_distinct_nearby_branches(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            points = [Point(31, 30), Point(31.00001, 30), Point(31.00002, 30)]
            leads = [dict(candidate=dict(name="Test", category_id="cafes", branch_name=branch,
                                         latitude=p.y, longitude=p.x))
                     for branch, p in zip(("north", "north", "south"), points)]
            with (folder / "candidates.ndjson").open("w", encoding="utf8") as stream:
                for r in leads:
                    emit(stream, r)
            counts = compare(folder, leads, points)
            self.assertEqual(counts["flagged"], 2)
            self.assertEqual(counts["pairs"], 3)
            self.assertEqual([r["duplicate_review"] for r in rows(folder / "leads.ndjson")],
                             [["ambiguous"], ["ambiguous"], []])

    def test_rejection_diagnostics_and_parquet_preserve_rows(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            raw, audit = folder / "test.ndjson", folder / "audit.ndjson"
            with raw.open("w", encoding="utf8") as a, audit.open("w", encoding="utf8") as b:
                for i, tags in enumerate(({"name:ar": "شارع", "highway": "residential"},
                                          {"amenity": "restaurant"}, {"name": "A1", "sport": "unsupported"}), 1):
                    emit(a, dict(region="EG-C", record=dict(id=i, type="node", lat=30, lon=31, tags=tags)))
                    emit(b, dict(line=i, region="EG-C", id=i, type="node", status="REJECTED",
                                 reason="invalid_or_unmapped_osm"))
            (folder / "leads.ndjson").write_text("", encoding="utf8")
            helper("osm", raw, audit, folder)
            manifest = dict(release="test", sha256=digest(raw), boundary_sha256="test", attribution="test",
                            source="osm", fetched_at="test", url="test", license=["test"], records={"EG-C": 3})
            report = dict(evidence_sha256=digest(audit), reasons={"invalid_or_unmapped_osm": 3},
                          totals={"REJECTED": 3}, raw=manifest["records"])
            with duckdb.connect() as db:
                materialize(db, "osm", (manifest, raw, audit, None), report, folder)
                self.assertEqual(db.execute("SELECT detail, fallback_name FROM diagnostics ORDER BY line").fetchall(),
                                 [("no_primary_tag", True), ("missing_name", False), ("unsupported_tag_value", False)])
            with self.assertRaises(ValueError):
                checked(raw, "wrong")

    def test_evidence_identity_substitution_aborts(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            raw, audit = folder / "test.ndjson", folder / "audit.ndjson"
            raw.write_text('{"record":{"id":1,"type":"node"},"region":"EG-C"}\n', encoding="utf8")
            audit.write_text('{"id":2,"type":"node","region":"EG-C","line":1}\n', encoding="utf8")
            with self.assertRaises(subprocess.CalledProcessError):
                helper("osm", raw, audit, folder)
