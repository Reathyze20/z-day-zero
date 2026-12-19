"""Bot scénáře v aréně: headless Godot odehraje scénáře z game/tests/bot_scenarios.json a uloží záznamy
ve formátu RunRecorder (.jsonl); pak tabulka výsledků po scénářích (analyze_runs --by-scenario).

    python tools/bot_runs.py                           # všechny scénáře, 5 opakování
    python tools/bot_runs.py --scenario car_walk       # jeden (jméno nebo ID, víc čárkou: H1,H2; P6 = P6a…P6l)
    python tools/bot_runs.py --repeat 3 --out DIR      # jiný počet a složka
    python tools/bot_runs.py --scenario P6 --tune tune_peripheral_range=0   # A/B: přepis tune_* zombie (i boje hráče)

Výstup: DIR/<scénář>.jsonl (gitignore) a DIR/vysledky.md (patří do gitu).
Výchozí DIR: docs/playtests/runs/bots/<datum_čas>/. Godot hledá jako run_tests.py ($ZDZ_GODOT …).
Každý scénář = jeden proces Godotu, běží po jednom. Není součástí run_tests.py (je pomalý).
"""
from __future__ import annotations

import argparse
import json
import shutil
import subprocess
import sys
import time
from datetime import datetime
from pathlib import Path

import analyze_runs as ar
from zdz_paths import GAME, ROOT, godot

SCENARIOS = ar.BOT_SCENARIOS
OUT_ROOT = ROOT / "docs" / "playtests" / "runs" / "bots"
RUNNER = "res://tests/bot_runner.gd"
# Rezerva na start Godotu + násobek limitu (headless s --fixed-fps běží rychleji než reálný čas,
# na pomalém stroji i pomaleji).
TIMEOUT_BASE = 60
TIMEOUT_FACTOR = 3


def select_scenarios(catalog: dict, which: str) -> list[dict]:
    """`all`, nebo jména / ID oddělená čárkou (ID bez ohledu na velikost písmen), v pořadí katalogu."""
    scenarios = catalog.get("scenarios", [])
    if which == "all":
        return list(scenarios)
    wanted = [w.strip() for w in which.split(",") if w.strip()]
    chosen = []
    for w in wanted:
        match = [s for s in scenarios if s["name"] == w or s["id"].lower() == w.lower()]
        if not match:
            # Rodina variant: „P6“ = P6a, P6b … (ID + malé písmeno).
            match = [s for s in scenarios if s["id"].lower().startswith(w.lower())
                     and s["id"][len(w):].isalpha() and s["id"][len(w):].islower()]
        if not match:
            names = ", ".join(f"{s['id']} {s['name']}" for s in scenarios)
            raise SystemExit(f"Neznámý scénář '{w}'. Jsou: {names}")
        chosen.extend(m for m in match if m not in chosen)
    return [s for s in scenarios if s in chosen]


def godot_command(exe: str, game: Path, name: str, repeat: int, seed: int, out: Path,
                  tune: list[str] | None = None) -> list[str]:
    return [exe, "--headless", "--fixed-fps", "60", "--path", str(game), "-s", RUNNER, "--",
            f"--scenario={name}", f"--repeat={repeat}", f"--seed={seed}", f"--out={out.as_posix()}"] + [
            f"--tune={t}" for t in (tune or [])]


def timeout_for(scenario: dict, repeat: int) -> int:
    return TIMEOUT_BASE + repeat * int(scenario["limit"]) * TIMEOUT_FACTOR


def run_one(exe: str, scenario: dict, repeat: int, seed: int, out: Path,
            tune: list[str] | None = None) -> Path | None:
    """Odehraje scénář v jednom procesu; záznam přesune do `out/<jméno>.jsonl`."""
    tmp = out / scenario["name"]
    if tmp.exists():
        shutil.rmtree(tmp)
    tmp.mkdir(parents=True)
    started = time.monotonic()
    try:
        proc = subprocess.run(godot_command(exe, GAME, scenario["name"], repeat, seed, tmp, tune),
                              capture_output=True, text=True, encoding="utf-8", errors="replace",
                              timeout=timeout_for(scenario, repeat))
        log = proc.stdout + proc.stderr
        failed = proc.returncode != 0
    except subprocess.TimeoutExpired as e:
        log = (e.stdout or b"").decode("utf-8", "replace") if isinstance(e.stdout, bytes) else (e.stdout or "")
        failed = True
        log += "\n[bot_runs] časový limit procesu vypršel"
    for line in log.splitlines():
        if line.startswith("[bot]") or "SCRIPT ERROR" in line or line.startswith("ERROR"):
            print("   " + line)
    records = sorted(tmp.glob("*.jsonl"))
    if not records:
        print(f"   {scenario['id']} {scenario['name']}: žádný záznam" + (" (proces selhal)" if failed else ""))
        return None
    target = out / f"{scenario['name']}.jsonl"
    records[-1].replace(target)
    shutil.rmtree(tmp, ignore_errors=True)
    print(f"   {scenario['id']} {scenario['name']}: {time.monotonic() - started:.0f} s"
          + (" (proces skončil chybou)" if failed else ""))
    return target


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--scenario", default="all", help="jméno nebo ID scénáře, víc čárkou, nebo all")
    parser.add_argument("--repeat", type=int, default=5, help="opakování každého scénáře (jiné semínko)")
    parser.add_argument("--seed", type=int, default=1000, help="základ semínek (opakování k = seed + k)")
    parser.add_argument("--out", type=Path, help="výstupní složka (výchozí docs/playtests/runs/bots/<čas>)")
    parser.add_argument("--tune", action="append", default=[], metavar="tune_JMÉNO=HODNOTA",
                        help="přepis tune_* zombie a boje hráče (Melee) pro všechny scénáře (A/B běh), smí se opakovat")
    args = parser.parse_args()

    catalog = json.loads(SCENARIOS.read_text(encoding="utf-8"))
    chosen = select_scenarios(catalog, args.scenario)
    # Relativní --out vůči aktuální složce: Godot běží s --path game a relativní cestu by bral od game/.
    out: Path = (args.out or OUT_ROOT / datetime.now().strftime("%Y-%m-%d_%H-%M")).resolve()
    out.mkdir(parents=True, exist_ok=True)
    exe = godot()
    print(f"[bot_runs] {len(chosen)} scénářů × {args.repeat} → {out}")
    files = [f for s in chosen if (f := run_one(exe, s, args.repeat, args.seed, out, args.tune)) is not None]
    if not files:
        sys.exit("Žádný záznam, není co vyhodnotit.")
    note = (f"Bot (tools/bot_runs.py), {args.repeat} opakování, semínka {args.seed + 1}…{args.seed + args.repeat}. "
            f"Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md."
            + (f" Přepis tune: {', '.join(args.tune)}." if args.tune else ""))
    table = ar.write_scenarios(files, out / "vysledky.md", out.name, ar.scenario_goals(SCENARIOS), note)
    print(table.read_text(encoding="utf-8"))
    print(f"[bot_runs] tabulka: {table}")


if __name__ == "__main__":
    main()
