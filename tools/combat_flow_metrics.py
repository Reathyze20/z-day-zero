"""Metriky „Boj jako volba“ (docs/design/boj_jako_volba.md, kapitola 6) ze záznamů botů (.jsonl).

    python tools/combat_flow_metrics.py DIR [scénář,...]    # tabulka v Markdownu na výstup

Pro každý scénář: medián mezery mezi zásahy na stejnou zombii (s), podíl času zpomaleného úderu v souboji
(nejbližší zombie do 3 m), podíl druhých a dalších úderů po zásahu s dokročením (`swing_start.fu` > 0)
a počet pokusů, ve kterých byl hráč chycen.
"""
from __future__ import annotations

import json
import statistics
import sys
from pathlib import Path

COMBAT_DIST = 3.0


def load(path: Path) -> list[dict]:
    events = []
    for line in path.read_text(encoding="utf-8").splitlines():
        if line.strip():
            events.append(json.loads(line))
    return events


def metrics(events: list[dict]) -> dict:
    gaps: list[float] = []
    last_hit: dict[tuple, float] = {}
    swings_after_hit = 0
    followups = 0
    had_hit: set[int] = set()
    combat_samples = 0
    slowed_samples = 0
    caught = set()
    attempts = set()
    # Přerušení výpadu (pravidlo 114): první `lunge` v pokusu, pak `hit`, pak znovu `lunge` (zombie začala výpad
    # od začátku). Kop do výpadu ho nepřeruší: po `hit` už další `lunge` nepřijde, jen `grab`.
    lunges: dict[int, int] = {}
    hit_in_lunge: set[int] = set()
    interrupted: set[int] = set()
    for e in events:
        a = e.get("a")
        k = e.get("k")
        if k == "attempt":
            attempts.add(a)
        elif k == "lunge":
            lunges[a] = lunges.get(a, 0) + 1
            if lunges[a] == 2 and a in hit_in_lunge:
                interrupted.add(a)
        elif k == "hit":
            if lunges.get(a, 0) == 1:
                hit_in_lunge.add(a)
            key = (a, e.get("zid"))
            if key in last_hit:
                gaps.append(e["t"] - last_hit[key])
            last_hit[key] = e["t"]
            had_hit.add(a)
        elif k == "swing_start" and a in had_hit:
            swings_after_hit += 1
            if float(e.get("fu", 0.0)) > 0.0:
                followups += 1
        elif k == "grab":
            caught.add(a)
        elif k == "s":
            near = min((z[13] for z in e.get("z", []) if z[13] is not None), default=None)
            if near is not None and near <= COMBAT_DIST and e.get("p"):
                combat_samples += 1
                slowed_samples += int(e["p"][0][8])
    return {
        "gap": statistics.median(gaps) if gaps else None,
        "gaps": len(gaps),
        "slowed": slowed_samples / combat_samples if combat_samples else None,
        "followup": followups / swings_after_hit if swings_after_hit else None,
        "swings_after_hit": swings_after_hit,
        "caught": len(caught),
        "interrupted": len(interrupted),
        "lunged": len([a for a, n in lunges.items() if n >= 1]),
        "attempts": len(attempts) - 1 if attempts else 0,
    }


def fmt(value: float | None, pct: bool = False) -> str:
    if value is None:
        return "-"
    return f"{value * 100:.0f} %" if pct else f"{value:.2f}"


def main() -> None:
    folder = Path(sys.argv[1])
    only = set(sys.argv[2].split(",")) if len(sys.argv) > 2 else None
    print("| scénář | medián mezery mezi zásahy s | mezer | čas zpomaleného úderu v souboji | dokročení u úderů po zásahu | úderů po zásahu | výpad přerušen |")
    print("|---|---|---|---|---|---|---|")
    for path in sorted(folder.glob("*.jsonl")):
        if only and path.stem not in only:
            continue
        m = metrics(load(path))
        print(f"| {path.stem} | {fmt(m['gap'])} | {m['gaps']} | {fmt(m['slowed'], True)} | "
              f"{fmt(m['followup'], True)} | {m['swings_after_hit']} | {m['interrupted']}/{m['lunged']} |")


if __name__ == "__main__":
    main()
