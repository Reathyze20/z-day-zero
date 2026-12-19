# Boti: 2026-12-16_boj-baseline

Bot (tools/bot_runs.py), 20 opakování, semínka 1001…1020. Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md. Sestavení exp/boj aa20aed (po zombie_honicka, před sekcí 12 obrany).

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| O4 | fight_bare | 20 | 20/0/0/0/0 | 3.1 | 40/40 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | nezabije |
| O3 | fight_chair | 20 | 20/0/0/0/0 | 4.1 | 20/40 (50 %) | 0 | 0 | 0 | 20 | 0/20 | - | rozbije se, slabá |
| O1 | fight_crowbar | 20 | 20/0/0/0/0 | 3.5 | 40/40 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | zásahy ≥ 50 %, min 3 rány |
| O2 | fight_knife | 20 | 20/0/0/0/0 | 2.5 | 40/40 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | zásahy ≥ 50 %, min 3 rány |
| O5 | hit_and_run | 20 | 20/0/0/0/0 | 6.0 | 20/20 (100 %) | 20 | 0 | 0 | 20 | 0/20 | ztráta zblízka 20 | aspoň někdy uspěje |
| V1 | two_zombies_fight | 20 | 20/0/0/0/0 | 3.3 | 20/24 (83 %) | 0 | 0 | 0 | 20 | 20/20 (5.5 m) | víc zombie 20 | téměř vždy chycen |

## Boj (sekce 12.8 obrany)

Reakce = nezabíjející zásahy se zapotácením nebo cukem. Odhoz = medián `knockback_applied` zapotácejících zásahů (m). KILLED s výpadem = pokusy KILLED, kde zombie před zabitím začala výpad. Chycení max = nejvíc chycení v jednom pokusu (i po výsledku, do konce pokusu botem).

| ID | scénář | reakce | odhoz m | KILLED s výpadem | chycení max |
|---|---|---|---|---|---|
| O4 | fight_bare | 20/40 (50 %) | 1.20 | 0/0 | 1 |
| O3 | fight_chair | 20/20 (100 %) | 1.01 | 0/0 | 1 |
| O1 | fight_crowbar | 20/40 (50 %) | 0.48 | 0/0 | 1 |
| O2 | fight_knife | 20/40 (50 %) | 0.01 | 0/0 | 1 |
| O5 | hit_and_run | 20/20 (100 %) | 0.48 | 0/0 | 1 |
| V1 | two_zombies_fight | 20/20 (100 %) | 0.48 | 0/0 | 2 |
