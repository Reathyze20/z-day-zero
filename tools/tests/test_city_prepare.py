"""Testy přípravy souboru města (tools/prepare_city.py) na malých syntetických datech, bez sítě.
Spuštění: python tools/run_tests.py"""
from __future__ import annotations

import gzip
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import prepare_city as pc  # noqa: E402


def rect(x0: float, y0: float, x1: float, y1: float) -> list:
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def ruian(kod: int, ring: list, byty: int | None = None, podlazi: int | None = None, type_: str = "rodinny_dum") -> dict:
    return {"kod": kod, "ring": ring, "byty": byty, "podlazi": podlazi, "type": type_}


def proj(lat: float, lon: float) -> tuple:
    # Testovací projekce: lon → x, lat → y (1 stupeň = 1 m).
    return lon, lat


def way(wid: int, coords: list, tags: dict, nodes: list | None = None) -> dict:
    return {"type": "way", "id": wid, "tags": tags, "nodes": nodes or [],
            "geometry": [{"lat": y, "lon": x} for x, y in coords]}


class PairRuian(unittest.TestCase):
    def test_pairs_by_centroid_inside_and_sums_flats(self) -> None:
        osm = [rect(0, 0, 20, 10), rect(100, 100, 110, 110)]
        data = [ruian(1, rect(0, 0, 14, 10), byty=3, podlazi=2), ruian(2, rect(15, 0, 20, 10), byty=1),
                ruian(3, rect(300, 300, 310, 310))]
        pairs = pc.pair_ruian(osm, data)
        self.assertEqual(pairs[0]["kod"], 1)  # větší půdorys = hlavní stavba
        self.assertEqual(pairs[0]["byty"], 4)
        self.assertIsNone(pairs[1])


class Doors(unittest.TestCase):
    def test_door_faces_nearest_street(self) -> None:
        streets = pc.SegmentIndex([[(-50, 20), (50, 20)]])  # ulice jižně (+y) od domu
        doors = pc.door_slots(rect(0, 0, 10, 8), streets, [])
        self.assertEqual(len(doors), 4)
        x, y, nx, ny = doors
        self.assertAlmostEqual(y, 8)
        self.assertAlmostEqual(x, 5)
        self.assertAlmostEqual((nx, ny), (0, 1))

    def test_osm_entrance_has_priority(self) -> None:
        streets = pc.SegmentIndex([[(-50, 20), (50, 20)]])
        doors = pc.door_slots(rect(0, 0, 10, 8), streets, [(10.5, 3.0)])
        self.assertEqual(doors, [10.0, 3.0, 1.0, 0.0])

    def test_big_building_gets_second_door_elsewhere(self) -> None:
        streets = pc.SegmentIndex([[(-50, 40), (50, 40)]])
        doors = pc.door_slots(rect(0, 0, 30, 20), streets, [])
        self.assertEqual(len(doors), 8)
        self.assertLess(doors[2] * doors[6] + doors[3] * doors[7], 0.5)

    def test_clockwise_ring_has_outward_normal(self) -> None:
        streets = pc.SegmentIndex([[(-50, 20), (50, 20)]])
        doors = pc.door_slots(rect(0, 0, 10, 8)[::-1], streets, [])
        self.assertAlmostEqual((doors[2], doors[3]), (0, 1))


class StreetsAndCenters(unittest.TestCase):
    def test_crossing_is_shared_node_of_two_streets(self) -> None:
        streets = [{"cls": "residential", "nodes": [1, 2, 3], "pts": [(0, 0), (10, 0), (20, 0)]},
                   {"cls": "residential", "nodes": [4, 2], "pts": [(10, 10), (10, 0)]},
                   {"cls": "footway", "nodes": [3, 5], "pts": [(20, 0), (20, 10)]}]
        self.assertEqual(pc.crossings(streets), [(10, 0)])

    def test_centers_need_buildings_and_landmark(self) -> None:
        cents = [(float(x), 0.0) for x in range(-100, 100, 4)]  # 50 budov kolem počátku
        marks = [{"kind": "church", "pts": [(0.0, 0.0)]}]
        got = pc.candidate_centers((-300, -300, 300, 300), cents, marks, slice_size=400, step=50, min_buildings=40)
        self.assertIn((0, 0), got)
        self.assertTrue(all(abs(x) <= 100 and abs(y) <= 100 for x, y in got))
        self.assertEqual(pc.candidate_centers((-300, -300, 300, 300), cents, [], 400, 50, 40), [])


