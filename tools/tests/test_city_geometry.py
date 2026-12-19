"""Testy geometrie přípravy města (tools/city_geometry.py). Spuštění: python tools/run_tests.py"""
from __future__ import annotations

import math
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import city_geometry as cg  # noqa: E402


def rotated(ring: list, deg: float) -> list:
    a = math.radians(deg)
    return [(x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a)) for x, y in ring]


def right_angles(ring: list) -> bool:
    n = len(ring)
    for i in range(n):
        a, b, c = ring[i - 1], ring[i], ring[(i + 1) % n]
        u = (b[0] - a[0], b[1] - a[1])
        v = (c[0] - b[0], c[1] - b[1])
        cos = (u[0] * v[0] + u[1] * v[1]) / (math.hypot(*u) * math.hypot(*v))
        if abs(cos) > 1e-6:
            return False
    return True


class CityGeometryTest(unittest.TestCase):
    def test_rectangle_stays_rectangle(self) -> None:
        ring = [(0, 0), (10, 0), (10, 6), (0, 6), (0, 0)]
        out = cg.rectilinear(ring, 0.5)
        self.assertEqual(len(out), 4)
        self.assertAlmostEqual(cg.area(out), 60.0, places=6)

    def test_noisy_l_shape_becomes_right_angled_l(self) -> None:
        # L-tvar se šumem měření a zbytečným bodem uprostřed hrany, natočený o 23°.
        l_shape = [(0, 0), (12, 0.1), (12, 5), (5.1, 5), (5, 10), (0.05, 10), (0, 5)]
        out = cg.rectilinear(rotated(l_shape, 23), 0.5)
        self.assertEqual(len(out), 6)
        self.assertTrue(right_angles(out))
        self.assertAlmostEqual(cg.area(out), cg.area(l_shape), delta=2.0)

    def test_small_jog_below_tolerance_disappears(self) -> None:
        # Výstupek 0,3 m na dlouhé stěně zmizí s tolerancí 0,5 m.
        ring = [(0, 0), (6, 0), (6, 0.3), (12, 0.3), (12, 8), (0, 8)]
        out = cg.rectilinear(ring, 0.5)
        self.assertEqual(len(out), 4)

    def test_no_edge_shorter_than_tolerance(self) -> None:
        # Skutečný půdorys z Dobříše (w52614346): po sloučení běhů zůstávala hrana 0,07 m.
        ring = [(9.74, -6.05), (7.94, -3.4), (7.73, 1.02), (7.66, 4.23), (4.93, 4.23), (6.0, -2.3),
                (4.93, -3.4), (8.15, -7.44)]
        out = cg.rectilinear(ring, 0.5)
        n = len(out)
        self.assertGreater(min(math.dist(out[i], out[(i + 1) % n]) for i in range(n)), 0.5)
        self.assertTrue(right_angles(out))

    def test_irregular_shape_falls_back_to_rectangle(self) -> None:
        circle = [(5 * math.cos(i / 20 * math.tau), 5 * math.sin(i / 20 * math.tau)) for i in range(20)]
        out = cg.rectilinear(circle, 0.5)
        self.assertTrue(right_angles(out))
        self.assertGreaterEqual(len(out), 4)

    def test_point_in_ring_and_centroid(self) -> None:
        ring = [(0, 0), (4, 0), (4, 2), (0, 2)]
        self.assertTrue(cg.point_in_ring((1, 1), ring))
        self.assertFalse(cg.point_in_ring((5, 1), ring))
        cx, cy = cg.centroid(ring)
        self.assertAlmostEqual(cx, 2.0)
        self.assertAlmostEqual(cy, 1.0)

    def test_tile_and_flat(self) -> None:
        self.assertEqual(cg.tile_of((-0.5, 150.0), 100), (-1, 1))
        self.assertEqual(cg.flat([(1.234, -2.0)]), [1.2, -2.0])

    def test_is_simple_detects_bow_tie(self) -> None:
        self.assertFalse(cg.is_simple([(0, 0), (2, 2), (2, 0), (0, 2)]))
        self.assertTrue(cg.is_simple([(0, 0), (2, 0), (2, 2), (0, 2)]))


if __name__ == "__main__":
    unittest.main()
