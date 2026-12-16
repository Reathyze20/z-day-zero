# Boti: 2026-12-16_boj-baseline/varianty

Bot (tools/bot_runs.py), 20 opakování, semínka 1001…1020. Varianty O1e, O2e, O4h na sestavení 3d919a9 (12.1 a 12.2 obrany, bez 12.3 a 12.5).

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| O4h | fight_bare_hold | 20 | 20/0/0/0/0 | 3.1 | 40/40 (100 %) | 33 | 0 | 0 | 20 | 0/20 | ztráta zblízka 33 | 1 chycení na pokus, hráč se nehýbe |
| O1e | fight_crowbar_early | 20 | 20/0/0/0/0 | 3.7 | 40/40 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | zásahy ≥ 60 % (playtest 3: 43 %) |
| O2e | fight_knife_early | 20 | 20/0/0/0/0 | 2.6 | 40/40 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | zásahy ≥ 60 % (playtest 3: 43 %) |

## Boj (sekce 12.8 obrany)

Reakce = nezabíjející zásahy se zapotácením nebo cukem. Odhoz = medián `knockback_applied` zapotácejících zásahů (m). KILLED s výpadem = pokusy KILLED, kde zombie před zabitím začala výpad. Chycení max = nejvíc chycení v jednom pokusu (i po výsledku, do konce pokusu botem).

| ID | scénář | reakce | odhoz m | KILLED s výpadem | chycení max |
|---|---|---|---|---|---|
| O4h | fight_bare_hold | 40/40 (100 %) | 1.20 | 0/0 | 5 |
| O1e | fight_crowbar_early | 40/40 (100 %) | 0.63 | 0/0 | 1 |
| O2e | fight_knife_early | 40/40 (100 %) | 0.31 | 0/0 | 1 |
