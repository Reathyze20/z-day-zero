# Boti: loot_20b

Bot (tools/bot_runs.py), 20 opakování, semínka 1001…1020. Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md.

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| L2 | loot_cileny | 20 | 0/0/0/0/20 | - | - | 0 | 0 | 0 | 0 | 0/20 | - | cílený (2 nejbližší kontejnery, pak domů; arénou prochází zombie, bot se nebrání): zraněn/chycen/vyschlý v <= 25 % běhů (kritérium 3) |
| L3 | loot_kanystr_zraneny | 20 | 0/0/0/0/0 | - | - | 0 | 0 | 0 | 20 | 0/20 | - | zraněný s kanystrem v rukou doběhne domů (30 m) aspoň ve 3 z 10 (kritérium 4) |

## Boj (sekce 12.8 obrany)

Reakce = nezabíjející zásahy se zapotácením, cukem nebo pádem (kolo 2B). Odhoz = medián `knockback_applied` zapotácejících zásahů (m). KILLED s výpadem = pokusy KILLED, kde zombie před zabitím začala výpad. Chycení max = nejvíc chycení v jednom pokusu (i po výsledku, do konce pokusu botem). Posun drženého = nejdál, kam se hráč po prvním chycení posunul (m, 12.5: ≤ 0,1).

| ID | scénář | reakce | odhoz m | KILLED s výpadem | chycení max | posun drženého m |
|---|---|---|---|---|---|---|
| L3 | loot_kanystr_zraneny | - | - | 0/0 | 1 | 0.00 |

## Rvačka (rvacka_pri_chyceni.md, pravidlo 28)

Rvačky = události `grapple` (do konce pokusu botem). V/Z/M = výsledky rvaček ESCAPED_GRAB / WOUNDED / DEAD. Mrtev = pokusy s výsledkem DEAD (medián času od startu pokusu). Reakce = od chycení po první LMB/RMB, délka = délka rvačky (mediány, s). Další zombie = medián vzdálenosti nejbližší další zombie na začátku rvačky (m). Druhá zombie = rvačky ukončené chycením druhou zombií (pravidlo 17).

| ID | scénář | rvačky | V/Z/M | mrtev | metoda | reakce s | délka s | další zombie m | druhá zombie |
|---|---|---|---|---|---|---|---|---|---|
| L3 | loot_kanystr_zraneny | 20 | 0/0/20 | 20/20 (6.5 s) | none 20 | - | 1.40 | - | 0 |
