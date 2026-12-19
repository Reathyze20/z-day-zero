"""Testy křivek odezvy pohybu (tools/feel_curves.py). Spuštění: python tools/run_tests.py"""
from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import feel_curves as fc  # noqa: E402

FIELDS = ["id", "x", "z", "yaw", "mode", "stamina", "item", "grabbed", "swinging"]


def header(**extra) -> dict:
    row = {"t": 0.0, "a": 1, "k": "run", "interval": 0.1, "player_fields": FIELDS}
    row.update(extra)
    return row


def sample(t: float, x: float, mode: str, z: float = 0.0, a: int = 1, grabbed: int = 0) -> dict:
    return {"t": round(t, 4), "a": a, "k": "s", "p": [[1, x, z, 0.0, mode, 100.0, None, grabbed, 0]], "z": [], "nb": []}


def track(speeds_modes: list[tuple[float, str]], t0: float = 0.0, x0: float = 0.0, a: int = 1) -> list[dict]:
    """Vzorky po 0,1 s podél osy x: (rychlost v intervalu před vzorkem m/s, režim ve vzorku)."""
    rows, t, x = [], t0, x0
    for i, (v, mode) in enumerate(speeds_modes):
        if i > 0:
            t += 0.1
            x += v * 0.1
        rows.append(sample(t, round(x, 4), mode, a=a))
    return rows


class Classify(unittest.TestCase):
    def test_transitions(self) -> None:
        self.assertEqual(fc.classify("stand", "walk"), "start_walk")
        self.assertEqual(fc.classify("stand_sneak", "sprint"), "start_sprint")
        self.assertEqual(fc.classify("walk", "sprint"), "sprint")
        self.assertEqual(fc.classify("sprint", "stand"), "stop_sprint")
        self.assertEqual(fc.classify("walk", "stand"), "stop_walk")
        self.assertIsNone(fc.classify("sprint", "walk"))
        self.assertIsNone(fc.classify("tired_run", "stand"))


class Points(unittest.TestCase):
    def test_velocity_from_positions_at_interval_middle(self) -> None:
        pts = fc.player_points([header()] + track([(0, "stand"), (3.0, "walk"), (3.0, "walk")]))
        self.assertEqual(len(pts), 2)
        self.assertAlmostEqual(pts[0].t, 0.05)
        self.assertAlmostEqual(pts[0].speed, 3.0)
        self.assertEqual((pts[0].prev_mode, pts[0].mode), ("stand", "walk"))
        self.assertTrue(all(p.ok for p in pts))

    def test_attempt_boundary_teleport_grab_and_vault_are_invalid(self) -> None:
        rows = [header(), sample(0.0, 0.0, "walk"), sample(0.1, 0.3, "walk", a=2),  # nový pokus
                sample(0.2, 5.0, "walk", a=2),  # teleport 47 m/s
                sample(0.3, 5.3, "walk", a=2, grabbed=1),  # chycený
                sample(0.4, 5.6, "walk", a=2), {"t": 0.45, "a": 2, "k": "vault", "pid": 1},
                sample(0.5, 5.9, "walk", a=2), sample(1.4, 6.2, "walk", a=2),  # do 1,35 s přeskok
                sample(1.5, 6.5, "walk", a=2)]
        oks = [p.ok for p in fc.player_points(rows)]
        self.assertEqual(oks, [False, False, False, False, False, False, True])

    def test_cruise_speed_percentile_and_default(self) -> None:
        pts = fc.player_points([header()] + track([(0, "walk")] + [(3.4, "walk")] * 20))
        cruise = fc.cruise_speeds(pts)
        self.assertAlmostEqual(cruise["walk"], 3.4, places=6)
        self.assertEqual(cruise["sprint"], fc.DEFAULT_SPEEDS["sprint"])


class Metrics(unittest.TestCase):
    def test_time_to_reach_interpolates(self) -> None:
        curve = [(-0.1, 0.0), (0.0, 1.0), (0.1, 3.0), (0.2, 3.5)]
        self.assertAlmostEqual(fc.time_to_reach(curve, 2.0), 0.05)
        self.assertEqual(fc.time_to_reach(curve, 0.5), 0.0)  # už v čase 0 nad
        self.assertIsNone(fc.time_to_reach(curve, 4.0))

    def test_time_to_drop(self) -> None:
        self.assertAlmostEqual(fc.time_to_drop([(0.0, 3.0), (0.1, 1.0), (0.2, 0.0)], 0.5), 0.15)

    def test_distance_counts_only_after_zero_until_rest(self) -> None:
        spans = [(-0.15, -0.05, 3.0), (-0.05, 0.05, 2.0), (0.05, 0.15, 1.0), (0.15, 0.25, 0.0), (0.25, 0.35, 9.0)]
        self.assertAlmostEqual(fc.distance_after(spans), 2.0 * 0.05 + 1.0 * 0.1)
        self.assertIsNone(fc.distance_after([(0.0, 0.1, 2.0)]))

    def test_aggregate_mean_median_and_count(self) -> None:
        a = [(0.0, 0.0), (0.1, 3.0)]
        b = [(0.0, 1.0), (0.1, 2.0), (0.2, 2.0)]
        c = [(0.0, 2.0), (0.1, 4.0)]
        agg = fc.aggregate([a, b, c], [0.0, 0.05, 0.2])
        self.assertEqual([x["n"] for x in agg], [3, 3, 1])
        self.assertAlmostEqual(agg[0]["mean"], 1.0)
        self.assertAlmostEqual(agg[1]["median"], 1.5)  # 1.5, 1.5, 3.0
        self.assertAlmostEqual(agg[2]["mean"], 2.0)

    def test_verdict_bounds(self) -> None:
        self.assertIn("okamžitá", fc.verdict(0.1))
        self.assertIn("korekčního", fc.verdict(0.2))
        self.assertIn("nad 240", fc.verdict(0.3))


