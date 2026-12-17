# Boti: 2026-12-17_rvacka

Bot (tools/bot_runs.py), 20 opakování, semínka 1001…1020. Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md. Tabulka přegenerovaná po opravě `analyze_runs` (pokus ukončený botem po rvačce má výsledek rvačky, ne TIMEOUT).

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| H1 | pillar_walk | 20 | 18/0/0/0/2 | 6.3 | - | 6 | 0 | 0 | 18 | 0/20 | ztráta zblízka 6 | chycen do 10 s ve 4/5 |
| O1 | fight_crowbar | 20 | 20/0/0/0/0 | 4.3 | 40/40 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | zásahy ≥ 50 %, min 3 rány |
| O1z | fight_crowbar_heavy | 20 | 10/0/10/0/0 | 6.6 | 59/63 (94 %) | 0 | 0 | 0 | 10 | 0/20 | - | KILLED 40–60 % (obrana 111) |
| V1z | two_zombies_fight_heavy | 20 | 20/0/0/0/0 | 2.6 | 20/20 (100 %) | 0 | 0 | 0 | 20 | 20/20 (5.3 m) | víc zombie 20 | CAUGHT ≥ 90 % (obrana 111) |
| G1 | grapple_rmb | 20 | 0/0/0/0/0 | - | - | 0 | 20 | 0 | 20 | 0/20 | - | ESCAPED_GRAB ≥ 90 % (rvačka, sekce 7) |
| G1k | grapple_knife | 20 | 0/0/0/0/0 | - | 40/40 (100 %) | 0 | 20 | 0 | 20 | 0/20 | - | ESCAPED_GRAB ≥ 90 %, rvačka kratší než G1 |
| G1b | grapple_crowbar | 20 | 0/0/0/0/0 | - | 60/60 (100 %) | 0 | 20 | 0 | 20 | 0/20 | - | ESCAPED_GRAB ≥ 80 % |
| G1b7 | grapple_crowbar_slow | 20 | 0/0/0/0/0 | - | 40/40 (100 %) | 0 | 20 | 0 | 20 | 0/20 | - | WOUNDED ≥ 80 % (reakce 0,7 s) |
| G1t | grapple_tired | 20 | 0/0/0/0/0 | - | - | 0 | 20 | 0 | 20 | 0/20 | - | WOUNDED 100 % (výdrž 0, prázdné ruce) |
| G2 | grapple_two | 20 | 0/0/0/0/0 | - | - | 0 | 0 | 0 | 20 | 0/20 | víc zombie 20 | DEAD ≥ 90 % do 20 s (pilíř 2) |

## Boj (sekce 12.8 obrany)

Reakce = nezabíjející zásahy se zapotácením, cukem nebo pádem (kolo 2B). Odhoz = medián `knockback_applied` zapotácejících zásahů (m). KILLED s výpadem = pokusy KILLED, kde zombie před zabitím začala výpad. Chycení max = nejvíc chycení v jednom pokusu (i po výsledku, do konce pokusu botem). Posun drženého = nejdál, kam se hráč po prvním chycení posunul (m, 12.5: ≤ 0,1).

| ID | scénář | reakce | odhoz m | KILLED s výpadem | chycení max | posun drženého m |
|---|---|---|---|---|---|---|
| H1 | pillar_walk | - | - | 0/0 | 1 | 0.00 |
| O1 | fight_crowbar | 40/40 (100 %) | 0.63 | 0/0 | 1 | - |
| O1z | fight_crowbar_heavy | 31/49 (63 %) | 0.63 | 5/10 | 1 | 0.00 |
| V1z | two_zombies_fight_heavy | 20/20 (100 %) | - | 0/0 | 1 | 0.00 |
| G1 | grapple_rmb | - | - | 0/0 | 1 | 0.00 |
| G1k | grapple_knife | 40/40 (100 %) | - | 0/0 | 1 | 0.00 |
| G1b | grapple_crowbar | 60/60 (100 %) | - | 0/0 | 1 | 0.00 |
| G1b7 | grapple_crowbar_slow | 40/40 (100 %) | - | 0/0 | 1 | 0.00 |
| G1t | grapple_tired | - | - | 0/0 | 1 | 0.00 |
| G2 | grapple_two | - | - | 0/0 | 2 | 0.00 |

## Zóny (obrana kolo 2B, pravidlo 73)

Zásahy podle zóny H / T / N (hlava, trup, nohy). Podraž. / sraž. = zásahy, které zombii podrazily (nohy) nebo srazily (hlava). Dorazení = zásahy hlavy ležící zombie. Útěk po kulhání = ESCAPED po zásahu, který zombii rozkulhal (z ESCAPED). Kopnutí = zásahy kopnutím (sekce 14). Útěk po podražení = ESCAPED po podražení (z ESCAPED, pravidlo 111).

| ID | scénář | zóny | kopnutí | podraž. / sraž. | dorazení | útěk po kulhání | útěk po podražení |
|---|---|---|---|---|---|---|---|
| O1 | fight_crowbar | H0 T40 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |
| O1z | fight_crowbar_heavy | H28 T7 N24 | 24 | 18 / 0 | 28 | 0/0 | 0/0 |
| V1z | two_zombies_fight_heavy | H0 T0 N20 | 20 | 20 / 0 | 0 | 0/0 | 0/0 |
| G1k | grapple_knife | H0 T40 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |
| G1b | grapple_crowbar | H0 T60 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |
| G1b7 | grapple_crowbar_slow | H0 T40 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |

## Rvačka (rvacka_pri_chyceni.md, pravidlo 28)

Rvačky = události `grapple` (do konce pokusu botem). V/Z/M = výsledky rvaček ESCAPED_GRAB / WOUNDED / DEAD. Mrtev = pokusy s výsledkem DEAD (medián času od startu pokusu). Reakce = od chycení po první LMB/RMB, délka = délka rvačky (mediány, s). Další zombie = medián vzdálenosti nejbližší další zombie na začátku rvačky (m). Druhá zombie = rvačky ukončené chycením druhou zombií (pravidlo 17).

| ID | scénář | rvačky | V/Z/M | mrtev | metoda | reakce s | délka s | další zombie m | druhá zombie |
|---|---|---|---|---|---|---|---|---|---|
| G1 | grapple_rmb | 20 | 20/0/0 | 0/20 | rmb 20 | 0.43 | 1.03 | - | 0 |
| G1k | grapple_knife | 20 | 20/0/0 | 0/20 | lmb 20 | 0.43 | 1.03 | - | 0 |
| G1b | grapple_crowbar | 20 | 20/0/0 | 0/20 | lmb 20 | 0.43 | 1.33 | - | 0 |
| G1b7 | grapple_crowbar_slow | 20 | 0/20/0 | 0/20 | lmb 20 | 0.73 | 1.40 | - | 0 |
| G1t | grapple_tired | 20 | 0/20/0 | 0/20 | rmb 20 | 0.43 | 1.40 | - | 0 |
| G2 | grapple_two | 20 | 0/0/20 | 20/20 (3.2 s) | combo 20 | 0.33 | 0.45 | 1.1 | 20 |

## Cesta (pravidlo 93)

Návraty = kolikrát zombie znovu zamířila na roh cesty, který do 1 s předtím odškrtla (`wp_return`, cíl 0). Pokusy = v kolika pokusech aspoň jeden. Kmitání = nález CHASE ↔ SEARCH (musí zůstat 0).

| ID | scénář | návraty | pokusy s návratem | kmitání |
|---|---|---|---|---|
| H1 | pillar_walk | 0 | 0/20 | 0 |
