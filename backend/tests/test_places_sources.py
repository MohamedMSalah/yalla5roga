import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

from shapely.geometry import MultiPolygon, Point, Polygon, mapping

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
import places_sources as source


def feature(code, geometry):
    return {"type": "Feature", "properties": {"region": code}, "geometry": mapping(geometry)}


def square(west, south, east, north):
    return Polygon([(west, south), (east, south), (east, north), (west, north)])


class SourceArtifactTests(unittest.TestCase):
    def test_scope_uses_canonical_registry(self):
        options = argparse.Namespace(governorates="Alexandria, العلمين,Cairo", city=None, all_governorates=False)
        with self.assertRaisesRegex(ValueError, "Unknown governorate"):
            source.resolve_scope(options)
        options.governorates = "Alexandria, القَاهِرَة,EG-ALX,Assyut"
        self.assertEqual(set(source.resolve_scope(options)), {"EG-ALX", "EG-C", "EG-AST"})
        options.governorates = None
        self.assertEqual(set(source.resolve_scope(options)), {"EG-C", "EG-GZ", "EG-ALX"})
        options.all_governorates = True
        self.assertEqual(len(source.resolve_scope(options)), 27)

    def test_clipper_withholds_internal_overlap_with_unselected_governorate(self):
        boundaries = [feature("EG-C", square(29, 29, 31, 31)), feature("EG-GZ", square(30, 29, 32, 31))]
        clipper = source.GovernorateClipper(boundaries, ["EG-C"])
        self.assertEqual(clipper.classify(29.5, 30), ("EG-C", None))
        self.assertEqual(clipper.classify(30.5, 30), (None, "ambiguous_governorate"))
        self.assertEqual(clipper.classify(31.5, 30), (None, "outside_scope"))

    def test_clipper_accepts_single_covered_edge_but_withholds_shared_edge(self):
        boundaries = [feature("EG-C", square(29, 29, 30, 31)), feature("EG-GZ", square(30, 29, 32, 31))]
        clipper = source.GovernorateClipper(boundaries, ["EG-C", "EG-GZ"])
        self.assertEqual(clipper.classify(29, 30), ("EG-C", None))
        self.assertEqual(clipper.classify(30, 30), (None, "ambiguous_governorate"))

    def test_clipper_respects_holes_and_disconnected_components(self):
        polygon = Polygon(square(29, 29, 30, 30).exterior.coords,
                          [square(29.1, 29.1, 29.9, 29.9).exterior.coords])
        geometry = MultiPolygon([polygon, square(31, 30, 33, 32)])
        clipper = source.GovernorateClipper([feature("EG-C", geometry)], ["EG-C"])
        self.assertEqual(clipper.classify(29.5, 29.5), (None, "missing_governorate"))
        self.assertEqual(clipper.classify(32, 31), ("EG-C", None))

    def test_clipper_rejects_invalid_out_of_bounds_and_missing_geometries(self):
        bow = Polygon([(29, 29), (30, 30), (29, 30), (30, 29)])
        for geometry in (bow, square(181, 0, 182, 1)):
            with self.subTest(geometry=geometry), self.assertRaisesRegex(ValueError, "Invalid administrative boundary"):
                source.GovernorateClipper([feature("EG-C", geometry)], ["EG-C"])
        with self.assertRaisesRegex(ValueError, "Missing verified governorate boundaries"):
            source.GovernorateClipper([], ["EG-C"])

    def test_completed_manifest_is_versioned_checksum_pinned_and_scope_exact(self):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            boundary = directory / "geography.geojson"
            boundary.write_text(json.dumps({"type": "FeatureCollection", "features": [
                feature("EG-ALX", square(29, 29, 30, 31))]}), encoding="utf-8")
            snapshot = {"snapshot_at": "2026-11-13T21:22:20Z", "replication_sequence": 4961,
                        "upstream_sha256": "a" * 64}
            with source.ArtifactWriter(directory, "osm", ["EG-ALX"]) as writer:
                writer.emit("EG-ALX", {"id": 123, "lat": 30, "lon": 29.5})
                archive = writer.complete(boundary, "a" * 64, snapshot["snapshot_at"], snapshot,
                                          {"clip": "unique_covers_wgs84"})
            manifest = json.loads(archive.read_text(encoding="utf-8"))
            data = Path(manifest["path"])
            self.assertEqual(manifest["sha256"], hashlib.sha256(data.read_bytes()).hexdigest())
            self.assertEqual(manifest["boundary_sha256"], hashlib.sha256(boundary.read_bytes()).hexdigest())
            self.assertEqual(manifest["schema_version"], 3)
            self.assertEqual(manifest["governorates"], ["EG-ALX"])
            self.assertEqual(manifest["records"], {"EG-ALX": 1})
            self.assertEqual(manifest["release"], "2026-11-13T21:22:20Z")
            self.assertEqual(manifest["license"], ["ODbL-1.0"])

    def test_cached_overture_replay_checks_scope_release_and_records(self):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            scope = ["EG-ALX", "EG-C"]
            boundary = directory / "geography.geojson"
            snapshot = "a" * 64
            boundary.write_text(json.dumps({"type": "FeatureCollection", "extract_sha256": snapshot,
                "features": [feature("EG-ALX", square(29, 29, 30, 31)), feature("EG-C", square(31, 29, 32, 31))]
                }), encoding="utf-8")
            payload = directory / "observations.ndjson"
            payload.write_text("\n".join(json.dumps({"region": code, "record": {"id": code, "longitude": lon, "latitude": 30}})
                                         for code, lon in zip(scope, (29.5, 31.5))) + "\n", encoding="utf-8")
            manifest_path = directory / "old.manifest.json"
            manifest = {"source": "overture", "country": "EG", "release": "2026-11-18.0",
                        "complete": True, "records": dict.fromkeys(scope, 1),
                        "url": "s3://overturemaps-us-west-2/release/2026-11-18.0/theme=places/type=place/",
                        "path": payload.name, "sha256": source.digest(payload), "boundary_path": boundary.name,
                        "boundary_sha256": source.digest(boundary)}
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "requested governorate"):
                source.SourceReplay(manifest_path, "overture", ["EG-GZ"], snapshot)
            replay = source.SourceReplay(manifest_path, "overture", ["EG-ALX"], snapshot)
            observations = []
            replay.stream(lambda *args: observations.append(args), Counter())
            self.assertEqual([item[2]["id"] for item in observations], ["EG-ALX"])
            manifest_path.write_text(json.dumps({**manifest, "release": "2026-11-18.1"}), encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "release"):
                source.SourceReplay(manifest_path, "overture", ["EG-ALX"], snapshot)
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            payload.write_text('{"tampered":true}\n', encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "checksum"):
                source.SourceReplay(manifest_path, "overture", ["EG-ALX"], snapshot)

    def test_geographic_report_distinguishes_nested_overlapping_and_deferred_areas(self):
        boundaries = [feature("EG-C", square(29, 29, 33, 33))]
        clipper = source.GovernorateClipper(boundaries, ["EG-C"])
        candidates = [
            {"object_type": "relation", "external_id": 1, "geometry": mapping(square(29, 29, 32, 32)), "reason": None},
            {"object_type": "relation", "external_id": 2, "geometry": mapping(square(30, 30, 31, 31)), "reason": None},
            {"object_type": "relation", "external_id": 3, "geometry": mapping(square(30, 30, 33, 33)), "reason": None},
            {"object_type": "relation", "external_id": 4, "geometry": mapping(square(32, 32, 34, 34)), "reason": None},
            {"object_type": "relation", "external_id": 5, "geometry": None, "reason": "invalid_area_geometry"},
        ]
        data = {"extract_sha256": "a" * 64, "issues": {}, "area_candidates": candidates}
        with tempfile.TemporaryDirectory() as temporary:
            report = source.geographic_report(data, clipper, Path(temporary) / "report.json")
            result = json.loads(report.read_text(encoding="utf-8"))
        self.assertIn({"governorate": "EG-C", "left": "relation/1", "right": "relation/2", "relation": "nested"},
                      result["area_boundary_relationships"])
        self.assertIn({"governorate": "EG-C", "left": "relation/1", "right": "relation/3", "relation": "overlap"},
                      result["area_boundary_relationships"])
        self.assertEqual(result["area_counts"]["EG-C"]["parent_governorate_does_not_cover_area"], 1)
        self.assertEqual(result["unscoped_areas"][0]["external_id"], 5)

    def test_legacy_osm_replay_requires_original_pbf_hash_and_exact_scope(self):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            fingerprint = "a" * 64
            boundary = directory / "old-boundary.geojson"
            boundary.write_text(json.dumps({"type": "FeatureCollection", "extract_sha256": fingerprint,
                "features": [feature("EG-C", square(29, 29, 30, 31))]}), encoding="utf-8")
            payload = directory / "old.ndjson"
            payload.write_text('{"region":"EG-C","record":{"id":123,"lon":29.5,"lat":30}}\n', encoding="utf-8")
            manifest_path = directory / "old.manifest.json"
            manifest_path.write_text(json.dumps({"source": "osm", "release": fingerprint,
                "complete": True, "records": {"EG-C": 1}, "url": source.OSM_URL,
                "path": payload.name, "sha256": source.digest(payload), "boundary_path": boundary.name,
                "boundary_sha256": source.digest(boundary)}), encoding="utf-8")
            replay = source.SourceReplay(manifest_path, "osm", ["EG-C"], fingerprint)
            observations = []
            replay.stream(lambda *args: observations.append(args), Counter())
            self.assertEqual([item[2]["id"] for item in observations], [123])
            with self.assertRaisesRegex(ValueError, "upstream checksum"):
                source.SourceReplay(manifest_path, "osm", ["EG-C"], "b" * 64)

    def test_osm_extraction_keeps_node_way_and_relation_identity(self):
        with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as temporary:
            directory = Path(temporary)
            fixture = directory / "venues.osm"
            fixture.write_text('''<osm version="0.6" generator="fixture">
                <node id="1" lon="29" lat="29" version="2" timestamp="2026-11-13T21:22:20Z">
                    <tag k="name:ar" v="شاطئ"/><tag k="natural" v="beach"/>
                </node>
                <node id="2" lon="31" lat="29" /><node id="3" lon="31" lat="31" />
                <node id="4" lon="29" lat="31" />
                <way id="10" version="3">
                    <nd ref="1"/><nd ref="2"/><nd ref="3"/><nd ref="4"/><nd ref="1"/>
                    <tag k="name" v="Grounds"/><tag k="leisure" v="park"/>
                </way>
                <relation id="20" version="4">
                    <member type="way" ref="10" role="outer"/>
                    <tag k="type" v="multipolygon"/><tag k="name:en" v="Gallery"/>
                    <tag k="tourism" v="gallery"/>
                </relation></osm>''', encoding="utf-8")
            observations = []
            source.osm_observations(fixture, lambda *args: observations.append(args), Counter(), directory)
            records = {record["type"]: record for _, _, record in observations}
            self.assertEqual({kind: record["id"] for kind, record in records.items()}, {"node": 1, "way": 10, "relation": 20})
            self.assertEqual(records["node"]["tags"], {"name:ar": "شاطئ", "natural": "beach"})
            self.assertEqual(records["node"]["timestamp"], "2026-11-13T21:22:20+00:00")
            self.assertNotIn("timestamp", records["way"])
            for kind in ("way", "relation"):
                self.assertTrue(square(29, 29, 31, 31).contains(Point(records[kind]["lon"], records[kind]["lat"])))

    def test_overture_geoparquet_query_preserves_socials_and_filters_disconnected_scope(self):
        import duckdb

        release = "2026-11-18.0"
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            parquet = directory / release / "theme=places/type=place/fixture.parquet"
            parquet.parent.mkdir(parents=True)
            with duckdb.connect() as db:
                try:
                    db.load_extension("spatial")
                    db.load_extension("httpfs")
                except duckdb.Error:
                    self.skipTest("The offline DuckDB Spatial and HTTPFS extensions are not installed")
                db.execute("""COPY (
                    SELECT id, struct_pack("primary" := 'Venue') AS names, NULL AS brand,
                      'restaurant' AS basic_category, struct_pack("primary" := 'restaurant') AS taxonomy,
                      0.99 AS confidence, [] AS addresses, [] AS phones, [] AS websites,
                      ['https://example.test/venue'] AS socials,
                      [struct_pack(dataset := 'Fixture', license := 'CC0-1.0')] AS sources,
                      'open' AS operating_status, 1 AS version,
                      ST_GeomFromText('POINT (' || lon || ' 30)') AS geometry,
                      struct_pack(xmin := lon, xmax := lon, ymin := 30, ymax := 30) AS bbox
                    FROM (VALUES ('alex', 29.5), ('between', 30.5), ('cairo', 31.5)) AS fixture(id,lon)
                ) TO ? (FORMAT PARQUET)""", [str(parquet)])
            boundaries = [feature("EG-ALX", square(29, 29, 30, 31)), feature("EG-C", square(31, 29, 32, 31))]
            clipper = source.GovernorateClipper(boundaries, ["EG-ALX", "EG-C"])
            observations = []
            report = Counter()
            with patch.object(source, "overture_data_paths", return_value=[str(parquet)]):
                source.overture_observations(release, clipper, lambda *args: observations.append(args), report, directory)
            self.assertEqual({row["id"] for _, _, row in observations}, {"alex", "cairo"})
            self.assertEqual(observations[0][2]["socials"], ["https://example.test/venue"])
            self.assertEqual(report["scanned"], 2)

    def test_stac_index_is_used_only_if_complete_and_release_scoped(self):
        release = "2026-11-18.0"
        prefix = source.source_url("overture", release)
        rows = [
            ("00001", "Feature", prefix + "part-00001-test.parquet", 28, 30, 29, 31),
            ("00002", "Feature", prefix + "part-00002-test.parquet", -30, -20, 29, 31),
            ("00003", "Feature", prefix + "part-00003-test.parquet", 32, 33, 30, 31),
        ]
        bounds = [(29, 29, 30, 31), (31, 29, 32, 31)]
        ids = {"00001", "00002", "00003"}
        self.assertEqual(source.select_overture_index_assets(rows, ids, release, bounds),
                         [rows[0][2], rows[2][2]])
        with self.assertRaisesRegex(ValueError, "complete Places item set"):
            source.select_overture_index_assets(rows[:-1], ids, release, bounds)
        rows[1] = (*rows[1][:2], "https://example.test/elsewhere.parquet", *rows[1][3:])
        with self.assertRaisesRegex(ValueError, "official release asset"):
            source.select_overture_index_assets(rows, ids, release, bounds)


if __name__ == "__main__":
    unittest.main()
