# ADR 0001: Godot 4 a struktura repozitáře

- **Stav:** přijato
- **Datum:** 2026-12-15

## Kontext

Sólo vývojář, programátorské zázemí, hra ve 3D low-poly s pohledem shora.
Potřeba úzce spolupracovat s AI (Claude Code, Godot MCP).

## Rozhodnutí

- **Engine: Godot 4 s GDScriptem.** Zdarma, bez poplatků z tržeb, scény
  i projekt v textových souborech (dobře se verzují a AI je umí číst a měnit),
  napojení na Claude přes godot-ai MCP.
- **Godot projekt v podsložce `game/`.** Zdrojová grafika (`art/`) a nástroje
  (`tools/`) leží mimo, aby je Godot neimportoval.
- **Modely se do hry dostávají jen přes pipeline** (`tools/build_assets.py`)
  jako `.glb`. Ve `game/assets/models/` se nic neupravuje ručně.

## Důsledky

- Kdo chce změnit model, mění generátor nebo `.blend` zdroj a pustí build.
- C# (.NET verze Godotu) nepoužíváme, dokud k tomu nebude silný důvod.
