---
description: Zpracuje poznámky z hraní (+ F2), navrhne úpravy a zapíše rozhodnutí
argument-hint: <volné poznámky z hraní>
---

Poznámky z playtestu: $ARGUMENTS

0. Spusť `python tools/review_board.py --summary`: verdikty Tomáše z review boardu
   (Schválit / Přepracovat + poznámky k assetům a screenshotům). „Přepracovat“ zahrň do
   návrhu úprav, schválené neměň.
1. Když existuje `user://playtest_notes.json` (Windows: `%APPDATA%\Godot\app_userdata\Z Day Zero\`),
   spusť `python tools/export_playtest_notes.py`, který poznámky z F2 převede do
   `docs/playtests/`. Přečti výsledek.
1a. Spusť `python tools/export_runs.py --analyze` (záznamy pokusů z `RunRecorder`) a přečti
   souhrny `docs/playtests/runs/*.md` od posledního verdiktu: výsledky, poměr zásahů, stavy
   zombie a hlavně **Nálezy** (kroužení, ztráta zblízka, zaseknutí…). Technické poznatky
   z dat vytáhni sám, Tomáše se ptej jen na pocit. Na mapu `--html` se podívej u sporných míst.
2. Ulož Tomášovy poznámky i poznámky z F2 do `docs/playtests/<YYYY-MM-DD>-v<VERSION>.md`:
   **Kdo hrál / jak dlouho · Co bylo zábavné · Co frustrovalo / nudilo · Bugy (kroky) · Nápady**.
3. Každý bod porovnej s pilíři v `docs/GDD.md` a s kritérii „Jak poznáme, že je to zábavné“
   ve specifikaci z `docs/design/`.
4. Navrhni max 5 úprav seřazených podle dopadu na otázku pilotu
   („Je zábavné utíkat, schovávat se a vracet se domů s lootem?“). Rozliš:
   **ladění čísel** (změna `tune_*`, nové presety v `game/presets/`) × **změna pravidel** × **bug**.
5. Bugy zapiš do `docs/bugs.md`. Nápady jen zapiš, neimplementuj.
6. Zeptej se Tomáše, které úpravy schvaluje. Schválená rozhodnutí zapiš do
   `docs/decisions/log.md` (datum, rozhodnutí, důvod) a nabídni další `/zadani` nebo `/postav`.
