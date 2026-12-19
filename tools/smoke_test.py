"""Kouřový test hry: spustí bez okna scénu proměny (aréna) a projede všechny scénáře F6 (každý
pár sekund), pak hlavní scénu (od 0.0.12 pilot ve městě s novým seedem), hřiště a hřiště pohybu
(scénář F6 s vlastní scénou) na `MAIN_FRAMES` snímků. Selže, když hra spadne,
nedoběhne nebo v logu je chyba skriptu či enginu.

Použití: python tools/smoke_test.py
Volá se i z tools/run_tests.py, takže běží před commitem i v CI.
"""
from __future__ import annotations

import re
import subprocess
import sys

from zdz_paths import GAME, godot

TIMEOUT_S = 180
OK_MARKER = "[smoke] ok"
# Scéna s menu scénářů F6 (hlavní scéna je hřiště bez menu).
SCENARIO_SCENE = "res://scenes/level/zombie_arena.tscn"
# Hřiště pohybu (Tělo a útěk, pravidlo 76): scénář F6, který přepne scénu, smoke v aréně ho přeskočí.
MOVEMENT_SCENE = "res://scenes/level/movement_playground.tscn"
# Procedurální město (0.0.4b): výřez Dobříše s pevným seedem.
CITY_SCENE = "res://scenes/level/city.tscn"
CITY_SEED = "CZ-7K3QX"
# Plocha šíření (0.0.9a): scéna běží sama, hlídají se chyby v logu.
SPREAD_SCENE = "res://scenes/level/sireni_plocha.tscn"
# Město se šířením (pilot, od 0.0.12 hlavní scéna bez pevného seedu): smoke ho pouští s CZ-7K3QX.
CITY_SPREAD_SCENE = "res://scenes/level/city_spread.tscn"
# Hřiště (hlavní scéna do 0.0.11, dál přes F6).
PLAYGROUND_SCENE = "res://scenes/level/playground.tscn"
# Evakuace (0.0.10): scénář F6 „evakuace“ až ke konečné obrazovce (hráč projde průchodem).
EVAC_ARG = "--smoke-evac"
EVAC_MARKER = "[evac-smoke] ok"
# Testovací ulice interiérů (0.0.5a): budovy z plánu, dveře, průhled a obrysy.
INTERIOR_SCENE = "res://scenes/building/interior_street.tscn"
# Proud padá (0.0.9b, F6 klávesa 0): byt v noci, výpadek za 60 s; běží přes výpadek (pevných 60 snímků/s).
PROUD_SCENE = "res://scenes/building/proud_byt.tscn"
PROUD_FRAMES = 4500
# Živý roh (0.0.11, F6 klávesa -): roh budovy, hlouček 6 zombií, plot.
LIVE_CORNER_SCENE = "res://scenes/level/zivy_roh.tscn"
# Tlačení nábytku (0.0.7 Domov, pravidlo 16): skříň nikdy neprojde zdí ani nepostrčí zombii.
PUSH_SMOKE = "res://tests/push_smoke.gd"
PUSH_MARKER = "[push] OK"
# Kolik snímků běží hlavní scéna (pilot), než se hra sama ukončí (`--quit-after`).
MAIN_FRAMES = 600
# Řádky, které znamenají chybu (Godot píše chyby jako „ERROR:“ a „SCRIPT ERROR:“).
ERROR_RE = re.compile(r"^(SCRIPT ERROR|ERROR|USER ERROR):", re.MULTILINE)


def find_errors(log: str) -> list[str]:
    """Chybové řádky z logu Godotu (i s řádkem „at:“, který po nich následuje)."""
    lines = log.splitlines()
    found: list[str] = []
    for i, line in enumerate(lines):
        if ERROR_RE.match(line):
            found.append(line)
            if i + 1 < len(lines) and lines[i + 1].strip().startswith("at:"):
                found.append(lines[i + 1])
    return found


def _godot(args: list[str]) -> tuple[int, str] | None:
    """Spustí Godot s `args`; vrátí (návratový kód, log), nebo None, když nedoběhl včas."""
    try:
        proc = subprocess.run([godot(), "--headless", "--path", str(GAME), *args],
                              capture_output=True, text=True, encoding="utf-8", errors="replace",
                              timeout=TIMEOUT_S)
    except subprocess.TimeoutExpired:
        return None
    return proc.returncode, proc.stdout + proc.stderr


def _check(name: str, result: tuple[int, str] | None, marker: str | None) -> int:
    """Vyhodnotí jeden běh: chyby v logu, návratový kód a (volitelně) značka konce."""
    if result is None:
        print(f"[zdz-smoke] {name}: hra nedoběhla do {TIMEOUT_S} s", file=sys.stderr)
        return 1
    code, log = result
    errors = find_errors(log)
    for line in errors:
        print(f"[zdz-smoke] {name}: {line}", file=sys.stderr)
    if code != 0:
        print(f"[zdz-smoke] {name}: hra skončila s kódem {code}", file=sys.stderr)
        return code or 1
    if marker is not None and marker not in log:
        print(f"[zdz-smoke] {name}: chybí značka konce, scénáře neproběhly", file=sys.stderr)
        return 1
    return 1 if errors else 0


def run() -> int:
    subprocess.run([godot(), "--headless", "--import", "--path", str(GAME)], capture_output=True)
    code = _check("aréna", _godot([SCENARIO_SCENE, "--", "--smoke"]), OK_MARKER)
    code = code or _check("hlavní scéna", _godot(["--quit-after", str(MAIN_FRAMES)]), None)
    code = code or _check("hřiště", _godot([PLAYGROUND_SCENE, "--quit-after", str(MAIN_FRAMES)]), None)
    code = code or _check("hřiště pohybu", _godot([MOVEMENT_SCENE, "--quit-after", str(MAIN_FRAMES)]), None)
    code = code or _check("město", _godot([CITY_SCENE, "--quit-after", str(MAIN_FRAMES), "--",
                                            f"--seed={CITY_SEED}"]), None)
    code = code or _check("plocha šíření", _godot([SPREAD_SCENE, "--quit-after", str(MAIN_FRAMES)]), None)
    code = code or _check("město se šířením", _godot([CITY_SPREAD_SCENE, "--quit-after", str(MAIN_FRAMES), "--",
                                                     f"--seed={CITY_SEED}"]), None)
    code = code or _check("evakuace", _godot([CITY_SPREAD_SCENE, "--", EVAC_ARG, f"--seed={CITY_SEED}"]), EVAC_MARKER)
    code = code or _check("ulice interiérů", _godot([INTERIOR_SCENE, "--quit-after", str(MAIN_FRAMES)]), None)
    code = code or _check("proud padá", _godot([PROUD_SCENE, "--fixed-fps", "60", "--quit-after", str(PROUD_FRAMES)]), None)
    code = code or _check("živý roh", _godot([LIVE_CORNER_SCENE, "--quit-after", str(MAIN_FRAMES)]), None)
    code = code or _check("tlačení nábytku", _godot(["--fixed-fps", "60", "-s", PUSH_SMOKE]), PUSH_MARKER)
    if code == 0:
        print("[zdz-smoke] ok: scénáře v aréně, hlavní scéna, hřiště, hřiště pohybu, město, plocha šíření, město se šířením"
              ", evakuace, ulice interiérů, proud padá, živý roh, tlačení nábytku"
              " proběhly bez chyby")
    return code


if __name__ == "__main__":
    sys.exit(run())
