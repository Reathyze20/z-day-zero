---
description: Uzavře milník a vydá novou verzi
argument-hint: <patch | minor | major | X.Y.Z>
---

Vydání: $ARGUMENTS (výchozí `patch`)

1. Ověř, že `python tools/run_tests.py` prochází. Když ne, zastav se.
2. Zkontroluj `docs/roadmap.md`: splňuje aktuální milník kritéria „Hotovo, když“? Vypiš, co ano a co ne.
   Pokud něco chybí, zeptej se, jestli i tak vydat.
3. Zkontroluj, že ve hře není žádný asset `tmp_*` (pokud jde o veřejné vydání).
4. `python tools/bump_version.py $ARGUMENTS`.
5. Učesej novou sekci v `CHANGELOG.md` (Přidáno / Změněno / Opraveno / Grafika).
6. V `docs/roadmap.md` označ milník ✅.
7. Navrhni commit `release: vX.Y.Z` a tag `vX.Y.Z` – commit a tag udělej, až to potvrdím.
