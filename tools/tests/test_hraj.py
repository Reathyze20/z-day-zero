"""Testy tools/hraj.py (notifikace). Spuštění: python tools/run_tests.py"""
from __future__ import annotations

import base64
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import hraj  # noqa: E402


class Toast(unittest.TestCase):
    def test_skript_obsahuje_escapovany_text(self):
        s = hraj.toast_script("Z Day Zero", "a < b & 'c'")
        self.assertIn("a &lt; b &amp; ''c''", s)
        self.assertIn("CreateToastNotifier", s)

    def test_encoded_je_utf16_base64_s_diakritikou(self):
        enc = hraj.encoded("Připraveno ke hraní")
        self.assertEqual(base64.b64decode(enc).decode("utf-16-le"), "Připraveno ke hraní")


if __name__ == "__main__":
    unittest.main()
