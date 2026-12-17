"""Boti plochy šíření (G5, sireni.md kap. 7): headless Godot odehraje B1–B4 na seedech a vyrobí tabulku.

    python tools/spread_bots.py                      # B1–B4, seedy 1–5
    python tools/spread_bots.py --bots B1,B2 --seeds 1,2
    python tools/spread_bots.py --scene city          # město se šířením (pilot), výstup sireni_boti_mesto.md
    python tools/spread_bots.py --scene city --jobs 3 # až 3 Godoty souběžně (pravidlo souběhu: max 3 celkem)
    python tools/spread_bots.py --seeds distinct      # (výchozí) 5 seedů s navzájem různým pořadím zón (kolo 2)

Výstup: docs/playtests/sireni_boti.md (tabulka kritérií G5). Každý běh = jeden proces Godotu, po jednom.
Není součástí run_tests.py (je pomalý). Čistý výpočet kritérií je v `evaluate`, má test.
"""
from __future__ import annotations

import argparse
import json
import math
from concurrent.futures import ThreadPoolExecutor
import subprocess
import sys
import threading
import time
from pathlib import Path

from zdz_paths import GAME, ROOT, godot

OUT = ROOT / "docs" / "playtests" / "sireni_boti.md"
OUT_CITY = ROOT / "docs" / "playtests" / "sireni_boti_mesto.md"
RUNNER = "res://tests/spread_bots.gd"
TIMEOUT_S = 400
# Město je těžší (440 budov, větší navmesh) a headless běží zhruba v reálném čase; bot sám končí po 30 min.
TIMEOUT_CITY_S = 1900
FORESHADOW_MIN_S = 20.0
HEARD_TO_PASSED_MAX_S = 180.0
LURE_MIN = 3
SURVIVE_MIN = 4
# Průchod kolem B1 (sireni.md 15.8): hlava ≤ 30 m a aspoň jeden člen ≤ 20 m. B2 platí jen s ≥ 8 členy uzlem.
PASS_HEAD_M = 30.0
PASS_MEMBER_M = 20.0
LURE_VALID_NODES = 8
CIRCLE_TOLERANCE = 1.0
CIRCLE_STATES = ("2", "3")  # chaos, padlá
# Pravidlo souběhu: nejvýš 3 Godoty na stroji (i cizí agenti), při výhradním měření (zámek) žádný nový.
GODOT_MAX = 3
EXCLUSIVE_LOCK = Path.home() / "zdz_tmp" / "godot_exclusive.lock"
_start_lock = threading.Lock()


def _share(n: int) -> int:
    """Kolik běhů musí splnit cíl „4 z 5“ (u méně seedů úměrně, nahoru)."""
    return math.ceil(0.8 * n)


def circle_ok(r: dict) -> bool:
    """B4: průměr rezidentů v kruhu leží v cíl × f ± 1 pro chaos i padlou zónu (oba stavy změřené)."""
    avg = r.get("circle_avg") or {}
    targets = r.get("circle_targets") or {}
    f = float(r.get("f_player", 1.0))
    for st in CIRCLE_STATES:
        if st not in avg or st not in targets:
            return False
        if abs(float(avg[st]) - float(targets[st]) * f) > CIRCLE_TOLERANCE:
            return False
    return True


def _passed_b1(r: dict) -> bool:
    head, member = r.get("head_min"), r.get("member_min")
    return head is not None and member is not None and head <= PASS_HEAD_M and member <= PASS_MEMBER_M


def parse_seeds(output: str) -> list[int] | None:
    """Řádek `[seeds] [..]` z režimu `--list-seeds` (seedy s navzájem různým pořadím zón)."""
    for line in output.splitlines():
        if line.startswith("[seeds] "):
            try:
                return [int(s) for s in json.loads(line[len("[seeds] "):])]
            except (json.JSONDecodeError, TypeError, ValueError):
                return None
    return None


def distinct_seeds(scene: str, count: int = 5) -> list[int]:
    """Zeptá se Godotu na `count` seedů s různým pořadím zón pro danou scénu (stejná logika jako hra)."""
    cmd = [str(godot()), "--headless", "--fixed-fps", "60", "--path", str(GAME), "-s", RUNNER, "--",
           f"--list-seeds={count}"] + (["--scene=city"] if scene == "city" else [])
    with _start_lock:
        _wait_for_slot()
        proc = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace",
                              timeout=TIMEOUT_CITY_S)
    seeds = parse_seeds(proc.stdout)
    if not seeds:
        raise SystemExit(f"Seedy se nepodařilo zjistit\n{proc.stdout[-600:]}")
    return seeds


def parse_result(output: str) -> dict | None:
    """Poslední řádek `[bot] {json}` z výstupu Godotu."""
    found = None
    for line in output.splitlines():
        if line.startswith("[bot] "):
            try:
                found = json.loads(line[len("[bot] "):])
            except json.JSONDecodeError:
                continue
    return found


