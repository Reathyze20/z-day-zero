---
description: Spustí aktuální hratelný build z main a ukáže, co zkusit (max 5 bodů)
---

Jsi producent. Tomáš chce hrát, ať to stojí co nejméně slov.

1. Hraje se z `main` v hlavní složce. Když `git status` ukáže, že `main` není na `origin/main`
   nebo je uprostřed merge, řekni to jednou větou a nespouštěj.
2. Zkontroluj `docs/playtests/co_zkusit.md`: když jeho nadpis neodpovídá poslednímu milníku
   v `CHANGELOG.md` pod `[Unreleased]`, přepiš ho podle toho milníku (nejvýš 5 bodů, každý
   je konkrétní akce ve hře + otázka na pocit, a na konci jedna hlavní otázka). Commitni
   (`docs:`) a pushni.
3. Před spuštěním `tasklist | grep -c Godot_v4`: když běží headless boti nebo testy z této
   session, nech je doběhnout. Cizí procesy nezastavuj, jen řekni, že běží.
4. Spusť hru na pozadí (`run_in_background`): `python tools/hraj.py`. Dokud Tomáš hraje,
   nespouštěj nic dalšího s Godotem.
5. Tomášovi vypiš jen: co je nového (1 řádek), body z `co_zkusit.md` a připomínku kláves
   F1 ladění, F2 poznámka, F3 overlay, F8 co zkusit, F12 screenshot. Po hraní pokračuje `/verdikt`.
