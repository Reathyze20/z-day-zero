# Boti: base101

Bot (tools/bot_runs.py), 20 opakování, semínka 1001…1020. Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md.

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| O2 | fight_knife | 20 | 20/0/0/0/0 | 3.0 | 44/54 (81 %) | 0 | 0 | 0 | 20 | 0/20 | - | zásahy ≥ 50 %, min 3 rány |
| O3 | fight_chair | 20 | 20/0/0/0/0 | 4.8 | 40/40 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | rozbije se, slabá |
| O5 | hit_and_run | 20 | 20/0/0/0/0 | 12.1 | 0/20 (0 %) | 38 | 0 | 0 | 20 | 0/20 | ztráta zblízka 38 | aspoň někdy uspěje |
| O1e | fight_crowbar_early | 20 | 20/0/0/0/0 | 4.4 | 40/40 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | zásahy ≥ 60 % (playtest 3: 43 %) |
| O2e | fight_knife_early | 20 | 20/0/0/0/0 | 3.1 | 40/40 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | zásahy ≥ 60 % (playtest 3: 43 %) |
| V1 | two_zombies_fight | 20 | 20/0/0/0/0 | 2.6 | 20/20 (100 %) | 0 | 0 | 0 | 20 | 20/20 (5.3 m) | víc zombie 20 | téměř vždy chycen |

## Boj (sekce 12.8 obrany)

Reakce = nezabíjející zásahy se zapotácením, cukem nebo pádem (kolo 2B). Odhoz = medián `knockback_applied` zapotácejících zásahů (m). KILLED s výpadem = pokusy KILLED, kde zombie před zabitím začala výpad. Chycení max = nejvíc chycení v jednom pokusu (i po výsledku, do konce pokusu botem). Posun drženého = nejdál, kam se hráč po prvním chycení posunul (m, 12.5: ≤ 0,1).

| ID | scénář | reakce | odhoz m | KILLED s výpadem | chycení max | posun drženého m |
|---|---|---|---|---|---|---|
| O2 | fight_knife | 44/44 (100 %) | 0.31 | 0/0 | 1 | 0.00 |
| O3 | fight_chair | 40/40 (100 %) | 0.53 | 0/0 | 1 | 0.00 |
| O5 | hit_and_run | - | - | 0/0 | 1 | 0.00 |
| O1e | fight_crowbar_early | 40/40 (100 %) | 0.63 | 0/0 | 1 | 0.00 |
| O2e | fight_knife_early | 40/40 (100 %) | 0.31 | 0/0 | 1 | 0.00 |
| V1 | two_zombies_fight | 20/20 (100 %) | 0.63 | 0/0 | 1 | 0.00 |

## Zóny (obrana kolo 2B, pravidlo 73)

Zásahy podle zóny H / T / N (hlava, trup, nohy). Podraž. / sraž. = zásahy, které zombii podrazily (nohy) nebo srazily (hlava). Dorazení = zásahy hlavy ležící zombie. Útěk po kulhání = ESCAPED po zásahu, který zombii rozkulhal (z ESCAPED). Kopnutí = zásahy kopnutím (sekce 14). Útěk po podražení = ESCAPED po podražení (z ESCAPED, pravidlo 111).

| ID | scénář | zóny | kopnutí | podraž. / sraž. | dorazení | útěk po kulhání | útěk po podražení |
|---|---|---|---|---|---|---|---|
| O2 | fight_knife | H0 T44 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |
| O3 | fight_chair | H0 T40 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |
| O1e | fight_crowbar_early | H0 T40 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |
| O2e | fight_knife_early | H0 T40 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |
| V1 | two_zombies_fight | H0 T20 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |

## Výdrž (telo_a_utek.md, pravidlo 58)

Vyčerpán = pokusy s aspoň jedním vzorkem unaveného běhu (`tired_run`). Podíly = část vzorků hráčů v unaveném běhu a ve sprintu.

| ID | scénář | vyčerpán | unavený běh | sprint |
|---|---|---|---|---|
| O5 | hit_and_run | 20/20 | 33 % | 45 % |
