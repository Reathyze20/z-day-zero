"""Spustí headless testy Godotu (game/tests/test_*.gd).

Použití: python tools/run_tests.py
Godot hledá v: $ZDZ_GODOT → .vscode/settings.json (zdz.godotPath) → PATH.
"""
from __future__ import annotations

import subprocess
import sys

from zdz_paths import GAME, godot


def main() -> None:
    exe = godot()
    # Import zajistí, že jsou naimportované .glb a skripty před spuštěním testů.
    subprocess.run([exe, "--headless", "--import", "--path", str(GAME)], capture_output=True)
    proc = subprocess.run([exe, "--headless", "--path", str(GAME), "-s", "res://tests/test_runner.gd"])
    sys.exit(proc.returncode)


if __name__ == "__main__":
    main()
