# Boti: 86-telo

Bot (tools/bot_runs.py), 20 opakování, semínka 1001…1020. Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md.

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| H1 | pillar_walk | 20 | 18/0/0/0/2 | 6.3 | - | 6 | 0 | 0 | 18 | 0/20 | ztráta zblízka 6 | chycen do 10 s ve 4/5 |
| H7 | house_corner | 20 | 20/0/0/0/0 | 3.8 | - | 20 | 0 | 0 | 20 | 0/20 | ztráta zblízka 20 | přeběhnutí v rohu ano, návrat k rohu 0 |
| S8 | gap_escape | 20 | 5/15/0/0/0 | 18.8 | - | 0 | 20 | 5 | 5 | 0/20 | - | únik (ESCAPED) ve 4/5 |
| S9 | corner_escape | 20 | 0/20/0/0/0 | - | - | 0 | 20 | 0 | 0 | 0/20 | - | únik (ESCAPED) ve 4/5 |
| O1 | fight_crowbar | 20 | 20/0/0/0/0 | 4.3 | 40/40 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | zásahy ≥ 50 %, min 3 rány |
| O1z | fight_crowbar_heavy | 20 | 10/0/10/0/0 | 6.6 | 59/63 (94 %) | 0 | 0 | 0 | 10 | 0/20 | - | KILLED 40–60 % (obrana 111) |
| V1z | two_zombies_fight_heavy | 20 | 20/0/0/0/0 | 2.6 | 20/20 (100 %) | 0 | 0 | 0 | 20 | 20/20 (5.3 m) | víc zombie 20 | CAUGHT ≥ 90 % (obrana 111) |

## Boj (sekce 12.8 obrany)

Reakce = nezabíjející zásahy se zapotácením, cukem nebo pádem (kolo 2B). Odhoz = medián `knockback_applied` zapotácejících zásahů (m). KILLED s výpadem = pokusy KILLED, kde zombie před zabitím začala výpad. Chycení max = nejvíc chycení v jednom pokusu (i po výsledku, do konce pokusu botem). Posun drženého = nejdál, kam se hráč po prvním chycení posunul (m, 12.5: ≤ 0,1).

| ID | scénář | reakce | odhoz m | KILLED s výpadem | chycení max | posun drženého m |
|---|---|---|---|---|---|---|
| H1 | pillar_walk | - | - | 0/0 | 1 | 0.00 |
| H7 | house_corner | - | - | 0/0 | 1 | 0.00 |
| S8 | gap_escape | - | - | 0/0 | 1 | 0.00 |
| O1 | fight_crowbar | 40/40 (100 %) | 0.63 | 0/0 | 1 | - |
| O1z | fight_crowbar_heavy | 31/49 (63 %) | 0.63 | 5/10 | 1 | 0.00 |
| V1z | two_zombies_fight_heavy | 20/20 (100 %) | - | 0/0 | 1 | 0.00 |

## Zóny (obrana kolo 2B, pravidlo 73)

Zásahy podle zóny H / T / N (hlava, trup, nohy). Podraž. / sraž. = zásahy, které zombii podrazily (nohy) nebo srazily (hlava). Dorazení = zásahy hlavy ležící zombie. Útěk po kulhání = ESCAPED po zásahu, který zombii rozkulhal (z ESCAPED). Kopnutí = zásahy kopnutím (sekce 14). Útěk po podražení = ESCAPED po podražení (z ESCAPED, pravidlo 111).

| ID | scénář | zóny | kopnutí | podraž. / sraž. | dorazení | útěk po kulhání | útěk po podražení |
|---|---|---|---|---|---|---|---|
| O1 | fight_crowbar | H0 T40 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |
| O1z | fight_crowbar_heavy | H28 T7 N24 | 24 | 18 / 0 | 28 | 0/0 | 0/0 |
| V1z | two_zombies_fight_heavy | H0 T0 N20 | 20 | 20 / 0 | 0 | 0/0 | 0/0 |

## Výdrž (telo_a_utek.md, pravidlo 58)

Vyčerpán = pokusy s aspoň jedním vzorkem unaveného běhu (`tired_run`). Podíly = část vzorků hráčů v unaveném běhu a ve sprintu.

| ID | scénář | vyčerpán | unavený běh | sprint |
|---|---|---|---|---|
| S8 | gap_escape | 0/20 | 0 % | 11 % |
| S9 | corner_escape | 0/20 | 0 % | 14 % |

## Cesta (pravidlo 93)

Návraty = kolikrát zombie znovu zamířila na roh cesty, který do 1 s předtím odškrtla (`wp_return`, cíl 0). Pokusy = v kolika pokusech aspoň jeden. Kmitání = nález CHASE ↔ SEARCH (musí zůstat 0).

| ID | scénář | návraty | pokusy s návratem | kmitání |
|---|---|---|---|---|
| H1 | pillar_walk | 0 | 0/20 | 0 |
| H7 | house_corner | 0 | 0/20 | 0 |


## Shoda s během před refaktorem

Záznamy (.jsonl, bez hlavičky `run`) všech 7 scénářů po 20 jsou řádek po řádku shodné s během na `ff0850d` (před refaktorem). Navíc všech 47 scénářů po 3: 42 shodných, 5 s procházením (P1, P2, P3, O7, R1) se liší i mezi dvěma běhy stejného kódu (náhoda procházení bez semínka), souhrny jsou ve shodě až na R1 (2/3 vs 3/3 C, stejný rozptyl jako mezi opakovanými běhy).
