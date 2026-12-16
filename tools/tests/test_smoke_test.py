"""Testy tools/smoke_test.py (jen čtení logu Godotu). Spuštění: python tools/run_tests.py"""
from __future__ import annotations

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import smoke_test  # noqa: E402


class FindErrors(unittest.TestCase):
    def test_chyba_skriptu_i_s_radkem_at(self):
        log = ("[scénář 3] Soused se promění\n"
               "SCRIPT ERROR: Invalid call. Nonexistent function 'x'\n"
               "   at: apply (res://scenes/debug/scenario_menu.gd:73)\n"
               "[smoke] ok: 5 scénářů\n")
        self.assertEqual(smoke_test.find_errors(log), [
            "SCRIPT ERROR: Invalid call. Nonexistent function 'x'",
            "   at: apply (res://scenes/debug/scenario_menu.gd:73)",
        ])

    def test_chyba_enginu(self):
        self.assertEqual(len(smoke_test.find_errors("ERROR: Condition failed\n")), 1)

    def test_cisty_log_nema_chyby(self):
        log = "[pokus 1] přerušen resetem\n[scénář 1] Od začátku\nERRORS jsou jen slovo uprostřed\n[smoke] ok\n"
        self.assertEqual(smoke_test.find_errors(log), [])


if __name__ == "__main__":
    unittest.main()
