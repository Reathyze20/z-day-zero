# Boti: f5_pred

Bot (tools/bot_runs.py), 20 opakování, semínka 1001…1020. Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md.

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| V1 | two_zombies_fight | 20 | 20/0/0/0/0 | 2.6 | 20/39 (51 %) | 0 | 0 | 0 | 20 | 20/20 (5.5 m) | - | téměř vždy chycen |
| V2 | two_zombies_run | 20 | 20/0/0/0/0 | 5.8 | - | 0 | 0 | 0 | 20 | 0/20 | - | ESCAPED jen s úkrytem |

## Boj (sekce 12.8 obrany)

Reakce = nezabíjející zásahy se zapotácením nebo cukem. Odhoz = medián `knockback_applied` zapotácejících zásahů (m). KILLED s výpadem = pokusy KILLED, kde zombie před zabitím začala výpad. Chycení max = nejvíc chycení v jednom pokusu (i po výsledku, do konce pokusu botem). Posun drženého = nejdál, kam se hráč po prvním chycení posunul (m, 12.5: ≤ 0,1).

| ID | scénář | reakce | odhoz m | KILLED s výpadem | chycení max | posun drženého m |
|---|---|---|---|---|---|---|
| V1 | two_zombies_fight | 20/20 (100 %) | 0.63 | 0/0 | 1 | 0.00 |
| V2 | two_zombies_run | - | - | 0/0 | 1 | 0.00 |

## Periferie (periferni_videni.md, sekce 6 a 9)

Časy od startu pokusu: první `glimpse` a vstup do CHASE (medián, min–max). Úhel a vzdálenost prvního zahlédnutí (medián). Přes zeď = `glimpse` s paprskem zdi (musí být 0). Signál u INVESTIGATE = přechody WANDER → INVESTIGATE s událostí `alert` ve stejném snímku. První signál = zdroj prvního `alert` v pokusu (noise / glimpse / glance). Signál → CHASE = od prvního `alert` do CHASE téže zombie (s, medián, min–max).

| ID | scénář | zahlédnutí | 1. zahlédnutí s | CHASE | signál → CHASE s | úhel ° | vzdál. m | přes zeď | signál u INVESTIGATE | první signál |
|---|---|---|---|---|---|---|---|---|---|---|
| V1 | two_zombies_fight | 0/20 | - | 20/20, 1.7 (1.6–1.7) | 0.84 (0.83–0.84) | - | - | 0 | 20/20 | noise 20 |
