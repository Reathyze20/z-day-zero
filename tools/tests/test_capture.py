"""Testy tools/capture.py (jen čistá logika a převod na GIF). Spuštění: python tools/run_tests.py"""
from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import capture as cap  # noqa: E402


class Frames(unittest.TestCase):
    def test_snimky_se_radi_podle_cisla_ne_textu(self):
        with tempfile.TemporaryDirectory() as t:
            for n in (10, 2, 1):
                (Path(t) / f"frame_{n:04d}.png").write_bytes(b"x")
            self.assertEqual([p.name for p in cap.frame_files(Path(t))],
                             ["frame_0001.png", "frame_0002.png", "frame_0010.png"])

    def test_nejnovejsi_zaznam(self):
        with tempfile.TemporaryDirectory() as t:
            self.assertIsNone(cap.newest_recording(Path(t)))
            a, b = Path(t) / "a", Path(t) / "b"
            a.mkdir()
            b.mkdir()
            import os
            os.utime(a, (1, 1))
            self.assertEqual(cap.newest_recording(Path(t)), b)

    def test_delka_snimku(self):
        self.assertEqual(cap.frame_duration_ms(10), 100)
        self.assertEqual(cap.frame_duration_ms(100), 20)


class Gif(unittest.TestCase):
    def test_gif_se_vyrobi_ze_snimku(self):
        from PIL import Image
        with tempfile.TemporaryDirectory() as t:
            d = Path(t)
            for n, color in enumerate(((255, 0, 0), (0, 255, 0)), start=1):
                Image.new("RGB", (40, 20), color).save(d / f"frame_{n:04d}.png")
            out = d / "x.gif"
            self.assertEqual(cap.make_gif(d, out, fps=10), 2)
            with Image.open(out) as g:
                self.assertEqual(g.n_frames, 2)


if __name__ == "__main__":
    unittest.main()
