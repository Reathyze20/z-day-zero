# Boti: 2026-12-17_slouceni

Bot (tools/bot_runs.py), 20 opakování, semínka 1001…1020. Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md.

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| H1 | pillar_walk | 20 | 19/0/0/0/1 | 6.1 | - | 5 | 0 | 0 | 19 | 0/20 | ztráta zblízka 5 | chycen do 10 s ve 4/5 |
| O1 | fight_crowbar | 20 | 20/0/0/0/0 | 4.1 | 40/40 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | zásahy ≥ 50 %, min 3 rány |
| O2 | fight_knife | 20 | 20/0/0/0/0 | 3.1 | 40/60 (67 %) | 0 | 0 | 0 | 20 | 0/20 | - | zásahy ≥ 50 %, min 3 rány |
| O1l | fight_lath | 20 | 20/0/0/0/0 | 4.1 | 60/60 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | chycen aspoň v 5/20 (boj jako volba 103, klikání do trupu není jistota) |
| O1v | lunge_click | 20 | 20/0/0/0/0 | 3.4 | 20/20 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | klik na výpad ho přeruší v ≥ 80 % (tools/combat_flow_metrics.py, sloupec výpad přerušen) |
| O1vk | lunge_kick | 20 | 20/0/0/0/0 | 2.8 | 14/20 (70 %) | 0 | 0 | 0 | 20 | 0/20 | - | kop výpad nepřeruší, zombie chytí ≥ 80 % (tools/combat_flow_metrics.py) |
| O2e | fight_knife_early | 20 | 20/0/0/0/0 | 3.3 | 42/60 (70 %) | 0 | 0 | 0 | 20 | 0/20 | - | zásahy ≥ 60 % (playtest 3: 43 %) |
| O1z | fight_crowbar_heavy | 20 | 15/0/5/0/0 | 2.8 | 43/45 (96 %) | 0 | 0 | 0 | 15 | 0/20 | - | KILLED 40–60 % (obrana 111) |
| V1z | two_zombies_fight_heavy | 20 | 20/0/0/0/0 | 2.5 | 20/20 (100 %) | 0 | 0 | 0 | 20 | 20/20 (5.3 m) | víc zombie 20 | CAUGHT ≥ 90 % (obrana 111) |
| G1 | grapple_rmb | 20 | 0/0/0/0/0 | - | - | 0 | 20 | 0 | 20 | 0/20 | - | ESCAPED_GRAB ≥ 90 % (rvačka, sekce 7) |
| G1k | grapple_knife | 20 | 0/0/0/0/0 | - | 40/40 (100 %) | 0 | 20 | 0 | 20 | 0/20 | - | ESCAPED_GRAB ≥ 90 %, rvačka kratší než G1 |
| G1b | grapple_crowbar | 20 | 0/0/0/0/0 | - | 60/60 (100 %) | 0 | 20 | 0 | 20 | 0/20 | - | ESCAPED_GRAB ≥ 80 % |
| G1b7 | grapple_crowbar_slow | 20 | 0/0/0/0/0 | - | 40/40 (100 %) | 0 | 20 | 0 | 20 | 0/20 | - | WOUNDED ≥ 80 % (reakce 0,7 s) |
| G1t | grapple_tired | 20 | 0/0/0/0/0 | - | - | 0 | 20 | 0 | 20 | 0/20 | - | WOUNDED 100 % (výdrž 0, prázdné ruce) |
| G2 | grapple_two | 20 | 0/0/0/0/0 | - | - | 0 | 0 | 0 | 20 | 0/20 | víc zombie 20 | DEAD ≥ 90 % do 20 s (pilíř 2) |
| O1zg | fight_crowbar_heavy_grapple | 20 | 0/0/5/0/0 | - | 92/94 (98 %) | 0 | 15 | 15 | 15 | 0/20 | - | měření: O1z s rvačkou (grab_mode 1), KILLED a výsledky rvaček |
| O2g | fight_knife_grapple | 20 | 0/0/0/0/0 | - | 120/140 (86 %) | 0 | 20 | 20 | 20 | 0/20 | - | měření: O2 s rvačkou (grab_mode 1), KILLED a výsledky rvaček |
| O2eg | fight_knife_early_grapple | 20 | 0/0/0/0/0 | - | 120/160 (75 %) | 0 | 20 | 20 | 20 | 0/20 | - | měření: O2e s rvačkou (grab_mode 1), KILLED a výsledky rvaček |

