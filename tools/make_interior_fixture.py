"""Vytáhne budovy ze 3 výřezů města (400 m) do testovací fixture interiérů (docs/design/interiery.md, pravidla 8 a 10).

Použití: python tools/make_interior_fixture.py <cesta k .city.json.gz>
Výstup: game/tests/fixtures/interiery_budovy.json.gz (jen id, typ, patra, obrys a dveře).
Výřezy: střed nejblíž (0, 0) a středy na třetině a dvou třetinách seznamu `centers` (pevně, ať je fixture stabilní).
"""
from __future__ import annotations

import gzip
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "game" / "tests" / "fixtures" / "interiery_budovy.json.gz"
HALF = 200.0


def centroid(ring: list[float]) -> tuple[float, float]:
    xs = ring[0::2]
    ys = ring[1::2]
    return sum(xs) / len(xs), sum(ys) / len(ys)


def main() -> None:
    data = json.load(gzip.open(sys.argv[1]))
    flat = data["centers"]
    centers = [(flat[i], flat[i + 1]) for i in range(0, len(flat), 2)]
    first = min(centers, key=lambda c: c[0] ** 2 + c[1] ** 2)
    picks = [first, centers[len(centers) // 3], centers[2 * len(centers) // 3]]
    slices = []
    for cx, cy in picks:
        items = []
        for i, b in enumerate(data["buildings"]):
            x, y = centroid(b["ring"])
            if abs(x - cx) <= HALF and abs(y - cy) <= HALF:
                items.append({"id": i, "type": b.get("type", "jina"), "floors": int(b.get("floors", 1)),
                              "ring": b["ring"], "doors": b.get("doors", [])})
        slices.append({"center": [cx, cy], "buildings": items})
        print(f"výřez ({cx}, {cy}): {len(items)} budov")
    OUT.parent.mkdir(parents=True, exist_ok=True)
    with gzip.open(OUT, "wt", encoding="utf-8") as f:
        json.dump({"source": Path(sys.argv[1]).name, "slices": slices}, f, separators=(",", ":"))
    print(OUT, OUT.stat().st_size, "B")


if __name__ == "__main__":
    main()
