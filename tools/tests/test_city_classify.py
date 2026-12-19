"""Testy klasifikace budov z RÚIAN (tools/city_classify.py). Spuštění: python tools/run_tests.py"""
from __future__ import annotations

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import city_classify as cc  # noqa: E402


def rect(x: float, y: float, w: float, h: float) -> list[tuple[float, float]]:
    return [(x, y), (x + w, y), (x + w, y + h), (x, y + h), (x, y)]


def building(**kw) -> dict:
    base = dict(kod=1, cisla="1", ring=rect(0, 0, 60, 12), zpusob=6, konstrukce=4, byty=24, podlazi=5)
    base.update(kw)
    return base


class FootprintMetrics(unittest.TestCase):
    def test_obdelnik_ma_plnou_vyplnenost_a_spravne_rozmery(self):
        m = cc.footprint_metrics(rect(10, 20, 60, 12))
        self.assertAlmostEqual(m["area"], 720, places=3)
        self.assertAlmostEqual(m["length"], 60, delta=0.5)
        self.assertAlmostEqual(m["width"], 12, delta=0.5)
        self.assertAlmostEqual(m["fill"], 1.0, delta=0.02)

    def test_otoceny_obdelnik_se_meri_stejne(self):
        import math
        a = math.radians(30)
        ring = [(x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a)) for x, y in rect(0, 0, 60, 12)]
        m = cc.footprint_metrics(ring)
        self.assertAlmostEqual(m["length"], 60, delta=1.0)
        self.assertAlmostEqual(m["fill"], 1.0, delta=0.03)

    def test_L_tvar_ma_nizsi_vyplnenost(self):
        ring = [(0, 0), (40, 0), (40, 10), (10, 10), (10, 30), (0, 30), (0, 0)]
        self.assertLess(cc.footprint_metrics(ring)["fill"], 0.75)


class Classify(unittest.TestCase):
    def test_bytovy_dum_s_panelovou_konstrukci_je_jisty_panelak(self):
        r = cc.classify_building(building(konstrukce=4))
        self.assertEqual((r["type"], r["confidence"], r["needs_check"]), ("panelak", "vysoka", False))

    def test_bytovy_dum_s_nezjistenou_konstrukci_je_panelak_ke_kontrole(self):
        r = cc.classify_building(building(konstrukce=10))
        self.assertEqual((r["type"], r["confidence"], r["needs_check"]), ("panelak", "nizka", True))

    def test_bytovy_dum_se_zdenou_konstrukci_neni_panelak(self):
        r = cc.classify_building(building(konstrukce=1))
        self.assertEqual(r["type"], "bytovy_dum")

    def test_maly_bytovy_dum_neni_panelak(self):
        r = cc.classify_building(building(konstrukce=4, byty=4, podlazi=2, ring=rect(0, 0, 14, 10)))
        self.assertEqual(r["type"], "bytovy_dum_maly")

    def test_rodinny_dum_i_s_panelovou_konstrukci_zustava_rodinny(self):
        r = cc.classify_building(building(zpusob=7, konstrukce=4, byty=1, podlazi=2, ring=rect(0, 0, 10, 9)))
        self.assertEqual(r["type"], "rodinny_dum")

    def test_maly_pudorys_je_garaz_nebo_vedlejsi_stavba(self):
        r = cc.classify_building(building(zpusob=19, konstrukce=None, byty=0, podlazi=1, ring=rect(0, 0, 6, 3)))
        self.assertEqual(r["type"], "garaz_vedlejsi")

    def test_velka_nebytova_budova_je_velka_jina(self):
        r = cc.classify_building(building(zpusob=3, konstrukce=None, byty=0, podlazi=2, ring=rect(0, 0, 50, 30)))
        self.assertEqual(r["type"], "velka_jina")

    def test_chybejici_udaje_nespadnou(self):
        r = cc.classify_building(building(zpusob=None, konstrukce=None, byty=None, podlazi=None, ring=rect(0, 0, 20, 12)))
        self.assertEqual(r["type"], "jina")


class MergeDuplicates(unittest.TestCase):
    def test_stejny_pudorys_dvakrat_se_slouci_a_secte_byty(self):
        a = building(kod=1, cisla="1301", byty=24)
        b = building(kod=2, cisla="1302", byty=18)
        merged = cc.merge_duplicates([a, b])
        self.assertEqual(len(merged), 1)
        self.assertEqual(merged[0]["byty"], 42)
        self.assertEqual(merged[0]["cisla"], "1301, 1302")

    def test_ruzne_pudorysy_se_neslucuji(self):
        a = building(ring=rect(0, 0, 60, 12))
        b = building(ring=rect(100, 0, 60, 12))
        self.assertEqual(len(cc.merge_duplicates([a, b])), 2)

    def test_sousedni_pudorys_s_malym_prekryvem_se_neslucuje(self):
        a = building(ring=rect(0, 0, 60, 12))
        b = building(ring=rect(0, 12, 60, 12))  # vedle sebe, ne přes sebe
        self.assertEqual(len(cc.merge_duplicates([a, b])), 2)


class OsmTags(unittest.TestCase):
    def test_ulice_sirka_podle_tridy_a_tag_width_ma_prednost(self):
        self.assertEqual(cc.street_class({"highway": "residential"}), ("residential", 6.0))
        self.assertEqual(cc.street_class({"highway": "secondary"}), ("primary", 8.0))
        self.assertEqual(cc.street_class({"highway": "footway", "width": "3,5"}), ("footway", 3.5))
        self.assertIsNone(cc.street_class({"highway": "bus_stop"}))
        self.assertIsNone(cc.street_class({"highway": "pedestrian", "area": "yes"}))

    def test_bariera_podle_typu_ne_podle_vysky(self):
        self.assertEqual(cc.barrier_kind({"barrier": "fence", "height": "2.5"}), "fence")
        self.assertEqual(cc.barrier_kind({"barrier": "retaining_wall"}), "wall")
        self.assertIsNone(cc.barrier_kind({"barrier": "bollard"}))

    def test_plochy(self):
        self.assertEqual(cc.area_kind({"amenity": "parking"}), "parking")
        self.assertEqual(cc.area_kind({"highway": "pedestrian", "area": "yes"}), "pedestrian")
        self.assertIsNone(cc.area_kind({"landuse": "forest"}))

    def test_patra_ruian_pak_levels_pak_typ(self):
        self.assertEqual(cc.floors_for("rodinny_dum", 3, "5"), 3)
        self.assertEqual(cc.floors_for("rodinny_dum", None, "5"), 5)
        self.assertEqual(cc.floors_for("panelak", None, None), 8)
        self.assertEqual(cc.floors_for("garaz_vedlejsi", None, "x"), 1)

    def test_typ_z_osm_a_byty(self):
        self.assertEqual(cc.osm_building_type({"building": "house"}), "rodinny_dum")
        self.assertEqual(cc.osm_building_type({"building": "yes", "amenity": "place_of_worship"}), "kostel")
        self.assertEqual(cc.flats_for("bytovy_dum", None), 12)
        self.assertEqual(cc.flats_for("bytovy_dum", 30), 30)


if __name__ == "__main__":
    unittest.main()
