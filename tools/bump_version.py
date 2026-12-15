"""Zvedne verzi hry na jednom místě a propíše ji všude.

Použití:
    python tools/bump_version.py patch      # 0.0.1 → 0.0.2
    python tools/bump_version.py minor      # 0.0.7 → 0.1.0
    python tools/bump_version.py major      # 0.9.3 → 1.0.0
    python tools/bump_version.py 0.2.0      # konkrétní verze

Upraví: VERSION, game/project.godot (application/config/version),
CHANGELOG.md (obsah [Unreleased] přesune pod novou verzi s dnešním datem).
Git tag vytvoř ručně po commitu: git tag vX.Y.Z
"""
from __future__ import annotations

import datetime as dt
import re
import sys

from zdz_paths import GAME, ROOT, VERSION_FILE

SEMVER = re.compile(r"^(\d+)\.(\d+)\.(\d+)$")


def next_version(current: str, part: str) -> str:
    if SEMVER.match(part):
        return part
    major, minor, patch = map(int, SEMVER.match(current).groups())
    if part == "major":
        return f"{major + 1}.0.0"
    if part == "minor":
        return f"{major}.{minor + 1}.0"
    if part == "patch":
        return f"{major}.{minor}.{patch + 1}"
    raise SystemExit("Použij patch | minor | major | X.Y.Z")


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    current = VERSION_FILE.read_text(encoding="utf-8").strip()
    new = next_version(current, sys.argv[1])

    VERSION_FILE.write_text(new + "\n", encoding="utf-8")

    project = GAME / "project.godot"
    text = project.read_text(encoding="utf-8")
    text, n = re.subn(r'^config/version=".*"$', f'config/version="{new}"', text, flags=re.M)
    if n == 0:
        text = text.replace("[application]\n", f'[application]\n\nconfig/version="{new}"\n', 1)
    project.write_text(text, encoding="utf-8")

    changelog = ROOT / "CHANGELOG.md"
    log = changelog.read_text(encoding="utf-8")
    today = dt.date.today().isoformat()
    log = log.replace("## [Unreleased]\n", f"## [Unreleased]\n\n## [{new}] - {today}\n", 1)
    changelog.write_text(log, encoding="utf-8")

    print(f"✔ {current} → {new}")
    print(f"  Doplň CHANGELOG.md, pak: git commit -am \"release: v{new}\" && git tag v{new}")


if __name__ == "__main__":
    main()
