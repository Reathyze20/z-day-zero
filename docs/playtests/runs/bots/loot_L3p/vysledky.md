# Boti: loot_L3p

Bot (tools/bot_runs.py), 20 opakování, semínka 1001…1020. Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md.

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| L3p | loot_kanystr_pusti | 20 | 0/0/0/0/20 | - | - | 0 | 0 | 0 | 0 | 0/20 | - | jako L3, ale bot pustí kanystr (G), když je zombie blíž než 6 m, pak běží domů: doma >= 30 % (kritérium 4) |

## Výdrž (telo_a_utek.md, pravidlo 58)

Vyčerpán = pokusy s aspoň jedním vzorkem unaveného běhu (`tired_run`). Podíly = část vzorků hráčů v unaveném běhu a ve sprintu.

| ID | scénář | vyčerpán | unavený běh | sprint |
|---|---|---|---|---|
| L3p | loot_kanystr_pusti | 0/20 | 0 % | 97 % |
