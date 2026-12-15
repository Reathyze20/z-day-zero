"""Určení typu budovy z dat RÚIAN a tvaru půdorysu (čistá logika bez sítě, jen stdlib).

Používá ji tools/prepare_city.py. Pravidla vznikla porovnáním 36 kandidátů na paneláky
v Dobříši s ortofotem ČÚZK (viz docs/decisions/log.md, 2026-12-15).

Vstupní budova je slovník: kod, cisla, ring [(x, y) v metrech], zpusob (zpusobvyuzitikod),
konstrukce (druhkonstrukcekod), byty, podlazi. Kódy RÚIAN jsou odvozené empiricky, ne
z oficiálního číselníku: zpusob 7 = rodinný dům, 6 = bytový dům; konstrukce 4 = panelová,
10 = nezjištěno.
"""
from __future__ import annotations

import math
from typing import Any

Ring = list[tuple[float, float]]

ZPUSOB_BYTOVY_DUM = 6
ZPUSOB_RODINNY_DUM = 7
ZPUSOB_GARAZ = (18, 19)
KONSTRUKCE_PANELOVA = 4
KONSTRUKCE_NEZJISTENO = (10, None)

PANELAK_MIN_BYTU = 8
PANELAK_MIN_PODLAZI = 4
MALA_STAVBA_M2 = 45.0
VELKA_STAVBA_M2 = 400.0
DUPLIKAT_VZDALENOST_M = 1.0
DUPLIKAT_POMER_PLOCH = 0.05


def _area(ring: Ring) -> float:
    return abs(sum(ring[i][0] * ring[i + 1][1] - ring[i + 1][0] * ring[i][1] for i in range(len(ring) - 1))) / 2


def _centroid(ring: Ring) -> tuple[float, float]:
    pts = ring[:-1] if ring[0] == ring[-1] else ring
    return sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)


def footprint_metrics(ring: Ring) -> dict[str, float]:
    """Plocha, délka, šířka nejmenšího otočeného obdélníku a vyplnění (plocha / plocha obdélníku)."""
    area = _area(ring)
    best: tuple[float, float, float] | None = None
    for deg in range(0, 90, 2):
        c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
        us = [x * c + y * s for x, y in ring]
        vs = [-x * s + y * c for x, y in ring]
        w, h = max(us) - min(us), max(vs) - min(vs)
        if best is None or w * h < best[0]:
            best = (w * h, max(w, h), min(w, h))
    assert best is not None
    return {"area": area, "length": best[1], "width": best[2], "fill": area / best[0] if best[0] else 0.0}


def classify_building(b: dict[str, Any]) -> dict[str, Any]:
    """Vrátí {type, confidence: vysoka|stredni|nizka, needs_check: bool}.

    needs_check = typ se dá spolehlivě určit až pohledem (ortofoto: plochá × sedlová střecha).
    """
    m = footprint_metrics(b["ring"])
    zpusob, konstrukce = b.get("zpusob"), b.get("konstrukce")
    byty, podlazi = b.get("byty") or 0, b.get("podlazi") or 0

    if zpusob == ZPUSOB_BYTOVY_DUM or byty >= 6:
        if byty >= PANELAK_MIN_BYTU and podlazi >= PANELAK_MIN_PODLAZI:
            if konstrukce == KONSTRUKCE_PANELOVA:
                return _r("panelak", "vysoka")
            if konstrukce in KONSTRUKCE_NEZJISTENO:
                return _r("panelak", "nizka", needs_check=True)
            return _r("bytovy_dum", "stredni")
        if byty >= PANELAK_MIN_BYTU:
            return _r("bytovy_dum", "stredni")
        return _r("bytovy_dum_maly", "stredni")
    if zpusob == ZPUSOB_RODINNY_DUM:
        return _r("rodinny_dum", "vysoka" if m["area"] < 250 else "stredni")
    if m["area"] < MALA_STAVBA_M2 or zpusob in ZPUSOB_GARAZ:
        return _r("garaz_vedlejsi", "vysoka" if m["area"] < 60 else "stredni")
    if m["area"] > VELKA_STAVBA_M2:
        return _r("velka_jina", "stredni")
    return _r("jina", "nizka")


def _r(type_: str, confidence: str, needs_check: bool = False) -> dict[str, Any]:
    return {"type": type_, "confidence": confidence, "needs_check": needs_check}


def merge_duplicates(buildings: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Sloučí budovy se shodným půdorysem (jeden dům zapsaný pod více čísly popisnými).

    Byty se sečtou, čísla popisná spojí. Sousedící půdorysy se neslučují (musí splynout
    těžiště do 1 m a plocha do 5 %).
    """
    out: list[dict[str, Any]] = []
    for b in buildings:
        c, a = _centroid(b["ring"]), _area(b["ring"])
        for o in out:
            oc, oa = _centroid(o["ring"]), _area(o["ring"])
            if math.dist(c, oc) <= DUPLIKAT_VZDALENOST_M and abs(a - oa) <= DUPLIKAT_POMER_PLOCH * max(a, oa):
                o["byty"] = (o.get("byty") or 0) + (b.get("byty") or 0)
                o["cisla"] = f"{o['cisla']}, {b['cisla']}"
                o["podlazi"] = max(o.get("podlazi") or 0, b.get("podlazi") or 0) or None
                break
        else:
            out.append(dict(b))
    return out
