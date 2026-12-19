"""Testy HTML výstupu simulace šíření (tools/sim_spread.py). Samotná pravidla testuje Godot (test_spread.gd)."""
from __future__ import annotations

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import sim_spread as ss  # noqa: E402

RUN = {"seed": 1, "source": "z_1_0",
       "milestones": {"start_nervous": 54.0, "start_chaos": 197.0, "source_fall": 564.0, "front_start": 653.0,
                      "front_at_start_zone": 753.0, "front_at_home_zone": 753.0, "all_fallen": 924.0, "extra": 0},
       "events": [{"t": 564.0, "type": "state", "zone": "z_1_0", "state": 3},
                  {"t": 653.0, "type": "front_started", "from": "z_1_0", "to": "z_0_0"}],
       "series": {"z_0_0": [[0, 0.0, 0], [10, 0.1, 1]], "z_1_0": [[0, 0.35, 0], [10, 0.36, 1]]},
       "head": [[660.0, 150.0, 50.0], [670.0, 140.0, 50.0]]}
DATA = {"graph": "t", "start": "z_0_0", "minutes": 22.0, "runs": [RUN],
        "params": {"tune_spread_speed": 1.0, "tune_front_speed": 1.0},
        "zones": {"z_0_0": {"polygon": [[0, 0], [100, 0], [100, 100], [0, 100]], "center": [50, 50]},
                  "z_1_0": {"polygon": [[100, 0], [200, 0], [200, 100], [100, 100]], "center": [150, 50]}}}


class SimSpreadTest(unittest.TestCase):
    def test_milestones_are_checked_against_windows(self) -> None:
        rows = {r["key"]: r for r in ss.milestone_rows(DATA)}
        self.assertTrue(rows["source_fall"]["ok"])
        self.assertAlmostEqual(rows["source_fall"]["values"][0], 9.4)
        bad = {**DATA, "runs": [{**RUN, "milestones": {**RUN["milestones"], "source_fall": 300.0}}]}
        self.assertFalse({r["key"]: r for r in ss.milestone_rows(bad)}["source_fall"]["ok"])
        self.assertTrue(rows["front_at_home_zone"]["ok"], "12,6 min je v okně domova 12–18")
        old = {**DATA, "runs": [{**RUN, "milestones": {k: v for k, v in RUN["milestones"].items() if k != "front_at_home_zone"}}]}
        self.assertFalse({r["key"]: r for r in ss.milestone_rows(old)}["front_at_home_zone"]["ok"], "starý výstup bez domova")

    def test_html_contains_chart_and_route(self) -> None:
        page = ss.build_html(DATA, True)
        self.assertIn("<svg", page)
        self.assertIn("Seed 1", page)
        self.assertIn("polyline", page)


if __name__ == "__main__":
    unittest.main()
