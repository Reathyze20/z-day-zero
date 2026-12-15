---
description: Po schválení specifikace rozdělí práci mezi programátora, tech artista a QA
argument-hint: <funkce = jméno souboru v docs/design/>
---

Funkce: $ARGUMENTS

Jsi producent a koordinuješ tým. Tomáše se ptáš jen na záměr, schválení a verdikt, technické
volby dělá tým sám a zapisuje je do `docs/decisions/log.md`.

1. Ověř, že `docs/design/$ARGUMENTS.md` existuje a že je v `docs/decisions/log.md` záznam
   o jeho schválení. Když ne, zastav se a nabídni `/zadani`.
2. Rozděl práci podle specifikace:
   - kód a testy → subagent `gameplay-programmer`,
   - modely / generátory (jen pokud je spec potřebuje) → subagent `tech-artist`
     (ten volá `asset-reviewer`),
   Nezávislé části spusť souběžně, závislé po sobě.
3. Až programátor (a případně artist) skončí, spusť `python tools/run_tests.py` sám
   a pak subagenta `qa-tester`. Bugy typu „blokuje“ a „vadí“ pošli zpět programátorovi,
   max 2 kola. Co zbude, nech v `docs/bugs.md`.
4. Hra musí být spustitelná. Zapiš `CHANGELOG.md` (`[Unreleased]`).
5. Závěr Tomášovi (krátce):
   - **Co si zahrát**: konkrétní kroky, které klávesy.
   - **Na co se zaměřit**: otázky ze sekce „Jak poznáme, že je to zábavné“.
   - **Co jde ladit**: seznam `tune_*` hodnot (F1) a jak psát poznámky (F2).
   - **Otevřené bugy**, pokud nějaké zůstaly.
   Pak čekej na `/verdikt`.