## Boj (sekce 12.8 obrany)

Reakce = nezabíjející zásahy se zapotácením, cukem nebo pádem (kolo 2B). Odhoz = medián `knockback_applied` zapotácejících zásahů (m). KILLED s výpadem = pokusy KILLED, kde zombie před zabitím začala výpad. Chycení max = nejvíc chycení v jednom pokusu (i po výsledku, do konce pokusu botem). Posun drženého = nejdál, kam se hráč po prvním chycení posunul (m, 12.5: ≤ 0,1).

| ID | scénář | reakce | odhoz m | KILLED s výpadem | chycení max | posun drženého m |
|---|---|---|---|---|---|---|
| H1 | pillar_walk | - | - | 0/0 | 1 | 0.00 |
| O1 | fight_crowbar | 40/40 (100 %) | 0.63 | 0/0 | 1 | 0.00 |
| O2 | fight_knife | 40/40 (100 %) | 0.31 | 0/0 | 1 | 0.00 |
| O1l | fight_lath | 60/60 (100 %) | 0.49 | 0/0 | 1 | 0.00 |
| O1v | lunge_click | 20/20 (100 %) | 0.31 | 0/0 | 1 | 0.00 |
| O1vk | lunge_kick | 14/14 (100 %) | - | 0/0 | 1 | 0.00 |
| O2e | fight_knife_early | 42/42 (100 %) | 0.31 | 0/0 | 1 | 0.00 |
| O1z | fight_crowbar_heavy | 28/38 (74 %) | 0.63 | 0/5 | 1 | 0.00 |
| V1z | two_zombies_fight_heavy | 20/20 (100 %) | - | 0/0 | 1 | 0.00 |
| G1 | grapple_rmb | - | - | 0/0 | 1 | 0.00 |
| G1k | grapple_knife | 40/40 (100 %) | - | 0/0 | 1 | 0.00 |
| G1b | grapple_crowbar | 60/60 (100 %) | - | 0/0 | 1 | 0.00 |
| G1b7 | grapple_crowbar_slow | 40/40 (100 %) | - | 0/0 | 1 | 0.00 |
| G1t | grapple_tired | - | - | 0/0 | 1 | 0.00 |
| G2 | grapple_two | - | - | 0/0 | 2 | 0.00 |
| O1zg | fight_crowbar_heavy_grapple | 52/72 (72 %) | 0.63 | 0/5 | 2 | 3.37 |
| O2g | fight_knife_grapple | 100/100 (100 %) | 0.31 | 0/0 | 1 | 1.50 |
| O2eg | fight_knife_early_grapple | 100/100 (100 %) | 0.31 | 0/0 | 2 | 1.37 |

## Zóny (obrana kolo 2B, pravidlo 73)

Zásahy podle zóny H / T / N (hlava, trup, nohy). Podraž. / sraž. = zásahy, které zombii podrazily (nohy) nebo srazily (hlava). Dorazení = zásahy hlavy ležící zombie. Útěk po kulhání = ESCAPED po zásahu, který zombii rozkulhal (z ESCAPED). Kopnutí = zásahy kopnutím (sekce 14). Útěk po podražení = ESCAPED po podražení (z ESCAPED, pravidlo 111).

| ID | scénář | zóny | kopnutí | podraž. / sraž. | dorazení | útěk po kulhání | útěk po podražení |
|---|---|---|---|---|---|---|---|
| O1 | fight_crowbar | H0 T40 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |
| O2 | fight_knife | H0 T40 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |
| O1l | fight_lath | H0 T60 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |
| O1v | lunge_click | H0 T20 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |
| O1vk | lunge_kick | H0 T0 N14 | 14 | 0 / 0 | 0 | 0/0 | 0/0 |
| O2e | fight_knife_early | H0 T42 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |
| O1z | fight_crowbar_heavy | H15 T5 N23 | 23 | 10 / 0 | 15 | 0/0 | 0/0 |
| V1z | two_zombies_fight_heavy | H0 T0 N20 | 20 | 0 / 0 | 0 | 0/0 | 0/0 |
| G1k | grapple_knife | H0 T40 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |
| G1b | grapple_crowbar | H0 T60 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |
| G1b7 | grapple_crowbar_slow | H0 T40 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |
| O1zg | fight_crowbar_heavy_grapple | H40 T7 N45 | 45 | 27 / 0 | 40 | 0/0 | 0/0 |
| O2g | fight_knife_grapple | H0 T120 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |
| O2eg | fight_knife_early_grapple | H0 T120 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |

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
| O1zg | fight_crowbar_heavy_grapple | 20 | 20/0/0 | 0/20 | rmb 20 | 0.21 | 0.81 | - | 0 |
| O2g | fight_knife_grapple | 20 | 20/0/0 | 0/20 | lmb 20 | 0.03 | 0.63 | - | 0 |
| O2eg | fight_knife_early_grapple | 26 | 26/0/0 | 0/20 | lmb 26 | 0.03 | 0.63 | - | 0 |