class BuildCity(unittest.TestCase):
    def elements(self) -> list:
        return [
            way(1, rect(0, 0, 10, 8) + [(0, 0)], {"building": "house"}),
            way(2, rect(30, 0, 40, 8) + [(30, 0)], {"building": "church", "name": "Kostel"}),
            way(3, rect(60, 0, 62, 2) + [(60, 0)], {"building": "shed"}),  # 4 m² < min_area
            way(4, [(-50, 20), (100, 20)], {"highway": "residential", "name": "Hlavní"}, [10, 11]),
            way(5, [(0, -10), (20, -10)], {"barrier": "fence"}, [20, 21, 22]),
            {"type": "node", "id": 21, "lat": -10, "lon": 10, "tags": {"barrier": "gate"}},
            way(6, rect(-40, -40, -20, -20) + [(-40, -40)], {"amenity": "parking"}),
        ]

    def test_city_record_from_osm_and_ruian(self) -> None:
        parsed = pc.parse_osm(self.elements(), proj)
        meta = {"city": "test", "name": "Test", "origin": (0.0, 0.0)}
        city = pc.build_city(parsed, [ruian(7, rect(1, 1, 9, 7), byty=2, podlazi=1)], meta)
        self.assertEqual(city["format"], 1)
        self.assertEqual([b["osm_id"] for b in city["buildings"]], ["w1", "w2"])
        house, church = city["buildings"]
        self.assertEqual((house["ruian"], house["type"], house["floors"], house["flats"]), (7, "rodinny_dum", 1, 2))
        self.assertEqual(church["type"], "kostel")
        self.assertEqual(church["name"], "Kostel")
        self.assertEqual(house["doors"][:4], [5.0, 8.0, 0.0, 1.0])
        self.assertEqual(city["tiles"], {"0,0": [0, 1]})
        self.assertEqual(city["streets"][0]["w"], 6)
        kinds = sorted(b["kind"] for b in city["barriers"])
        self.assertEqual(kinds, ["fence", "gate"])
        gate = next(b for b in city["barriers"] if b["kind"] == "gate")
        self.assertEqual(gate["pts"], [9.4, -10.0, 10.6, -10.0])
        self.assertEqual(city["areas"][0]["kind"], "parking")
        self.assertIn("church", [m["kind"] for m in city["landmarks"]])
        self.assertIn("OpenStreetMap", city["attribution"])

    def test_written_file_is_deterministic(self) -> None:
        parsed = pc.parse_osm(self.elements(), proj)
        meta = {"city": "test", "name": "Test", "origin": (0.0, 0.0)}
        with tempfile.TemporaryDirectory() as tmp:
            a, b = Path(tmp) / "a.gz", Path(tmp) / "b.gz"
            pc.write_city(a, pc.build_city(parsed, [], meta))
            pc.write_city(b, pc.build_city(pc.parse_osm(self.elements()[::-1], proj), [], meta))
            self.assertEqual(a.read_bytes(), b.read_bytes())
            self.assertEqual(json.loads(gzip.decompress(a.read_bytes()))["city"], "test")

    def test_resolve_city_by_name_code_or_center(self) -> None:
        self.assertEqual(pc.resolve_city("Dobříš", None, None)["city"], "dobris")
        self.assertEqual(pc.resolve_city("540153", None, None)["city"], "dobris")
        other = pc.resolve_city("Příbram", "49.69,14.01", 900)
        self.assertEqual((other["city"], other["radius"]), ("pribram", 900))
        with self.assertRaises(SystemExit):
            pc.resolve_city("Příbram", None, None)


if __name__ == "__main__":
    unittest.main()
