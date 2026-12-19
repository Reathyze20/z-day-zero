"""Spustí headless testy Godotu (game/tests/test_*.gd), kouřový test hry (tools/smoke_test.py), testy nástrojů (tools/tests/test_*.py),
strážce architektury (tools/check_architecture.py)
a kontroly knihovny generátorů (art/blender/tests/check_*.py) v Blenderu.

Použití: python tools/run_tests.py
Godot hledá v: $ZDZ_GODOT → .vscode/settings.json (zdz.godotPath) → PATH.
"""
from __future__ import annotations

import subprocess
import sys

import smoke_test
from zdz_paths import ART, GAME, ROOT, blender, godot


def main() -> None:
    exe = godot()
    # Import zajistí, že jsou naimportované .glb a skripty před spuštěním testů.
    subprocess.run([exe, "--headless", "--import", "--path", str(GAME)], capture_output=True)
    proc = subprocess.run([exe, "--headless", "--path", str(GAME), "-s", "res://tests/test_runner.gd"],
                          capture_output=True, text=True, encoding="utf-8", errors="replace")
    sys.stdout.write(proc.stdout)
    sys.stderr.write(proc.stderr)
    code = proc.returncode
    # Chyba skriptu uvnitř testu (parse error, neplatné volání) nesmí projít jako zelená.
    if "SCRIPT ERROR" in proc.stdout + proc.stderr:
        print("[zdz-test] V logu je SCRIPT ERROR, testy se berou jako selhané", file=sys.stderr)
        code = code or 1

    # Kouřový test: hlavní scéna naběhne bez okna a projede scénáře F6 bez chyby v logu.
    smoke = smoke_test.run()
    code = code or smoke

    # Testy nástrojů v Pythonu (např. klasifikace budov pro město z OSM/RÚIAN).
    tools_tests = subprocess.run([sys.executable, "-m", "unittest", "discover", "-s", str(ROOT / "tools" / "tests"), "-p", "test_*.py"])
    code = code or tools_tests.returncode

    # Strážce architektury [zdz-arch]: dluh z tools/architecture_baseline.json nesmí růst (docs/architektura.md).
    arch = subprocess.run([sys.executable, str(ROOT / "tools" / "check_architecture.py")])
    code = code or arch.returncode

    # Kontroly generátorů. Bez Blenderu se přeskočí (a řekne se to nahlas).
    try:
        bl = blender()
    except SystemExit:
        print("[zdz-check] Blender nenalezen, kontroly generátorů přeskočeny")
    else:
        for check in sorted((ART / "blender" / "tests").glob("check_*.py")):
            result = subprocess.run([bl, "-b", "--factory-startup", "--python-exit-code", "1", "-P", str(check)])
            code = code or result.returncode
    sys.exit(code)


if __name__ == "__main__":
    main()