## Cesta (pravidlo 93)

Návraty = kolikrát zombie znovu zamířila na roh cesty, který do 1 s předtím odškrtla (`wp_return`, cíl 0). Pokusy = v kolika pokusech aspoň jeden. Kmitání = nález CHASE ↔ SEARCH (musí zůstat 0).

| ID | scénář | návraty | pokusy s návratem | kmitání |
|---|---|---|---|---|
| H1 | pillar_walk | 0 | 0/20 | 0 |
| O1zg | fight_crowbar_heavy_grapple | 1 | 1/20 | 0 |

## Sloučená sestava proti cílům (programátor, 2026-12-17, nic neladěno)

Sestava = boj jako volba (103–116) + rvačka (`exp/rvacka`) + smysly 0.0.4a (`exp/smysly`). Výpad přerušen
a mezery z `tools/combat_flow_metrics.py`, zabití v pokusech s rvačkou spočítaná z událostí `kill` (výsledek
pokusu s rvačkou přebije KILLED výsledkem rvačky, sloupec K je proto nižší než skutečný počet zabití).

| ID | cíl | naměřeno | splněno |
|---|---|---|---|
| O1 | (boj 103) páčidlo trup | KILLED 0/20, chycen 20/20, zásahy 100 % | jako před sloučením |
| O1z | KILLED 40–60 % | KILLED 5/20 (25 %) | ne (jako 2026-12-17_103) |
| O1l | chycen ≥ 5/20 | chycen 20/20 | ano |
| O2 / O2e | chycen < 18/20 | chycen 20/20 / 20/20 | ne (jako 2026-12-17_103) |
| V1z | CAUGHT ≥ 90 % | 20/20 | ano |
| O1v | výpad přerušen ≥ 80 % | 20/20 | ano |
| O1vk | kop nepřeruší, chycen ≥ 80 % | přerušen 0/20, chycen 20/20 | ano |
| G1 | ESCAPED_GRAB ≥ 90 % | 20/20, 1,03 s | ano |
| G1k | ESCAPED_GRAB ≥ 90 %, ne delší než vytržení | 20/20, 1,03 s | ano |
| G1b | ESCAPED_GRAB ≥ 80 % | 20/20, 1,33 s | ano |
| G1b7 | WOUNDED ≥ 80 % | 20/20 | ano |
| G1t | WOUNDED 100 % | 20/20 | ano |
| G2 | DEAD ≥ 90 % do 20 s | 20/20, 3,2 s | ano |
| H1 | chycen do 10 s ve 4/5 | 19/20 (medián 6,1 s), 1 limit | ano |

Varianty s rvačkou (`grab_mode` 1, podklad pro ladění minutí těžkých zbraní):

| ID | jako | zabití v pokusu | rvačky V/Z/M | rány v rvačce |
|---|---|---|---|---|
| O1zg | O1z | 20/20 (5 před chycením, 15 po vytržení) | 20/0/0 (RMB, 0,81 s) | 0 |
| O2g | O2 | 20/20 (všechna po rvačce) | 20/0/0 (LMB, 0,63 s) | 2 |
| O2eg | O2e | 20/20 (6 v rvačce, 14 po ní) | 26/0/0 (LMB, 0,63 s) | 1–2 |

Omezení: bot bojuje v rvačce dál svou taktikou (`_fight_tick` neví o rvačce: LMB se přepošle jako rána
zblízka, kop jako vytržení) s reakcí kolem 0,03 s (O2g, O2eg) a 0,21 s (O1zg), tedy rychleji než člověk (G1: 0,4 s).
