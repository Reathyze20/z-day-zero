# Boti: 2026-12-17_po-merge-main

Bot (tools/bot_runs.py), 10 opakování, semínka 1001…1010. Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md.

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| H1 | pillar_walk | 10 | 10/0/0/0/0 | 2.5 | - | 0 | 0 | 0 | 10 | 0/10 | - | chycen do 10 s ve 4/5 |
| S8 | gap_escape | 10 | 2/8/0/0/0 | 10.7 | - | 0 | 10 | 2 | 2 | 0/10 | - | únik (ESCAPED) ve 4/5 |
| O1z | fight_crowbar_heavy | 10 | 5/0/5/0/0 | 5.0 | 23/28 (82 %) | 0 | 0 | 0 | 5 | 0/10 | - | KILLED 40–60 % (obrana 111) |
| V1z | two_zombies_fight_heavy | 10 | 10/0/0/0/0 | 2.5 | 8/10 (80 %) | 0 | 0 | 0 | 10 | 10/10 (5.5 m) | víc zombie 3 | CAUGHT ≥ 90 % (obrana 111) |

## Boj (sekce 12.8 obrany)

Reakce = nezabíjející zásahy se zapotácením, cukem nebo pádem (kolo 2B). Odhoz = medián `knockback_applied` zapotácejících zásahů (m). KILLED s výpadem = pokusy KILLED, kde zombie před zabitím začala výpad. Chycení max = nejvíc chycení v jednom pokusu (i po výsledku, do konce pokusu botem). Posun drženého = nejdál, kam se hráč po prvním chycení posunul (m, 12.5: ≤ 0,1).

| ID | scénář | reakce | odhoz m | KILLED s výpadem | chycení max | posun drženého m |
|---|---|---|---|---|---|---|
| H1 | pillar_walk | - | - | 0/0 | 1 | 0.00 |
| S8 | gap_escape | - | - | 0/0 | 1 | - |
| O1z | fight_crowbar_heavy | 10/18 (56 %) | 0.63 | 3/5 | 1 | - |
| V1z | two_zombies_fight_heavy | 8/8 (100 %) | - | 0/0 | 1 | - |

## Zóny (obrana kolo 2B, pravidlo 73)

Zásahy podle zóny H / T / N (hlava, trup, nohy). Podraž. / sraž. = zásahy, které zombii podrazily (nohy) nebo srazily (hlava). Dorazení = zásahy hlavy ležící zombie. Útěk po kulhání = ESCAPED po zásahu, který zombii rozkulhal (z ESCAPED). Kopnutí = zásahy kopnutím (sekce 14). Útěk po podražení = ESCAPED po podražení (z ESCAPED, pravidlo 111).

| ID | scénář | zóny | kopnutí | podraž. / sraž. | dorazení | útěk po kulhání | útěk po podražení |
|---|---|---|---|---|---|---|---|
| O1z | fight_crowbar_heavy | H13 T2 N8 | 8 | 8 / 0 | 13 | 0/0 | 0/0 |
| V1z | two_zombies_fight_heavy | H0 T0 N8 | 8 | 8 / 0 | 0 | 0/0 | 0/0 |
