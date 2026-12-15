---
description: Vytvoří nebo upraví generovaný low-poly model (se smyčkou kontroly kvality)
argument-hint: <co za model, např. "popelnice zelená a modrá">
---

Model: $ARGUMENTS

Práci dělá role `tech-artist` (viz `.claude/agents/tech-artist.md`). Voláš-li `/asset` samostatně, jsi
producent a postup níže odpovídá jeho krokům. V toku `/zadani` → `/postav` ho spouští `/postav`.
Režisér schvaluje jen vzhled (náhled + verdikt), technické volby zapisuj do `docs/decisions/log.md`.

1. Přečti `docs/art-style.md` (měřítko, rozpočet trojúhelníků, pojmenování) a `art/palette/palette.json`.
   Mrkni do `docs/references/`, jestli k modelu existují reference.
2. Rozhodni: stačí nový záznam v `art/assets.toml` s parametry existujícího generátoru,
   nebo je potřeba nový generátor v `art/blender/generators/`? Nový generátor kopíruje strukturu
   `panelak.py` (`DEFAULTS`, `build(p, b)`, `run_generator`), používá jen `Builder` a barvy podle jména.
3. Přidej asset(y) do `art/assets.toml`.
4. **Smyčka kontroly kvality, max 3 kola:**
   1. Spusť `python tools/build_assets.py <jméno> --preview` (bez Blenderu přidej `--bpy`).
      Náhled `art/previews/<jméno>.png` je mřížka 2×2 (zepředu, zezadu, shora, izometricky).
   2. Zavolej subagenta `asset-reviewer` a předej mu jméno assetu a řádek s počtem
      trojúhelníků z výstupu buildu.
   3. Verdikt **OK** → konec smyčky. Verdikt **PŘEPRACOVAT** → oprav generátor (nebo parametry
      v `assets.toml`) podle jeho připomínek a jdi na další kolo. Když s připomínkou nesouhlasíš
      (např. odporuje GDD nebo vědomému rozhodnutí), nech ji být a napiš proč.
   4. Po 3. kole skonči i bez verdiktu OK a v závěru vypiš nevyřešené připomínky.
5. Podívej se na finální náhled sám a zkontroluj počet trojúhelníků proti rozpočtu.
6. Pokud se má model objevit v greyboxu, přidej ho do `GENERATED` v `game/scenes/level/level_greybox.gd`.
7. CHANGELOG pod `[Unreleased]`, sekce „Grafika“.
8. **Ukaž mi výsledný náhled a poslední verdikt** (kolik kol proběhlo, co se měnilo).
