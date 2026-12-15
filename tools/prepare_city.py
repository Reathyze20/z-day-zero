"""Stáhne budovy z RÚIAN (ČÚZK) kolem zadaného bodu, určí jejich typ a uloží JSON.

Použití: python tools/prepare_city.py <lat> <lon> [--radius 700] [--out art/previews/city/<jméno>.json]
Stahuje se jednorázově a offline použití hry se nemění (ADR 0003). Data RÚIAN: CC BY 4.0,
zdroj ČÚZK. Výstup je jen pracovní soubor (art/previews/ je v .gitignore).
Souřadnice jsou v metrech od středu (východ +x, jih +y, jako v obrázkovém systému).
"""
from __future__ import annotations

import argparse
import json
import math
import sys
import urllib.parse
import urllib.request
from collections import Counter
from pathlib import Path

from city_classify import classify_building, merge_duplicates
from zdz_paths import ART

RUIAN_URL = "https://ags.cuzk.cz/arcgis/rest/services/RUIAN/MapServer/3/query"
FIELDS = "kod,cisladomovni,zpusobvyuzitikod,druhkonstrukcekod,pocetbytu,pocetpodlazi,zastavenaplocha"
PAGE = 1000


def fetch_ruian(lat: float, lon: float, radius_m: float) -> list[dict]:
    dlat = radius_m / 110540
    dlon = radius_m / (111320 * math.cos(math.radians(lat)))
    env = f"{lon - dlon},{lat - dlat},{lon + dlon},{lat + dlat}"
    out: list[dict] = []
    while True:
        query = urllib.parse.urlencode({
            "f": "json", "where": "1=1", "geometry": env, "geometryType": "esriGeometryEnvelope",
            "inSR": 4326, "outSR": 4326, "outFields": FIELDS, "returnGeometry": "true",
            "resultOffset": len(out), "resultRecordCount": PAGE,
        })
        req = urllib.request.Request(f"{RUIAN_URL}?{query}", headers={"User-Agent": "zdz-prepare-city/0.1"})
        data = json.load(urllib.request.urlopen(req, timeout=120))
        page = data.get("features", [])
        out += page
        if not page or not data.get("exceededTransferLimit"):
            return out


def to_buildings(features: list[dict], lat0: float, lon0: float) -> list[dict]:
    kx, ky = 111320 * math.cos(math.radians(lat0)), 110540
    result = []
    for f in features:
        a = f["attributes"]
        rings = f.get("geometry", {}).get("rings")
        if not rings:
            continue
        ring = [((x - lon0) * kx, -(y - lat0) * ky) for x, y in rings[0]]
        result.append({
            "kod": a["kod"], "cisla": a.get("cisladomovni") or "", "ring": ring,
            "zpusob": a.get("zpusobvyuzitikod"), "konstrukce": a.get("druhkonstrukcekod"),
            "byty": a.get("pocetbytu"), "podlazi": a.get("pocetpodlazi"),
        })
    return result


def prepare(lat: float, lon: float, radius_m: float) -> list[dict]:
    buildings = merge_duplicates(to_buildings(fetch_ruian(lat, lon, radius_m), lat, lon))
    for b in buildings:
        b.update(classify_building(b))
    return buildings


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    ap = argparse.ArgumentParser()
    ap.add_argument("lat", type=float)
    ap.add_argument("lon", type=float)
    ap.add_argument("--radius", type=float, default=700)
    ap.add_argument("--out", type=Path, default=ART / "previews" / "city" / "mesto.json")
    args = ap.parse_args()
    buildings = prepare(args.lat, args.lon, args.radius)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps({"center": [args.lat, args.lon], "radius": args.radius, "buildings": buildings}), encoding="utf-8")
    counts = Counter((b["type"], b["confidence"], b["needs_check"]) for b in buildings)
    print(f"[zdz-city] {len(buildings)} budov → {args.out}")
    for key, n in sorted(counts.items()):
        print("  ", key, n)


if __name__ == "__main__":
    main()
