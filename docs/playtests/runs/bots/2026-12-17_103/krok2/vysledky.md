# Boti: krok2

Bot (tools/bot_runs.py), 20 opakování, semínka 1001…1020. Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md.

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| O1v | lunge_click | 20 | 20/0/0/0/0 | 3.4 | 20/20 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | klik na výpad ho přeruší v ≥ 80 % (tools/combat_flow_metrics.py, sloupec výpad přerušen) |
| O1vk | lunge_kick | 20 | 20/0/0/0/0 | 2.8 | 14/20 (70 %) | 0 | 0 | 0 | 20 | 0/20 | - | kop výpad nepřeruší, zombie chytí ≥ 80 % (tools/combat_flow_metrics.py) |

## Boj (sekce 12.8 obrany)

Reakce = nezabíjející zásahy se zapotácením, cukem nebo pádem (kolo 2B). Odhoz = medián `knockback_applied` zapotácejících zásahů (m). KILLED s výpadem = pokusy KILLED, kde zombie před zabitím začala výpad. Chycení max = nejvíc chycení v jednom pokusu (i po výsledku, do konce pokusu botem). Posun drženého = nejdál, kam se hráč po prvním chycení posunul (m, 12.5: ≤ 0,1).

| ID | scénář | reakce | odhoz m | KILLED s výpadem | chycení max | posun drženého m |
|---|---|---|---|---|---|---|
| O1v | lunge_click | 20/20 (100 %) | 0.31 | 0/0 | 1 | 0.00 |
| O1vk | lunge_kick | 14/14 (100 %) | - | 0/0 | 1 | 0.00 |

## Zóny (obrana kolo 2B, pravidlo 73)

Zásahy podle zóny H / T / N (hlava, trup, nohy). Podraž. / sraž. = zásahy, které zombii podrazily (nohy) nebo srazily (hlava). Dorazení = zásahy hlavy ležící zombie. Útěk po kulhání = ESCAPED po zásahu, který zombii rozkulhal (z ESCAPED). Kopnutí = zásahy kopnutím (sekce 14). Útěk po podražení = ESCAPED po podražení (z ESCAPED, pravidlo 111).

| ID | scénář | zóny | kopnutí | podraž. / sraž. | dorazení | útěk po kulhání | útěk po podražení |
|---|---|---|---|---|---|---|---|
| O1v | lunge_click | H0 T20 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |
| O1vk | lunge_kick | H0 T0 N14 | 14 | 0 / 0 | 0 | 0/0 | 0/0 |
