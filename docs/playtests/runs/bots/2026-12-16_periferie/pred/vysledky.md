# Boti: pred

Bot (tools/bot_runs.py), 20 opakování, semínka 1001…1020. Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md.

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| H1 | pillar_walk | 20 | 20/0/0/0/0 | 2.5 | - | 0 | 0 | 0 | 20 | 0/20 | - | chycen do 10 s ve 4/5 |
| H2 | car_walk | 20 | 20/0/0/0/0 | 2.2 | - | 31 | 0 | 0 | 20 | 0/20 | ztráta zblízka 31 | chycen do 20 s ve 3/5 |
| H3 | pillar_sprint | 20 | 20/0/0/0/0 | 2.3 | - | 0 | 0 | 0 | 20 | 0/20 | - | chycen po vyčerpání staminy |
| H4 | sprint_escape | 20 | 20/0/0/0/0 | 1.9 | - | 0 | 0 | 0 | 20 | 0/20 | - | — (útěk jen s úkrytem) |
| S3 | hide_quiet | 20 | 20/0/0/0/0 | 3.0 | - | 0 | 3 | 3 | 20 | 0/20 | - | najde ≤ 10 % (cíl 0) |
| S8 | gap_escape | 20 | 5/15/0/0/0 | 10.8 | - | 0 | 20 | 5 | 5 | 0/20 | - | únik (ESCAPED) ve 4/5 |
| S9 | corner_escape | 20 | 2/18/0/0/0 | 5.2 | - | 0 | 18 | 0 | 2 | 0/20 | - | únik (ESCAPED) ve 4/5 |
| P1 | sneak_behind | 20 | 20/0/0/0/0 | 3.8 | - | 0 | 13 | 13 | 20 | 20/20 (1.4 m) | - | odhalí nejdál na 2 m (BUG-25) |

## Boj (sekce 12.8 obrany)

Reakce = nezabíjející zásahy se zapotácením nebo cukem. Odhoz = medián `knockback_applied` zapotácejících zásahů (m). KILLED s výpadem = pokusy KILLED, kde zombie před zabitím začala výpad. Chycení max = nejvíc chycení v jednom pokusu (i po výsledku, do konce pokusu botem). Posun drženého = nejdál, kam se hráč po prvním chycení posunul (m, 12.5: ≤ 0,1).

| ID | scénář | reakce | odhoz m | KILLED s výpadem | chycení max | posun drženého m |
|---|---|---|---|---|---|---|
| H1 | pillar_walk | - | - | 0/0 | 1 | 0.00 |
| H2 | car_walk | - | - | 0/0 | 1 | 0.00 |
| H3 | pillar_sprint | - | - | 0/0 | 1 | 0.00 |
| H4 | sprint_escape | - | - | 0/0 | 1 | 0.00 |
| S3 | hide_quiet | - | - | 0/0 | 1 | 0.00 |
| S8 | gap_escape | - | - | 0/0 | 1 | - |
| S9 | corner_escape | - | - | 0/0 | 1 | - |
| P1 | sneak_behind | - | - | 0/0 | 1 | 0.00 |
