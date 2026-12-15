---
description: Naplánuje a implementuje herní funkci podle roadmapy
argument-hint: <popis funkce nebo verze z roadmapy, např. "0.0.2 hráč">
---

Úkol: $ARGUMENTS

1. Přečti `docs/roadmap.md` a `docs/GDD.md`. Najdi milník / funkci, které se úkol týká,
   a jeho kritéria „Hotovo, když“.
2. Zkontroluj, že úkol nejde proti design pilířům ani proti „Co NEDĚLÁME“. Pokud ano, zastav se a řekni proč.
3. Napiš krátký plán: které soubory vzniknou / změní se, jaké `@export` hodnoty, jaké signály,
   jaké testy, jak to ověříme ve hře. Počkej na moje OK.
4. Implementuj v malých krocích. Čistou logiku dej do `static func` a otestuj.
5. Spusť `python tools/run_tests.py`. Když je otevřený Godot editor, spusť hru přes godot-ai MCP,
   zkontroluj logy a udělej screenshot.
6. Zapiš změnu do `CHANGELOG.md` pod `[Unreleased]`.
7. Shrň: co je hotové, co si mám vyzkoušet ručně (konkrétní kroky), co zbývá do konce milníku.
