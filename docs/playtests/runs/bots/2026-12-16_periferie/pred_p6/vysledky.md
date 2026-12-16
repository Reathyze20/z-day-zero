# Boti: pred_p6

Bot (tools/bot_runs.py), 20 opakování, semínka 1001…1020. Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md. Přepis zombie: tune_peripheral_range=0.

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| P6a | cone_center_stand | 20 | 20/0/0/0/0 | 1.6 | - | 0 | 0 | 0 | 20 | 20/20 (6.0 m) | - | CHASE do 0,5 s, 5/5 |
| P6b | peri_stand | 20 | 0/0/0/0/20 | - | - | 0 | 0 | 0 | 0 | 0/20 | - | nic, 5/5 |
| P6c | peri_spin | 20 | 0/0/0/0/20 | - | - | 0 | 0 | 0 | 0 | 0/20 | - | nic, 5/5 |
| P6d | peri_walk | 20 | 0/0/0/0/20 | - | - | 0 | 0 | 0 | 0 | 0/20 | - | zahlédnutí 0,9–1,3 s, CHASE do 2,2 s, 5/5 |
| P6e | peri_walk_far | 20 | 0/0/0/0/20 | - | - | 0 | 0 | 0 | 0 | 0/20 | - | nic, 5/5 |
| P6f | peri_sneak_near | 20 | 0/0/0/0/20 | - | - | 0 | 0 | 0 | 0 | 0/20 | - | zahlédnutí 0,9–1,3 s, CHASE do 2,2 s, 5/5 |
| P6g | peri_sneak_far | 20 | 0/0/0/0/20 | - | - | 0 | 0 | 0 | 0 | 0/20 | - | nic, 5/5 |
| P6h | behind_walk | 20 | 0/0/0/0/20 | - | - | 0 | 0 | 0 | 0 | 0/20 | - | nic, 5/5 |
| P6i | peri_wall | 20 | 0/0/0/0/20 | - | - | 0 | 0 | 0 | 0 | 0/20 | - | nic, 5/5, žádný glimpse |
| P6j | peri_stutter | 20 | 0/0/0/0/20 | - | - | 0 | 0 | 0 | 0 | 0/20 | - | zahlédnutí do 6 s, 5/5 |
| P6k | peri_freeze | 20 | 0/0/0/0/20 | - | - | 0 | 0 | 0 | 0 | 0/20 | - | nic do 10 s, 5/5 |
| P6l | peri_walk_hearing | 20 | 20/0/0/0/0 | 2.1 | - | 0 | 0 | 0 | 20 | 20/20 (4.9 m) | - | informativní: hluk, nebo glimpse první; čas do CHASE |

## Boj (sekce 12.8 obrany)

Reakce = nezabíjející zásahy se zapotácením nebo cukem. Odhoz = medián `knockback_applied` zapotácejících zásahů (m). KILLED s výpadem = pokusy KILLED, kde zombie před zabitím začala výpad. Chycení max = nejvíc chycení v jednom pokusu (i po výsledku, do konce pokusu botem). Posun drženého = nejdál, kam se hráč po prvním chycení posunul (m, 12.5: ≤ 0,1).

| ID | scénář | reakce | odhoz m | KILLED s výpadem | chycení max | posun drženého m |
|---|---|---|---|---|---|---|
| P6a | cone_center_stand | - | - | 0/0 | 1 | 0.00 |
| P6l | peri_walk_hearing | - | - | 0/0 | 1 | 0.00 |

## Periferie (periferni_videni.md, sekce 6 a 9)

Časy od startu pokusu: první `glimpse` a vstup do CHASE (medián, min–max). Úhel a vzdálenost prvního zahlédnutí (medián). Přes zeď = `glimpse` s paprskem zdi (musí být 0). Signál u INVESTIGATE = přechody WANDER → INVESTIGATE s událostí `alert` ve stejném snímku. První signál = zdroj prvního `alert` v pokusu (noise / glimpse / glance).

| ID | scénář | zahlédnutí | 1. zahlédnutí s | CHASE | úhel ° | vzdál. m | přes zeď | signál u INVESTIGATE | první signál |
|---|---|---|---|---|---|---|---|---|---|
| P6a | cone_center_stand | 0/20 | - | 20/20, 0.3 (0.3–0.3) | - | - | 0 | - | - |
| P6b | peri_stand | 0/20 | - | 0/20 | - | - | 0 | - | - |
| P6c | peri_spin | 0/20 | - | 0/20 | - | - | 0 | - | - |
| P6d | peri_walk | 0/20 | - | 0/20 | - | - | 0 | - | - |
| P6e | peri_walk_far | 0/20 | - | 0/20 | - | - | 0 | - | - |
| P6f | peri_sneak_near | 0/20 | - | 0/20 | - | - | 0 | - | - |
| P6g | peri_sneak_far | 0/20 | - | 0/20 | - | - | 0 | - | - |
| P6h | behind_walk | 0/20 | - | 0/20 | - | - | 0 | - | - |
| P6i | peri_wall | 0/20 | - | 0/20 | - | - | 0 | - | - |
| P6j | peri_stutter | 0/20 | - | 0/20 | - | - | 0 | - | - |
| P6k | peri_freeze | 0/20 | - | 0/20 | - | - | 0 | - | - |
| P6l | peri_walk_hearing | 0/20 | - | 20/20, 1.0 (1.0–1.1) | - | - | 0 | 20/20 | noise 20 |
