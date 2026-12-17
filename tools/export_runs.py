"""Zkopíruje záznamy pokusů (RunRecorder ve hře, debug build) do docs/playtests/runs/.

Použití:
    python tools/export_runs.py                 # z user://runs (%APPDATA%/Godot/app_userdata/Z Day Zero/runs)
    python tools/export_runs.py cesta/k/runs    # nebo ze zadané složky
    python tools/export_runs.py --analyze       # po kopii rovnou souhrn (tools/analyze_runs.py)
    python tools/export_runs.py --intensity     # po kopii HTML graf intenzity a předzvěsti fronty

Kopíruje jen nové nebo změněné soubory (jiná velikost, záznam se během hry prodlužuje).
Surové .jsonl jsou v .gitignore, do gitu patří souhrny .md z analyze_runs.py.
"""
from __future__ import annotations

import argparse
import os
import shutil
import sys
from pathlib import Path

from zdz_paths import ROOT

RUNS = ROOT / "docs" / "playtests" / "runs"
# Godot ukládá user:// podle názvu projektu (config/name v project.godot).
DEFAULT_SOURCE = Path(os.environ.get("APPDATA", "")) / "Godot" / "app_userdata" / "Z Day Zero" / "runs"


def export(source: Path, dest: Path) -> list[Path]:
    """Zkopíruje *.jsonl ze `source` do `dest`, které tam chybí nebo mají jinou velikost."""
    dest.mkdir(parents=True, exist_ok=True)
    copied = []
    for f in sorted(source.glob("*.jsonl")):
        out = dest / f.name
        if out.exists() and out.stat().st_size == f.stat().st_size:
            continue
        shutil.copy2(f, out)
        copied.append(out)
    return copied


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("source", nargs="?", type=Path, default=DEFAULT_SOURCE)
    parser.add_argument("--analyze", action="store_true", help="po kopii vyrobit souhrny .md")
    parser.add_argument("--intensity", action="store_true", help="po kopii vyrobit graf intenzity .intenzita.html")
    args = parser.parse_args()
    if not args.source.is_dir():
        raise SystemExit(f"Žádné záznamy: {args.source} neexistuje")
    copied = export(args.source, RUNS)
    for out in copied:
        print(f"✔ {out.relative_to(ROOT)}")
    if not copied:
        print("Nic nového.")
    if args.analyze and copied:
        import analyze_runs
        for out in copied:
            print(f"✔ {analyze_runs.write_summary(out).relative_to(ROOT)}")
    if args.intensity:
        import intensity_graph
        for out in copied:
            print(f"✔ {intensity_graph.write_graph(out).relative_to(ROOT)}")


if __name__ == "__main__":
    main()
