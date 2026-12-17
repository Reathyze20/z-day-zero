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


class Check(unittest.TestCase):
    def test_nedobehla(self):
        self.assertEqual(smoke_test._check("x", None, None), 1)

    def test_chybi_znacka_areny(self):
        self.assertEqual(smoke_test._check("aréna", (0, "[scénář 1] Od začátku\n"), smoke_test.OK_MARKER), 1)

    def test_hlavni_scena_bez_znacky_je_ok(self):
        self.assertEqual(smoke_test._check("hlavní scéna", (0, "[hřiště 1] rozestavení 1\n"), None), 0)

    def test_chyba_v_logu(self):
        self.assertEqual(smoke_test._check("x", (0, "ERROR: boom\n[smoke] ok\n"), smoke_test.OK_MARKER), 1)


if __name__ == "__main__":
    unittest.main()
