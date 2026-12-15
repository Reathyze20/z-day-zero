"""Spustí hru nebo editor s projektem game/.

Použití:
    python tools/run_godot.py            # spustí hru
    python tools/run_godot.py --editor   # otevře editor
"""
from __future__ import annotations

import subprocess
import sys

from zdz_paths import GAME, godot


def main() -> None:
    args = [godot(), "--path", str(GAME)]
    if "--editor" in sys.argv:
        args.append("-e")
    sys.exit(subprocess.run(args).returncode)


if __name__ == "__main__":
    main()
