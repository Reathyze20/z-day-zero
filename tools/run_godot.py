"""Spustí hru nebo editor s projektem game/.

Použití:
    python tools/run_godot.py            # spustí hru
    python tools/run_godot.py --editor   # otevře editor
    python tools/run_godot.py --scenario pozorovani   # hra rovnou ve scénáři F6 (id ze scripts/debug/scenarios.gd)
"""
from __future__ import annotations

import subprocess
import sys

from zdz_paths import GAME, godot


def main() -> None:
    args = [godot(), "--path", str(GAME)]
    if "--editor" in sys.argv:
        args.append("-e")
    elif "--scenario" in sys.argv:
        i = sys.argv.index("--scenario")
        if i + 1 < len(sys.argv):
            args += ["--", f"--scenario={sys.argv[i + 1]}"]
    sys.exit(subprocess.run(args).returncode)


if __name__ == "__main__":
    main()
