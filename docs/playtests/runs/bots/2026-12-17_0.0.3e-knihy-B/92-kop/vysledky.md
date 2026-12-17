# Boti: 92 kop z nápřahu (O1z, V1z)

Bot (tools/bot_runs.py), 20 opakování, semínka 1001…1020. Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md.

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| O1z | fight_crowbar_heavy | 20 | 10/0/10/0/0 | 6.6 | 59/63 (94 %) | 0 | 0 | 0 | 10 | 0/20 | - | KILLED 40–60 % (obrana 111) |
| V1z | two_zombies_fight_heavy | 20 | 20/0/0/0/0 | 2.6 | 20/20 (100 %) | 0 | 0 | 0 | 20 | 20/20 (5.3 m) | víc zombie 20 | CAUGHT ≥ 90 % (obrana 111) |

## Boj (sekce 12.8 obrany)

Reakce = nezabíjející zásahy se zapotácením, cukem nebo pádem (kolo 2B). Odhoz = medián `knockback_applied` zapotácejících zásahů (m). KILLED s výpadem = pokusy KILLED, kde zombie před zabitím začala výpad. Chycení max = nejvíc chycení v jednom pokusu (i po výsledku, do konce pokusu botem). Posun drženého = nejdál, kam se hráč po prvním chycení posunul (m, 12.5: ≤ 0,1).

| ID | scénář | reakce | odhoz m | KILLED s výpadem | chycení max | posun drženého m |
|---|---|---|---|---|---|---|
| O1z | fight_crowbar_heavy | 31/49 (63 %) | 0.63 | 5/10 | 1 | 0.00 |
| V1z | two_zombies_fight_heavy | 20/20 (100 %) | - | 0/0 | 1 | 0.00 |

## Zóny (obrana kolo 2B, pravidlo 73)

Zásahy podle zóny H / T / N (hlava, trup, nohy). Podraž. / sraž. = zásahy, které zombii podrazily (nohy) nebo srazily (hlava). Dorazení = zásahy hlavy ležící zombie. Útěk po kulhání = ESCAPED po zásahu, který zombii rozkulhal (z ESCAPED). Kopnutí = zásahy kopnutím (sekce 14). Útěk po podražení = ESCAPED po podražení (z ESCAPED, pravidlo 111).

| ID | scénář | zóny | kopnutí | podraž. / sraž. | dorazení | útěk po kulhání | útěk po podražení |
|---|---|---|---|---|---|---|---|
| O1z | fight_crowbar_heavy | H28 T7 N24 | 24 | 18 / 0 | 28 | 0/0 | 0/0 |
| V1z | two_zombies_fight_heavy | H0 T0 N20 | 20 | 20 / 0 | 0 | 0/0 | 0/0 |

## Pravidlo 92 proti cíli (2026-12-17, programátor)

RMB během drženého nápřahu nápřah zruší a kopne (tabulka 67: AIM × RMB = P). Bot „heavy“ zase kope
z nápřahu (`HeavyStep.KICK`, jako cast1), `kick_first` před nápřahem zůstává. Zahozené stisky: 0 ve 40 pokusech.

| ID | cast1 | knihy (c725d4d) | po 92 | cíl |
|---|---|---|---|---|
| O1z | 10 C / 10 K, H28 T7 N25 | 2 C / 18 K, H58 | **10 C / 10 K** (50 %), H28 T7 N24, 24 kopnutí | KILLED 40–60 % → ano |
| V1z | 20 C, N20 | 20 C, 0 zásahů | **20 C** (100 %), N20, 20 kopnutí | CAUGHT ≥ 90 % → ano |