def evaluate(results: list[dict]) -> dict:
    """Kritéria G5 z výsledků všech botů (seznam slovníků z `spread_bots.gd`)."""
    by = {b: [r for r in results if r["bot"] == b] for b in ("B1", "B2", "B3", "B4")}
    fore = [r["foreshadow"] for r in results if r["bot"] in ("B1", "B2") and r["foreshadow"] >= 0.0]
    # Platnost B2 (kolo 2): v okamžiku hluku je ≥ 8 členů fronty v dosahu hluku (měří účinek hluku).
    b2_valid = [r for r in by["B2"] if r.get("noise_members", LURE_VALID_NODES) >= LURE_VALID_NODES]
    b2_hits = sum(1 for r in b2_valid if r["lured"] >= LURE_MIN)
    b1_passes = sum(1 for r in by["B1"] if _passed_b1(r))
    b4_circle = sum(1 for r in by["B4"] if circle_ok(r))
    # B3 běží frontě naproti, do kritéria se nepočítá (rozhodnutí producenta, G5 kolo 2).
    span = [r["heard_to_passed"] for r in results if r["bot"] in ("B1", "B2") and r["heard_to_passed"] >= 0.0]
    perf = [r["phys_ms_p99"] for r in by["B3"] if r["phys_ms_p99"] >= 0.0]
    return {
        "b1_survived": sum(1 for r in by["B1"] if r["survived"]), "b1_runs": len(by["B1"]),
        "foreshadow_min": min(fore) if fore else None,
        "foreshadow_ok": bool(fore) and min(fore) >= FORESHADOW_MIN_S,
        "span_max": max(span) if span else None,
        "span_ok": bool(span) and max(span) <= HEARD_TO_PASSED_MAX_S,
        "b1_passes": b1_passes, "b1_pass_ok": bool(by["B1"]) and b1_passes == len(by["B1"]),
        "b2_lured": [r["lured"] for r in by["B2"]], "b2_valid": len(b2_valid),
        "b2_ok": bool(by["B2"]) and b2_hits >= _share(len(by["B2"])),
        "b4_circle": b4_circle, "b4_runs": len(by["B4"]),
        "b4_circle_ok": bool(by["B4"]) and b4_circle >= _share(len(by["B4"])),
        "b3_ms_p99": max(perf) if perf else None,
        "b3_nodes": max((r["max_nodes"] for r in by["B3"]), default=0),
    }


def render(results: list[dict], ev: dict, title: str = "Boti plochy šíření (G5)") -> str:
    lines = ["# " + title, "", "Rychlost šíření 2,0, seedy " + ", ".join(str(s) for s in sorted({r["seed"] for r in results})), "",
             "| Bot | Seed | Přežil | Chycení | Předzvěst s | Zvuk→průchod s | Hlava / člen nejblíž m | Uzlů fronty ve 40 m "
             "| Členů v dosahu hluku | Odlákáno | Přidáno hlukem | Uzlů max | Kruh chaos / padlá (f) | Model s |",
             "|---|---|---|---|---|---|---|---|---|---|---|---|---|---|"]
    for r in sorted(results, key=lambda r: (r["bot"], r["seed"])):
        model = f"{r.get('model_s', '')}{' (limit reálného času)' if r.get('timeout') else ''}"
        lines.append(f"| {r['bot']} | {r['seed']} | {'ano' if r['survived'] else 'ne'} | {r['grabs']} | {r['foreshadow']} | "
                     f"{r['heard_to_passed']} | {_m(r.get('head_min'))} / {_m(r.get('member_min'))} | {r.get('nodes_40', '–')} | "
                     f"{r.get('noise_members', '–')} | {r['lured']} | {r['pulled']} | {r['max_nodes']} | {_circle_text(r)} | {model} |")
    lines += ["", "## Kritéria",
              f"- B1 průchod (hlava ≤ {PASS_HEAD_M:.0f} m a člen ≤ {PASS_MEMBER_M:.0f} m) {ev['b1_passes']} z {ev['b1_runs']} "
              f"(cíl všechny): {'ok' if ev['b1_pass_ok'] else 'NE'}.",
              f"- B1 přežil {ev['b1_survived']} z {ev['b1_runs']} (cíl aspoň {SURVIVE_MIN} z 5).",
              f"- Předzvěst nejméně {ev['foreshadow_min']} s (cíl aspoň {FORESHADOW_MIN_S:.0f} s): {'ok' if ev['foreshadow_ok'] else 'NE'}.",
              f"- Zvuk→průchod (B1, B2) nejvýš {ev['span_max']} s (cíl nejvýš {HEARD_TO_PASSED_MAX_S:.0f} s): {'ok' if ev['span_ok'] else 'NE'}.",
              f"- B2 odlákáno po seedech {ev['b2_lured']}, platných běhů {ev['b2_valid']} (≥ {LURE_VALID_NODES} členů fronty v dosahu hluku; "
              f"cíl aspoň {LURE_MIN} ve 4 z 5): {'ok' if ev['b2_ok'] else 'NE'}.",
              f"- B4 průměr rezidentů v kruhu 50 m v cíl × f ± {CIRCLE_TOLERANCE:.0f} (chaos i padlá) {ev['b4_circle']} z {ev['b4_runs']} "
              f"(cíl 4 z 5): {'ok' if ev['b4_circle_ok'] else 'NE'}.",
              f"- B3 nejvíc uzlů {ev['b3_nodes']}, 99. percentil fyzikálního snímku {ev['b3_ms_p99']} ms (headless, bez vykreslení; "
              "FPS se headless změřit nedá)."]
    return "\n".join(lines) + "\n"


