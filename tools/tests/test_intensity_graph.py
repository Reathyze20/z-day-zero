"""Graf intenzity ze záznamu pokusů (tools/intensity_graph.py)."""
from __future__ import annotations

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import intensity_graph as ig  # noqa: E402

ROWS = [
    {"t": 1.0, "a": 0, "k": "intensity", "i": 0.1, "phase": 0},
    {"t": 2.0, "a": 0, "k": "intensity", "i": 0.8, "phase": 1},
    {"t": 3.0, "a": 0, "k": "front_heard_at"},
    {"t": 33.0, "a": 0, "k": "front_at_street"},
    {"t": 40.0, "a": 0, "k": "zone_state", "zone": "z_1_0", "state": 2},
]


class IntensityGraphTest(unittest.TestCase):
    def test_series_collects_points_marks_and_zones(self) -> None:
        d = ig.series(ROWS)
        self.assertEqual(d["points"], [[1.0, 0.1, 0], [2.0, 0.8, 1]])
        self.assertEqual(d["marks"]["front_heard_at"], [3.0])
        self.assertEqual(d["zones"], [[40.0, "z_1_0", 2]])

    def test_foreshadow_is_street_minus_heard(self) -> None:
        self.assertEqual(ig.foreshadow_seconds(ig.series(ROWS)), 30.0)
        self.assertIsNone(ig.foreshadow_seconds(ig.series(ROWS[:2])))

    def test_html_contains_svg_and_note(self) -> None:
        page = ig.render_html("beh", ig.series(ROWS))
        self.assertIn("<svg", page)
        self.assertIn("předzvěst: 30 s", page)

    def test_empty_record_does_not_crash(self) -> None:
        self.assertIn("nemá řádky", ig.render_svg(ig.series([])))


if __name__ == "__main__":
    unittest.main()
