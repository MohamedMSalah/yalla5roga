import sys
from pathlib import Path
import tempfile
import unittest
import duckdb

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
from places_evidence import all_the_places, foursquare, wikidata


class EvidenceTests(unittest.TestCase):
    def test_wikidata_preserves_longitude_first_and_rejects_bad_ids(self):
        row = {"item": {"value": "http://www.wikidata.org/entity/Q33506"},
               "point": {"value": "Point(31.1 30.2)"}}
        data = {"results": {"bindings": [row]}}
        self.assertEqual(next(wikidata(data))[:3], ("Q33506", 31.1, 30.2))
        row["item"]["value"] = "unknown"
        with self.assertRaises(ValueError):
            next(wikidata(data))

    def test_atp_provenance_and_rights(self):
        spider = "dominos_pizza_eg"
        data = {"dataset_attributes": {"@spider": spider, "spider:robots_txt": "ignored"},
                "features": [{"id": "id", "geometry": {"type": "Point", "coordinates": [31, 30]}}]}
        self.assertEqual(next(all_the_places(data, spider))[-1], "rights_review")
        with self.assertRaises(ValueError):
            next(all_the_places(data, "mcdonalds_eg"))

    def test_foursquare_filters_country_and_preserves_closure(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "test.parquet"
            with duckdb.connect() as db:
                db.execute("""COPY (SELECT country, country AS fsq_place_id, NULL AS longitude, NULL AS latitude,
                  NULL AS name, [] AS fsq_category_labels, DATE '2020-01-01' AS date_closed
                  FROM (VALUES ('EG'),('FR')) t(country)) TO ? (FORMAT parquet)""", [str(path)])
            rows = list(foursquare(path))
            self.assertEqual(len(rows), 1)
            self.assertEqual((rows[0][0], rows[0][-1]), ("EG", "closure_evidence"))
