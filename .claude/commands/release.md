---
description: Uzavře milník a vydá novou verzi
argument-hint: <patch | minor | major | X.Y.Z>
---

Vydání: $ARGUMENTS (výchozí `patch`)

1. Ověř, že `python tools/run_tests.py` prochází. Když ne, zastav se.
2. Zkontroluj `docs/bugs.md` (otevřené bugy „blokuje“ = nevydávat) a `docs/decisions/log.md`
   (byl k milníku zapsaný verdikt z playtestu?). Zkontroluj `docs/roadmap.md`: splňuje aktuální milník kritéria „Hotovo, když“? Vypiš, co ano a co ne.
   Pokud něco chybí, zeptej se, jestli i tak vydat.
3. Zkontroluj, že ve hře není žádný asset `tmp_*` (pokud jde o veřejné vydání). U veřejného vydání
   na Steamu musí prohlášení o AI obsahu odpovídat ADR 0002 (Tripo u postav).
4. `python tools/bump_version.py $ARGUMENTS`.
5. Učesej novou sekci v `CHANGELOG.md` (Přidáno / Změněno / Opraveno / Grafika).
6. V `docs/roadmap.md` označ milník ✅.
7. Zapiš vydání do `docs/decisions/log.md`. Milník má trvat max 1 týden, při překročení to uveď.
8. Navrhni commit `release: vX.Y.Z` a tag `vX.Y.Z` – commit a tag udělej, až to potvrdím.
