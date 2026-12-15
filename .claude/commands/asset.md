---
description: Vytvoří nebo upraví generovaný low-poly model
argument-hint: <co za model, např. "popelnice zelená a modrá">
---

Model: $ARGUMENTS

1. Přečti `docs/art-style.md` (měřítko, rozpočet trojúhelníků, pojmenování) a `art/palette/palette.json`.
2. Rozhodni: stačí nový záznam v `art/assets.toml` s parametry existujícího generátoru,
   nebo je potřeba nový generátor v `art/blender/generators/`? Nový generátor kopíruje strukturu
   `panelak.py` (`DEFAULTS`, `build(p, b)`, `run_generator`), používá jen `Builder` a barvy podle jména.
3. Přidej asset(y) do `art/assets.toml`.
4. Spusť `python tools/build_assets.py <jméno> --preview` (bez Blenderu přidej `--bpy`).
5. **Podívej se na náhled** `art/previews/<jméno>.png`. Oprav proporce / barvy, dokud to nevypadá dobře.
   Zkontroluj počet trojúhelníků proti rozpočtu.
6. Pokud se má model objevit v greyboxu, přidej ho do `GENERATED` v `game/scenes/level/level_greybox.gd`.
7. CHANGELOG pod `[Unreleased]`, sekce „Grafika“. Ukaž mi náhled.
