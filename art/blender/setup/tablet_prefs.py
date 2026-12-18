"""Nastaví Blender pro sochání perem (tablet) a uloží uživatelské předvolby.

Spouštět BEZ --factory-startup, ať se načtou a zachovají stávající předvolby:

    blender -b --python-exit-code 1 -P art/blender/setup/tablet_prefs.py

Mění jen věci vypsané níže. Každou změnu vypíše (staré → nové). Co v této verzi
Blenderu neexistuje, přeskočí s varováním místo pádu.
"""
from __future__ import annotations

import bpy

prefs = bpy.context.preferences

# (cesta k vlastnosti, hodnota, proč)
SETTINGS = [
    # --- pero -------------------------------------------------------------------------
    ("inputs.tablet_api", "AUTOMATIC", "Windows Ink, a když nejde, Wintab (starý ovladač Wacom)"),
    ("inputs.use_mouse_emulate_3_button", True, "Alt + tah perem = otáčení pohledu (pero nemá kolečko)"),
    # --- navigace jako v ZBrushi: otáčí se kolem místa, kde se socha ----------------------
    ("inputs.use_mouse_depth_navigate", True, "Auto Depth: zoom a otáčení podle povrchu pod perem"),
    ("inputs.use_zoom_to_mouse", True, "zoom míří tam, kde je pero"),
    ("inputs.use_rotate_around_active", True, "v sochání otáčí kolem posledního tahu"),
    ("inputs.view_rotate_method", "TURNTABLE", "otáčení jako točna, hlava zůstane nahoře"),
    # --- bezpečí ------------------------------------------------------------------------
    ("edit.undo_steps", 64, "víc kroků zpět (výchozí 32)"),
    ("filepaths.save_version", 2, "při uložení nechá 2 zálohy .blend1 / .blend2"),
    ("filepaths.use_auto_save_temporary_files", True, "automatická záloha rozdělané práce"),
    ("filepaths.auto_save_time", 2, "záloha každé 2 minuty"),
    # --- vzhled -------------------------------------------------------------------------
    ("view.show_navigate_ui", True, "navigační kolečko vpravo nahoře, jde tahat perem"),
    ("view.show_tooltips_python", False, "tooltipy bez Python cest, méně šumu"),
]


def _resolve(path: str):
    owner_path, attr = path.rsplit(".", 1)
    owner = prefs
    for part in owner_path.split("."):
        owner = getattr(owner, part)
    return owner, attr


changed = 0
for path, value, why in SETTINGS:
    try:
        owner, attr = _resolve(path)
        old = getattr(owner, attr)
    except AttributeError:
        print(f"[tablet_prefs] PŘESKOČENO {path}: v této verzi Blenderu neexistuje")
        continue
    if old != value:
        setattr(owner, attr, value)
        changed += 1
    print(f"[tablet_prefs] {path}: {old!r} -> {value!r}  ({why})")

prefs.use_preferences_save = True
bpy.ops.wm.save_userpref()
print(f"[tablet_prefs] uloženo, změněno {changed} položek")
