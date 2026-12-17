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

    def test_render_lists_every_run(self) -> None:
        results = [res("B1", 1), res("B2", 1)]
        text = sb.render(results, sb.evaluate(results))
        self.assertIn("| B1 | 1 |", text)
        self.assertIn("Kritéria", text)


if __name__ == "__main__":
    unittest.main()
