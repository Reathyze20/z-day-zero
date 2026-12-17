"""Vyhodnocení botů plochy šíření (tools/spread_bots.py)."""
from __future__ import annotations

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import spread_bots as sb  # noqa: E402


def res(bot: str, seed: int, **kw) -> dict:
    base = {"bot": bot, "seed": seed, "survived": True, "grabs": 0, "foreshadow": 30.0, "heard_to_passed": 100.0,
            "lured": 0, "pulled": 0, "max_nodes": 10, "phys_ms_p99": -1.0}
    base.update(kw)
    return base


class SpreadBotsTest(unittest.TestCase):
    def test_parse_result_takes_last_bot_line(self) -> None:
        out = 'x\n[bot] {"bot": "B1", "seed": 1}\n[bot] {"bot": "B1", "seed": 2}\n'
        self.assertEqual(sb.parse_result(out), {"bot": "B1", "seed": 2})
        self.assertIsNone(sb.parse_result("nic"))

    def test_evaluate_checks_goals(self) -> None:
        results = [res("B1", 1), res("B1", 2, survived=False), res("B2", 1, lured=4), res("B3", 1, phys_ms_p99=2.5, max_nodes=30)]
        ev = sb.evaluate(results)
        self.assertEqual(ev["b1_survived"], 1)
        self.assertTrue(ev["foreshadow_ok"])
        self.assertTrue(ev["b2_ok"])
        self.assertEqual(ev["b3_ms_p99"], 2.5)

    def test_short_foreshadow_fails(self) -> None:
        ev = sb.evaluate([res("B1", 1, foreshadow=12.0)])
        self.assertFalse(ev["foreshadow_ok"])

    def test_span_ignores_b3(self) -> None:
        ev = sb.evaluate([res("B1", 1), res("B3", 1, heard_to_passed=250.0)])
        self.assertEqual(ev["span_max"], 100.0)
        self.assertTrue(ev["span_ok"])

    def test_b1_pass_needs_head_and_member_close_in_every_seed(self) -> None:
        ok = [res("B1", s, head_min=12.0, member_min=15.0) for s in (1, 2)]
        self.assertTrue(sb.evaluate(ok)["b1_pass_ok"])
        far = ok + [res("B1", 3, head_min=12.0, member_min=26.0)]
        ev = sb.evaluate(far)
        self.assertEqual(ev["b1_passes"], 2)
        self.assertFalse(ev["b1_pass_ok"], "člen 26 m > 20 m: průchod nenastal")
        self.assertFalse(sb.evaluate([res("B1", 1, head_min=None, member_min=None)])["b1_pass_ok"])

    def test_b2_counts_only_valid_lures_four_of_five(self) -> None:
        # Platnost (kolo 2): v okamžiku hluku je ≥ 8 členů fronty v dosahu hluku (`noise_members`).
        runs = [res("B2", s, lured=3, noise_members=8, nodes_40=2) for s in (1, 2, 3, 4)] \
            + [res("B2", 5, lured=0, noise_members=9)]
        self.assertTrue(sb.evaluate(runs)["b2_ok"])
        runs[0] = res("B2", 1, lured=5, noise_members=7, nodes_40=20)  # neplatné: v dosahu hluku jen 7 členů
        ev = sb.evaluate(runs)
        self.assertEqual(ev["b2_valid"], 4)
        self.assertFalse(ev["b2_ok"])

    def test_foreshadow_counts_b1_b2_only(self) -> None:
        ev = sb.evaluate([res("B1", 1), res("B4", 1, foreshadow=5.0)])
        self.assertTrue(ev["foreshadow_ok"])

    def test_b4_circle_average_within_target_times_f_plus_minus_one(self) -> None:
        good = {"circle_avg": {"2": 3.6, "3": 4.2}, "f_player": 1.0, "circle_targets": {"2": 3.0, "3": 5.0}}
        bad = {"circle_avg": {"2": 1.5, "3": 4.2}, "f_player": 1.0, "circle_targets": {"2": 3.0, "3": 5.0}}
        thin = {"circle_avg": {"2": 1.4, "3": 2.4}, "f_player": 0.5, "circle_targets": {"2": 3.0, "3": 5.0}}
        self.assertTrue(sb.circle_ok(good))
        self.assertFalse(sb.circle_ok(bad), "chaos 1,5 < 3 − 1")
        self.assertTrue(sb.circle_ok(thin), "f 0,5: chaos 1,5 ± 1, padlá 2,5 ± 1")
        self.assertFalse(sb.circle_ok({"circle_avg": {"2": 3.0}, "f_player": 1.0, "circle_targets": {"2": 3.0, "3": 5.0}}),
                         "padlá nezměřená")
        ev = sb.evaluate([res("B4", s, **good) for s in (1, 2, 3, 4)] + [res("B4", 5, **bad)])
        self.assertEqual(ev["b4_circle"], 4)
        self.assertTrue(ev["b4_circle_ok"])

    def test_render_lists_every_run(self) -> None:
        results = [res("B1", 1), res("B2", 1)]
        text = sb.render(results, sb.evaluate(results))
        self.assertIn("| B1 | 1 |", text)
        self.assertIn("Kritéria", text)
        self.assertIn("Hlava / člen nejblíž m", text)
        self.assertIn("Uzlů fronty ve 40 m", text)


if __name__ == "__main__":
    unittest.main()


class ParseSeedsTest(unittest.TestCase):
    def test_parse_seeds_line(self) -> None:
        self.assertEqual(sb.parse_seeds("noise\n[seeds] [1,2,5,7,9]\n"), [1, 2, 5, 7, 9])
        self.assertIsNone(sb.parse_seeds("[bot] {}\n"))
