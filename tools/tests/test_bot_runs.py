"""Testy spouštěče botů (tools/bot_runs.py), jen čisté části bez Godotu. Spuštění: python tools/run_tests.py"""
from __future__ import annotations

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import bot_runs as br  # noqa: E402

CATALOG = {"scenarios": [{"id": "H1", "name": "pillar_walk", "limit": 20, "steps": []},
                         {"id": "H2", "name": "car_walk", "limit": 30, "steps": []}]}


class Select(unittest.TestCase):
    def test_all_keeps_catalog_order(self):
        self.assertEqual([s["name"] for s in br.select_scenarios(CATALOG, "all")], ["pillar_walk", "car_walk"])

    def test_by_name_or_id(self):
        self.assertEqual([s["id"] for s in br.select_scenarios(CATALOG, "car_walk")], ["H2"])
        self.assertEqual([s["name"] for s in br.select_scenarios(CATALOG, "h1,H2")], ["pillar_walk", "car_walk"])

    def test_family_id_selects_variants(self):
        catalog = {"scenarios": [{"id": "P1", "name": "a"}, {"id": "P6a", "name": "b"},
                                 {"id": "P6b", "name": "c"}, {"id": "P60", "name": "d"}]}
        self.assertEqual([s["id"] for s in br.select_scenarios(catalog, "p6")], ["P6a", "P6b"])
        self.assertEqual([s["id"] for s in br.select_scenarios(catalog, "P1")], ["P1"])

    def test_unknown_name_exits(self):
        with self.assertRaises(SystemExit):
            br.select_scenarios(CATALOG, "nic")


class Command(unittest.TestCase):
    def test_godot_command_runs_bot_headless_with_fixed_fps(self):
        cmd = br.godot_command("godot.exe", Path("C:/hra"), "car_walk", 5, 1000, Path("C:/out/car_walk"))
        self.assertEqual(cmd[:6], ["godot.exe", "--headless", "--fixed-fps", "60", "--path", str(Path("C:/hra"))])
        self.assertIn("res://tests/bot_runner.gd", cmd)
        self.assertEqual(cmd[cmd.index("--") + 1:], ["--scenario=car_walk", "--repeat=5", "--seed=1000",
                                                     "--out=" + Path("C:/out/car_walk").as_posix()])

    def test_godot_command_passes_tune_overrides(self):
        cmd = br.godot_command("godot.exe", Path("C:/hra"), "peri_walk", 5, 1000, Path("C:/out"),
                               ["tune_peripheral_range=0", "tune_alert_cooldown=3"])
        self.assertEqual(cmd[-2:], ["--tune=tune_peripheral_range=0", "--tune=tune_alert_cooldown=3"])

    def test_timeout_scales_with_limit_and_repeats(self):
        self.assertEqual(br.timeout_for({"limit": 20}, 5), 60 + 5 * 20 * 3)


if __name__ == "__main__":
    unittest.main()
