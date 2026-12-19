# Boti: S8_S9_zaklad (kód zombie z commitu 2449083, před zombie_honicka P1)

Bot (tools/bot_runs.py), 5 opakování, semínka 1001…1005. Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md.

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| S8 | gap_escape | 5 | 0/5/0/0/0 | - | - | 0 | 5 | 0 | 0 | 0/5 | - | únik (ESCAPED) ve 4/5 |
| S9 | corner_escape | 5 | 1/4/0/0/0 | 5.1 | - | 0 | 4 | 0 | 1 | 0/5 | - | únik (ESCAPED) ve 4/5 |
