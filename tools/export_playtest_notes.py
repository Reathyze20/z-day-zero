"""Převede poznámky z hraní (F2 ve hře) do docs/playtests/.

Použití:
    python tools/export_playtest_notes.py               # čte user://playtest_notes.json
    python tools/export_playtest_notes.py cesta.json    # nebo zadaný soubor
    python tools/export_playtest_notes.py --clear       # po exportu smaže zdrojový soubor

Poznámky se seskupí podle verze hry a zapíšou do docs/playtests/<datum>-v<verze>-poznamky.md.
"""
from __future__ import annotations

import argparse
import json
import os
import sys
from collections import defaultdict
from datetime import date
from pathlib import Path

from zdz_paths import ROOT

PLAYTESTS = ROOT / "docs" / "playtests"
# Godot ukládá user:// podle názvu projektu (config/name v project.godot).
DEFAULT_SOURCE = Path(os.environ.get("APPDATA", "")) / "Godot" / "app_userdata" / "Z Day Zero" / "playtest_notes.json"


def render(notes: list[dict], version: str, day: str) -> str:
    lines = [f"# Poznámky z hraní, v{version}, {day}", "", "Zdroj: F2 ve hře. Čas = sekundy od startu hry.", ""]
    for n in sorted(notes, key=lambda x: x.get("time", 0)):
        x, y, z = (n.get("position") or [0, 0, 0])[:3]
        lines.append(f"- **{n.get('time', 0):.0f} s** [{x:.1f}; {z:.1f}] {n.get('text', '')}")
    return "\n".join(lines) + "\n"


def export(source: Path, day: str | None = None) -> list[Path]:
    notes = json.loads(source.read_text(encoding="utf-8"))
    if not isinstance(notes, list):
        raise SystemExit(f"{source}: očekávám pole poznámek")
    by_version: dict[str, list[dict]] = defaultdict(list)
    for n in notes:
        by_version[str(n.get("version", "?"))].append(n)
    day = day or date.today().isoformat()
    PLAYTESTS.mkdir(parents=True, exist_ok=True)
    written = []
    for version, items in by_version.items():
        out = PLAYTESTS / f"{day}-v{version}-poznamky.md"
        out.write_text(render(items, version, day), encoding="utf-8")
        written.append(out)
    return written


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("source", nargs="?", type=Path, default=DEFAULT_SOURCE)
    parser.add_argument("--clear", action="store_true", help="po exportu smazat zdrojový soubor")
    args = parser.parse_args()
    if not args.source.exists():
        raise SystemExit(f"Žádné poznámky: {args.source} neexistuje")
    for out in export(args.source):
        print(f"✔ {out.relative_to(ROOT)}")
    if args.clear:
        args.source.unlink()


if __name__ == "__main__":
    main()
