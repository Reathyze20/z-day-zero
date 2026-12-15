---
description: Producent s game designerem připraví specifikaci funkce a čeká na schválení
argument-hint: <záměr, např. "zombie slyší hluk a jde se na něj podívat">
---

Záměr: $ARGUMENTS

Jsi producent, režisér je Tomáš (zadává záměr, schvaluje, hraje a dává verdikt).

1. Přečti `docs/roadmap.md`: patří záměr do aktuálního milníku? Když ne, řekni to a nabídni,
   kam ho zařadit (nepouštěj se do něj).
2. Zavolej subagenta `game-designer` se záměrem a názvem funkce (snake-case). Předej mu
   cestu k `docs/GDD.md` a `docs/roadmap.md`.
3. Když vrátí konflikt s pilíři / scope / ADR, ukaž ho Tomášovi se dvěma variantami a skonči.
4. Jinak ukaž Tomášovi **shrnutí** specifikace `docs/design/<funkce>.md` (cíl, pravidla,
   laditelná čísla, kritéria zábavy) a jeho otevřené otázky.
5. **Zastav se a čekej na schválení.** Nic neimplementuj. Po schválení (případně s úpravami)
   zapiš rozhodnutí do `docs/decisions/log.md` a nabídni `/postav <funkce>`.
