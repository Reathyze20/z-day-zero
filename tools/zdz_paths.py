"""Sdílené cesty a hledání nástrojů (Godot, Blender) pro skripty v tools/."""
from __future__ import annotations

import json
import os
import shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GAME = ROOT / "game"
ART = ROOT / "art"
PALETTE_JSON = ART / "palette" / "palette.json"
PALETTE_PNG = ART / "palette" / "palette.png"
ASSETS_TOML = ART / "assets.toml"
GENERATORS = ART / "blender" / "generators"
BLENDER_LIB = ART / "blender" / "lib"
MODELS_OUT = GAME / "assets" / "models"
VERSION_FILE = ROOT / "VERSION"


def _from_vscode_settings(key: str) -> str | None:
    settings = ROOT / ".vscode" / "settings.json"
    if not settings.exists():
        return None
    try:
        # settings.json smí mít komentáře // – odstraníme je.
        lines = [ln for ln in settings.read_text(encoding="utf-8").splitlines() if not ln.strip().startswith("//")]
        value = json.loads("\n".join(lines)).get(key)
        return value or None
    except (json.JSONDecodeError, OSError):
        return None


def _windows_installs(patterns: list[str]) -> str | None:
    """Najde nejnovější instalaci podle glob vzoru v běžných složkách programů."""
    roots = [os.environ.get("ProgramFiles"), os.environ.get("ProgramFiles(x86)"),
             os.environ.get("LOCALAPPDATA") and str(Path(os.environ["LOCALAPPDATA"]) / "Programs")]
    matches: list[Path] = []
    for root in roots:
        if root:
            for pattern in patterns:
                matches.extend(Path(root).glob(pattern))
    return str(sorted(matches)[-1]) if matches else None


def find_tool(env_var: str, vscode_key: str, names: list[str], install_globs: list[str] | None = None) -> str:
    """Pořadí: proměnná prostředí → .vscode/settings.json → PATH → běžná instalace."""
    for candidate in (os.environ.get(env_var), _from_vscode_settings(vscode_key)):
        if candidate and Path(candidate).exists():
            return candidate
    for name in names:
        found = shutil.which(name)
        if found:
            return found
    if install_globs:
        found = _windows_installs(install_globs)
        if found:
            return found
    raise SystemExit(
        f"Nenašel jsem {names[0]}. Nastav {env_var} nebo '{vscode_key}' v .vscode/settings.json."
    )


def godot() -> str:
    return find_tool("ZDZ_GODOT", "zdz.godotPath", ["godot", "godot4", "Godot"])


def blender() -> str:
    return find_tool(
        "ZDZ_BLENDER", "zdz.blenderPath", ["blender", "Blender"],
        ["Blender Foundation/Blender */blender.exe"],
    )