def _m(value) -> str:
    return "–" if value is None else f"{value:.0f}"


def _circle_text(r: dict) -> str:
    avg = r.get("circle_avg") or {}
    if not avg:
        return "–"
    parts = [f"{avg[s]:.1f}" if s in avg else "–" for s in CIRCLE_STATES]
    return f"{' / '.join(parts)} ({float(r.get('f_player', 1.0)):.2f})"


def _godot_count() -> int:
    try:
        out = subprocess.run(["tasklist", "/FI", "IMAGENAME eq Godot_v4.7.1-stable_win64.exe"], capture_output=True,
                             text=True, errors="replace").stdout
    except OSError:
        return 0
    return out.count("Godot_v4.7.1-stable_win64")


def _wait_for_slot() -> None:
    """Čeká, dokud běží 3 Godoty nebo existuje zámek výhradního měření."""
    while _godot_count() >= GODOT_MAX or EXCLUSIVE_LOCK.exists():
        time.sleep(30)


def run_one(bot: str, seed: int, scene: str = "plocha") -> dict | None:
    cmd = [str(godot()), "--headless", "--fixed-fps", "60", "--path", str(GAME), "-s", RUNNER, "--",
           f"--bot={bot}", f"--seed={seed}"] + (["--scene=city"] if scene == "city" else [])
    timeout = TIMEOUT_CITY_S if scene == "city" else TIMEOUT_S
    # Bot sám skončí s částečným výsledkem chvíli před tím, než by ho tady zabil timeout.
    cmd.append(f"--real-limit={timeout - 60}")
    with _start_lock:
        _wait_for_slot()
        proc_h = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, encoding="utf-8",
                                  errors="replace")
        time.sleep(3)  # ať ho další vlákno už vidí v seznamu procesů
    try:
        stdout, stderr = proc_h.communicate(timeout=timeout)
        proc = subprocess.CompletedProcess(cmd, proc_h.returncode, stdout, stderr)
    except subprocess.TimeoutExpired:
        proc_h.kill()
        out, _ = proc_h.communicate()
        out = out or ""
        progress = [line for line in out.splitlines() if line.startswith("[bot-progress]")]
        print(f"{bot} seed {seed}: vypršel čas ({timeout} s), poslední průběh: {progress[-1] if progress else 'žádný'}",
              file=sys.stderr)
        return None
    res = parse_result(proc.stdout)
    if res is None:
        print(f"{bot} seed {seed}: bez výsledku\n{proc.stdout[-600:]}", file=sys.stderr)
    return res


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--bots", default="B1,B2,B3,B4")
    ap.add_argument("--seeds", default="distinct", help="čísla oddělená čárkou, nebo distinct (5 různých pořadí zón)")
    ap.add_argument("--scene", choices=("plocha", "city"), default="plocha")
    ap.add_argument("--jobs", type=int, default=1, help="kolik Godotů běží souběžně (nejvýš 3)")
    args = ap.parse_args()
    out = OUT_CITY if args.scene == "city" else OUT
    title = "Boti šíření ve městě CZ-7K3QX (G5, pilot)" if args.scene == "city" else "Boti plochy šíření (G5)"
    seeds = distinct_seeds(args.scene) if args.seeds == "distinct" else [int(s) for s in args.seeds.split(",")]
    print(f"seedy: {seeds}", flush=True)
    runs = [(bot, seed) for bot in args.bots.split(",") for seed in seeds]
    results = []
    with ThreadPoolExecutor(max_workers=max(1, min(3, args.jobs))) as pool:
        for res in pool.map(lambda r: run_one(r[0], r[1], args.scene), runs):
            if res:
                print(json.dumps(res, ensure_ascii=False), flush=True)
                results.append(res)
    if not results:
        raise SystemExit("Žádné výsledky")
    out.write_text(render(results, evaluate(results), title), encoding="utf-8")
    print(f"✔ {out.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
