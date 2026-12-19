# Boti: po_P2

Bot (tools/bot_runs.py), 5 opakování, semínka 1001…1005. Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md.

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| H1 | pillar_walk | 5 | 5/0/0/0/0 | 2.2 | - | 0 | 0 | 0 | 5 | 0/5 | - | chycen do 10 s ve 4/5 |
| H2 | car_walk | 5 | 5/0/0/0/0 | 2.2 | - | 6 | 0 | 0 | 5 | 0/5 | ztráta zblízka 6 | chycen do 20 s ve 3/5 |
| S3 | hide_quiet | 5 | 5/0/0/0/0 | 3.0 | - | 0 | 1 | 1 | 5 | 0/5 | - | najde ≤ 10 % (cíl 0) |
| S8 | gap_escape | 5 | 1/4/0/0/0 | 10.7 | - | 0 | 5 | 1 | 1 | 0/5 | - | únik (ESCAPED) ve 4/5 |
| S9 | corner_escape | 5 | 1/4/0/0/0 | 5.1 | - | 0 | 4 | 0 | 1 | 0/5 | - | únik (ESCAPED) ve 4/5 |
| P1 | sneak_behind | 5 | 5/0/0/0/0 | 3.8 | - | 0 | 3 | 3 | 5 | 5/5 (1.4 m) | - | neodhalí do 1 m |
| O5 | hit_and_run | 5 | 5/0/0/0/0 | 5.9 | 5/5 (100 %) | 5 | 0 | 0 | 5 | 0/5 | ztráta zblízka 5 | aspoň někdy uspěje |
| O7 | sneak_kill | 5 | 5/0/0/0/0 | 8.8 | 6/8 (75 %) | 0 | 0 | 0 | 5 | 5/5 (1.8 m) | - | ×2 poškození, nezabije jednou ranou |
