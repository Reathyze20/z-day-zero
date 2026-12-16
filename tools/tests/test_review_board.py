"""Testy review boardu (tools/review_board.py). Spuštění: python tools/run_tests.py"""
from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import review_board as rb  # noqa: E402

REFS = ["00_style_anchor.png", "domy_01.png", "sidliste_01.png", "infikovany_turnaround_01.png",
        "postava_zdrava_turnaround_01.png", "reathyze_x.png"]


class References(unittest.TestCase):
    def test_panelak_dostane_sidliste_a_kotvu(self):
        self.assertEqual(rb.references_for("panelak_8p", REFS), ["00_style_anchor.png", "sidliste_01.png"])

    def test_zombie_dostane_turnaround_infikovaneho(self):
        self.assertIn("infikovany_turnaround_01.png", rb.references_for("zombie_zakladni", REFS))

    def test_neznamy_asset_dostane_jen_kotvu(self):
        self.assertEqual(rb.references_for("lampa", REFS), ["00_style_anchor.png"])


class Verdicts(unittest.TestCase):
    def test_slouceni_pridava_a_maze(self):
        cur = {"items": {"asset/a": {"verdict": "approve", "note": "", "at": "x"}}}
        out = rb.merge_verdicts(cur, {"items": {"asset/b": {"verdict": "rework", "note": "střecha"},
                                                "asset/a": {"verdict": None, "note": ""}}}, "T")
        self.assertEqual(list(out["items"]), ["asset/b"])
        self.assertEqual(out["items"]["asset/b"]["note"], "střecha")

    def test_neplatne_polozky_se_zahodi(self):
        out = rb.merge_verdicts({}, {"items": {"../../etc": {"verdict": "approve"},
                                               "asset/x": {"verdict": "hack"}, "asset/y": "str"}}, "T")
        self.assertEqual(out["items"], {})

    def test_souhrn_radi_prepracovat_prvni(self):
        text = rb.summarize({"items": {"asset/a": {"verdict": "approve", "note": ""},
                                       "asset/b": {"verdict": "rework", "note": "moc ploché"}}})
        self.assertTrue(text.startswith("PŘEPRACOVAT: asset/b – moc ploché"))
        self.assertIn("SCHVÁLENO: asset/a", text)


class Collect(unittest.TestCase):
    def test_sebere_nahledy_a_screenshoty(self):
        with tempfile.TemporaryDirectory() as t:
            root = Path(t)
            for f in ("art/previews/panelak_8p.png", "docs/references/sidliste_01.png",
                      "docs/review/screenshots/arena.png", "docs/devlog/media/f12.jpg"):
                (root / f).parent.mkdir(parents=True, exist_ok=True)
                (root / f).write_bytes(b"x")
            items = rb.collect_items(root)
            self.assertEqual([i["id"] for i in items], ["asset/panelak_8p", "screenshot/arena", "screenshot/f12"])
            self.assertEqual(items[0]["refs"], ["../../docs/references/sidliste_01.png"])

    def test_html_obsahuje_tlacitka_a_poznamku(self):
        page = rb.render_html([{"id": "asset/a", "kind": "asset", "title": "a", "image": "../../x.png", "refs": []}],
                              {"items": {"asset/a": {"verdict": "rework", "note": "pozn"}}})
        for needle in ("Schválit", "Přepracovat", "pozn", 'data-id="asset/a"'):
            self.assertIn(needle, page)


if __name__ == "__main__":
    unittest.main()
