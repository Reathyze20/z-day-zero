"""Testy kopírování záznamů pokusů (tools/export_runs.py). Spuštění: python tools/run_tests.py"""
from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import export_runs as er  # noqa: E402


class Export(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        base = Path(self._tmp.name)
        self.src, self.dst = base / "src", base / "dst"
        self.src.mkdir()

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def test_copies_only_jsonl(self) -> None:
        (self.src / "2026-12-16_10-00-00.jsonl").write_text('{"t":0}\n', encoding="utf-8")
        (self.src / "jine.txt").write_text("x", encoding="utf-8")
        copied = er.export(self.src, self.dst)
        self.assertEqual([p.name for p in copied], ["2026-12-16_10-00-00.jsonl"])
        self.assertEqual((self.dst / "2026-12-16_10-00-00.jsonl").read_text(encoding="utf-8"), '{"t":0}\n')

    def test_skips_unchanged_and_recopies_grown(self) -> None:
        f = self.src / "2026-12-16_10-00-00.jsonl"
        f.write_text('{"t":0}\n', encoding="utf-8")
        er.export(self.src, self.dst)
        self.assertEqual(er.export(self.src, self.dst), [])
        f.write_text('{"t":0}\n{"t":1}\n', encoding="utf-8")
        self.assertEqual(len(er.export(self.src, self.dst)), 1)
        self.assertIn('"t":1', (self.dst / f.name).read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
