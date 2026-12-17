# Boti: bug33

Bot (tools/bot_runs.py), 20 opakování, semínka 1001…1020. Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md.

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| H1 | pillar_walk | 20 | 18/0/0/0/2 | 6.3 | - | 6 | 0 | 0 | 18 | 0/20 | ztráta zblízka 6 | chycen do 10 s ve 4/5 |
| H7 | house_corner | 20 | 20/0/0/0/0 | 3.8 | - | 20 | 0 | 0 | 20 | 0/20 | ztráta zblízka 20 | přeběhnutí v rohu ano, návrat k rohu 0 |

## Boj (sekce 12.8 obrany)

Reakce = nezabíjející zásahy se zapotácením, cukem nebo pádem (kolo 2B). Odhoz = medián `knockback_applied` zapotácejících zásahů (m). KILLED s výpadem = pokusy KILLED, kde zombie před zabitím začala výpad. Chycení max = nejvíc chycení v jednom pokusu (i po výsledku, do konce pokusu botem). Posun drženého = nejdál, kam se hráč po prvním chycení posunul (m, 12.5: ≤ 0,1).

| ID | scénář | reakce | odhoz m | KILLED s výpadem | chycení max | posun drženého m |
|---|---|---|---|---|---|---|
| H1 | pillar_walk | - | - | 0/0 | 1 | 0.00 |
| H7 | house_corner | - | - | 0/0 | 1 | 0.00 |

## Cesta (pravidlo 93)

Návraty = kolikrát zombie znovu zamířila na roh cesty, který do 1 s předtím odškrtla (`wp_return`, cíl 0). Pokusy = v kolika pokusech aspoň jeden. Kmitání = nález CHASE ↔ SEARCH (musí zůstat 0).

| ID | scénář | návraty | pokusy s návratem | kmitání |
|---|---|---|---|---|
| H1 | pillar_walk | 0 | 0/20 | 0 |
| H7 | house_corner | 0 | 0/20 | 0 |