class Detect(unittest.TestCase):
    def test_start_and_stop_from_full_walk(self) -> None:
        moves = [(0, "stand")] * 4 + [(2.0, "walk"), (3.5, "walk")] + [(3.5, "walk")] * 12 \
            + [(1.5, "stand"), (0.0, "stand"), (0.0, "stand")]
        events, cruise = fc.detect([header()] + track(moves), "g")
        kinds = [e.kind for e in events]
        self.assertEqual(kinds, ["start_walk", "stop_walk"])
        start, stop = events
        self.assertAlmostEqual(start.t, 0.35)  # střed intervalu se změnou stand → walk
        self.assertEqual(start.curve[0], (-0.3, 0.0))
        # 90 % z 3,5 = 3,15: mezi 2,0 v čase 0 a 3,5 v 0,1 s.
        self.assertAlmostEqual(fc.time_to_reach(start.curve, 0.9 * start.target), 0.1 * 1.15 / 1.5)
        self.assertAlmostEqual(fc.distance_after(stop.spans), 1.5 * 0.05)

    def test_short_tap_stop_and_slow_sprint_are_skipped(self) -> None:
        moves = [(0, "walk")] + [(3.5, "walk")] * 12 + [(0.5, "walk"), (0.0, "stand"), (0.6, "walk"),
                                                      (0.6, "sprint"), (5.0, "sprint")]
        kinds = [e.kind for e in fc.detect([header()] + track(moves), "g")[0]]
        self.assertNotIn("stop_walk", kinds)
        self.assertNotIn("sprint", kinds)

    def test_turn_signed_speed_along_new_direction(self) -> None:
        moves = [(0, "walk")] + [(3.5, "walk")] * 6 + [(-1.5, "walk"), (-3.4, "walk"), (-3.5, "walk"), (-3.5, "walk")]
        turns = [e for e in fc.detect([header()] + track(moves), "g")[0] if e.kind == "turn"]
        self.assertEqual(len(turns), 1)
        turn = turns[0]
        self.assertAlmostEqual(turn.t, 0.6)
        self.assertAlmostEqual(turn.curve[0][1], -3.5)
        self.assertGreater(fc.time_to_reach(turn.curve, 0.9 * turn.target), 0.0)

    def test_preset_groups_by_attempt(self) -> None:
        rows = [header(), {"t": 0.0, "a": 1, "k": "attempt", "preset": "P1.json"}]
        rows += track([(0, "stand")] * 3 + [(3.5, "walk")] * 3)
        rows.append({"t": 1.0, "a": 2, "k": "attempt", "tune": {"Player.tune_accel": 65.0}})
        rows += track([(0, "stand")] * 3 + [(3.5, "walk")] * 3, t0=1.0, a=2)
        events, _ = fc.detect(rows, "záznam")
        self.assertEqual([e.group for e in events], ["P1", "accel=65"])
        self.assertTrue(fc.has_preset(rows))
        self.assertFalse(fc.has_preset([header()]))


class Html(unittest.TestCase):
    def test_compare_writes_svg_with_both_files_and_thresholds(self) -> None:
        moves = [(0, "stand")] * 4 + [(2.0, "walk")] + [(3.5, "walk")] * 12 + [(1.0, "stand"), (0.0, "stand")]
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            paths = []
            for name in ("a", "b"):
                path = base / f"{name}.jsonl"
                path.write_text("\n".join(fc.json.dumps(r) for r in [header()] + track(moves)) + "\n", encoding="utf-8")
                paths.append(path)
            out, summary, _ = fc.build(paths, base / "out" / "a__vs__b.html")
            text = out.read_text(encoding="utf-8")
        self.assertEqual(sorted(summary), [("start_walk", "a"), ("start_walk", "b"), ("stop_walk", "a"), ("stop_walk", "b")])
        self.assertIn("<svg", text)
        self.assertIn(">100 ms<", text)
        self.assertIn(">240 ms<", text)
        self.assertNotIn("http://cdn", text)


if __name__ == "__main__":
    unittest.main()
