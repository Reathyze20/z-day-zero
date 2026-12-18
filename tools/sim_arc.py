"""Měření oblouku běhu (0.0.10, docs/design/start_a_finale.md kap. 3G).

Použití: python tools/sim_arc.py [--seeds 1-20] [--city dobris] [--set rychlost=2] [--close-target 570]
         [--max-dist 250] [--json výstup.json]

Spustí headless Godot se skriptem game/tools/sim_arc.gd (stejné funkce jako hra: SeedReport, SpreadSim,
FinaleLogic) a vypíše tabulku medián / min / max milníků na ose (min) proti tabulce G.
Hráče nesimuluje, jen svět. Očekávané OPEN a DEPARTED se počítají ze vzorce pravidla 26.
"""
from __future__ import annotations

import argparse
import json
import statistics
import subprocess
import sys

from zdz_paths import GAME, godot

# Tabulka G: klíč milníku, popisek, očekávaná hodnota (min), tolerance +- (min).
TABLE_G = [
    ("start_nervous", "start -> nervozita", 0.9, 0.5),
    ("start_chaos", "start -> chaos", 3.3, 1.7),
    ("dispensary_fall", "pád zóny výdejny", 9.4, 2.0),
    ("dusk", "soumrak", 10.0, 0.0),
    ("front_at_home", "fronta v zóně domova", 12.6, 2.0),
    ("all_fallen", "vše padlé", 15.4, 2.0),
    ("dawn", "svítání", 16.0, 0.0),
    ("front_done", "front_done", 16.0, 2.0),
    ("open", "OPEN (očekávané)", 16.0, 2.0),
    ("departed", "DEPARTED (očekávané)", 18.5, 2.0),
]
EXTRA = [("source_fall", "pád zdroje"), ("start_fallen", "pád startovní zóny"), ("home_fall", "pád zóny domova"),
         ("front_start", "vyražení fronty")]
DAY = {"dusk_start": 600.0, "dusk_len": 120.0, "night_len": 240.0}  # DayClock.default_params
DAWN_S = DAY["dusk_start"] + DAY["dusk_len"] + DAY["night_len"]
EVAC = {"open_latest": 1080.0, "wait": 150.0}  # tune_evac_open_latest_s, tune_evac_wait_s


def run(args: argparse.Namespace) -> dict:
    cmd = [godot(), "--headless", "--path", str(GAME), "-s", "res://tools/sim_arc.gd", "--",
           "--seeds", args.seeds, "--city", args.city, "--close-target", str(args.close_target),
           "--max-dist", str(args.max_dist)]
    if args.set:
        cmd += ["--set", args.set]
    proc = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    for line in (proc.stdout + proc.stderr).splitlines():
        if line.startswith("ZDZ_ARC "):
            return json.loads(line[len("ZDZ_ARC "):])
    sys.exit("Měření nevypsalo výsledek:\n" + proc.stdout[-2000:] + proc.stderr[-2000:])


def series(data: dict) -> dict[str, list[float | None]]:
    """Hodnoty po seedech v minutách (None = nenastalo)."""
    out: dict[str, list[float | None]] = {}
    for r in data["runs"]:
        m = dict(r["milestones"])
        m["dusk"] = DAY["dusk_start"]
        m["dawn"] = DAWN_S
        fd = m["front_done"]
        open_s = EVAC["open_latest"] if fd < 0 else min(max(DAWN_S, fd), EVAC["open_latest"])
        m["open"] = open_s
        m["departed"] = open_s + EVAC["wait"]
        m["route_start_home"] = r["route_start_home"]
        m["route_home_dispensary"] = r["route_home_dispensary"]
        for k, v in m.items():
            if k.startswith("route"):
                out.setdefault(k, []).append(v)
            else:
                out.setdefault(k, []).append(None if v < 0 else v / 60.0)
    return out


def stats(values: list[float | None]) -> str:
    v = [x for x in values if x is not None]
    if not v:
        return "nenastalo"
    miss = len(values) - len(v)
    s = f"{statistics.median(v):.1f} | {min(v):.1f} | {max(v):.1f} | {max(v) - min(v):.1f}"
    return s + (f" (chybí {miss})" if miss else "")


def report(data: dict) -> str:
    s = series(data)
    n = len(data["runs"])
    lines = [f"Město {data['city']}, {n} seedů, výřez OK: {sum(1 for r in data['runs'] if r['ok'])}/{n}", "",
             "| milník | G (min) | medián | min | max | rozptyl | v toleranci |", "|---|---|---|---|---|---|---|"]
    for key, label, target, tol in TABLE_G:
        v = [x for x in s[key] if x is not None]
        inside = sum(1 for x in v if abs(x - target) <= max(tol, 1e-9)) if v else 0
        lines.append(f"| {label} | {target} | {stats(s[key])} | {inside}/{n} |")
    lines += ["", "| další milník | medián | min | max | rozptyl |", "|---|---|---|---|---|"]
    for key, label in EXTRA:
        lines.append(f"| {label} | {stats(s[key])} |")
    for key, label in [("route_start_home", "trasa start -> domov (m)"), ("route_home_dispensary", "trasa domov -> výdejna (m)")]:
        v = [x for x in s[key] if x is not None and x >= 0]
        if v:
            lines.append(f"| {label} | {statistics.median(v):.0f} | {min(v):.0f} | {max(v):.0f} | {max(v) - min(v):.0f} |")
    fb = sum(1 for r in data["runs"] if r["dispensary_fallback"])
    nodisp = sum(1 for r in data["runs"] if not r["dispensary_zone"])
    lines += ["", f"Výdejna: náhradní budova v jiné zóně {fb}x, bez výdejny {nodisp}x."]
    return "\n".join(lines)


def main() -> None:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--seeds", default="1-20")
    ap.add_argument("--city", default="dobris")
    ap.add_argument("--set", help="přepis tune hodnot šíření: spread_speed=1.2")
    ap.add_argument("--close-target", type=float, default=570.0)
    ap.add_argument("--max-dist", type=float, default=250.0)
    ap.add_argument("--json", help="uložit surová data")
    args = ap.parse_args()
    data = run(args)
    if args.json:
        with open(args.json, "w", encoding="utf-8", newline="\n") as f:
            json.dump(data, f, ensure_ascii=False)
    print(report(data))


if __name__ == "__main__":
    main()
