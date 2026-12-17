"""Testy 2D plánu úrovně (tools/level_plan.py). Spuštění: python tools/run_tests.py"""
from __future__ import annotations

import copy
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import level_plan as lp  # noqa: E402

PLAN = {
    "name": "t", "size": [100, 60],
    "zones": [{"id": "z1", "name": "A", "rect": [-50, -30, 50, 60], "spread_order": 1},
              {"id": "z2", "name": "B", "rect": [0, -30, 50, 60], "spread_order": 2}],
    "passages": [{"id": "p1", "name": "ulice", "from": [-40, 0], "to": [40, 0], "width": 6}],
    "buildings": [{"id": "b1", "name": "Dům", "rect": [10, 10, 10, 10], "access": "locked", "loot": 2}],
    "loot": [{"id": "l1", "at": [0, 5], "kind": "jídlo"}],
    "player_start": {"at": [-20, 0]},
    "first_turn": [{"id": "t1", "at": [30, 0]}],
}


def bad(**kw) -> dict:
    p = copy.deepcopy(PLAN)
    p.update(kw)
    return p


class Validate(unittest.TestCase):
    def test_platny_plan_nema_chyby(self):
        self.assertEqual(lp.validate(PLAN), [])

    def test_chybi_start_a_prvni_promena(self):
        p = copy.deepcopy(PLAN)
        del p["player_start"]
        p["first_turn"] = []
        errs = lp.validate(p)
        self.assertTrue(any("player_start" in e for e in errs))
        self.assertTrue(any("first_turn" in e for e in errs))

    def test_duplicitni_id_a_spread_order(self):
        p = bad(loot=[{"id": "z1", "at": [0, 0]}])
        p["zones"][1]["spread_order"] = 1
        errs = lp.validate(p)
        self.assertTrue(any("duplicitní id 'z1'" in e for e in errs))
        self.assertTrue(any("spread_order" in e for e in errs))

    def test_mimo_plochu(self):
        p = copy.deepcopy(PLAN)
        p["buildings"][0]["rect"] = [45, 25, 10, 10]
        self.assertTrue(any("mimo plochu" in e for e in lp.validate(p)))

    def test_start_v_zamcene_budove(self):
        p = copy.deepcopy(PLAN)
        p["player_start"]["at"] = [15, 15]
        self.assertTrue(any("zamčené budovy" in e for e in lp.validate(p)))

    def test_neplatny_access(self):
        p = copy.deepcopy(PLAN)
        p["buildings"][0]["access"] = "asi"
        self.assertTrue(any("access" in e for e in lp.validate(p)))

    def test_bod_scenare_se_kontroluje_a_kresli(self):
        p = copy.deepcopy(PLAN)
        p["markers"] = [{"id": "m1", "at": [-45, -25], "note": "kousač vybíhá"}]
        self.assertEqual(lp.validate(p), [])
        self.assertIn("kousač vybíhá", lp.render_svg(p))
        p["markers"].append({"id": "t1", "at": [60, 0]})
        errs = lp.validate(p)
        self.assertTrue(any("duplicitní id 't1'" in e for e in errs))
        self.assertTrue(any("mimo plochu" in e for e in errs))


class Render(unittest.TestCase):
    def test_svg_obsahuje_vsechny_vrstvy(self):
        svg = lp.render_svg(PLAN)
        for needle in ("Dům", "start hráče", "ulice", "jídlo", ">Z<"):
            self.assertIn(needle, svg)

    def test_podklad_se_vykresli(self):
        base = [[[0, 0], [5, 0], [5, 5], [0, 5], [0, 0]]]
        self.assertIn("<polygon", lp.render_svg(PLAN, base))

    def test_ukazkovy_plan_arena_je_platny(self):
        import json
        plan = json.loads((lp.LEVELS / "zombie_arena.json").read_text(encoding="utf-8"))
        self.assertEqual(lp.validate(plan), [])


class ObstaclesAndDoors(unittest.TestCase):
    def plan(self) -> dict:
        p = copy.deepcopy(PLAN)
        p["obstacles"] = [{"id": "o1", "name": "plot", "rect": [-30, 5, 10, 0.2], "height": 1.0, "vaultable": True},
                          {"id": "o2", "name": "auto", "rect": [-10, 3, 4.2, 1.8], "height": 1.5}]
        p["doors"] = [{"id": "d1", "building": "b1", "at": [15, 10], "state": "closed"}]
        return p

    def test_prekazky_a_dvere_jsou_platne_a_kresli_se(self):
        p = self.plan()
        self.assertEqual(lp.validate(p), [])
        svg = lp.render_svg(p)
        for needle in ("plot 1.0 m", "auto 1.5 m", "d1"):
            self.assertIn(needle, svg)

    def test_prelezitelna_prekazka_musi_byt_nizka(self):
        p = self.plan()
        p["obstacles"][0]["height"] = 1.8
        self.assertTrue(any("přelezitelná" in e for e in lp.validate(p)))

    def test_prekazka_mimo_plochu_a_bez_vysky(self):
        p = self.plan()
        p["obstacles"][1]["rect"] = [48, 3, 4, 2]
        p["obstacles"][0]["height"] = 0
        errs = lp.validate(p)
        self.assertTrue(any("'o2' leží mimo plochu" in e for e in errs))
        self.assertTrue(any("výška" in e for e in errs))

    def test_dvere_patri_existujici_budove_na_jeji_hranu(self):
        p = self.plan()
        p["doors"].append({"id": "d2", "building": "nic", "at": [0, 0], "state": "closed"})
        p["doors"].append({"id": "d3", "building": "b1", "at": [15, 15], "state": "closed"})
        p["doors"].append({"id": "d4", "building": "b1", "at": [20, 12], "state": "pootevřené"})
        errs = lp.validate(p)
        self.assertTrue(any("'d2'" in e and "budova" in e for e in errs))
        self.assertTrue(any("'d3'" in e and "hraně" in e for e in errs))
        self.assertTrue(any("'d4'" in e and "state" in e for e in errs))

    def test_ukazkovy_plan_test_ulice_je_platny(self):
        import json
        plan = json.loads((lp.LEVELS / "test_ulice.json").read_text(encoding="utf-8"))
        self.assertEqual(lp.validate(plan), [])


if __name__ == "__main__":
    unittest.main()
