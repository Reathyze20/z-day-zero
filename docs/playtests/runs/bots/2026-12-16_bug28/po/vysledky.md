# Boti: po

Bot (tools/bot_runs.py), 20 opakování, semínka 1001…1020. Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md.

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| H1 | pillar_walk | 20 | 20/0/0/0/0 | 2.5 | - | 0 | 0 | 0 | 20 | 0/20 | - | chycen do 10 s ve 4/5 |
| S3 | hide_quiet | 20 | 20/0/0/0/0 | 3.0 | - | 0 | 3 | 3 | 20 | 0/20 | - | najde ≤ 10 % (cíl 0) |
| P6a | cone_center_stand | 20 | 20/0/0/0/0 | 1.6 | - | 0 | 0 | 0 | 20 | 20/20 (6.0 m) | - | CHASE do 0,5 s, 5/5 |
| P6d | peri_walk | 20 | 20/0/0/0/0 | 2.8 | - | 0 | 0 | 0 | 20 | 20/20 (4.9 m) | - | zahlédnutí 0,9–1,3 s, CHASE do 2,2 s, 5/5 |
| P6l | peri_walk_hearing | 20 | 20/0/0/0/0 | 2.2 | - | 0 | 0 | 0 | 20 | 20/20 (4.9 m) | - | informativní: hluk, nebo glimpse první; čas do CHASE |

## Boj (sekce 12.8 obrany)

Reakce = nezabíjející zásahy se zapotácením nebo cukem. Odhoz = medián `knockback_applied` zapotácejících zásahů (m). KILLED s výpadem = pokusy KILLED, kde zombie před zabitím začala výpad. Chycení max = nejvíc chycení v jednom pokusu (i po výsledku, do konce pokusu botem). Posun drženého = nejdál, kam se hráč po prvním chycení posunul (m, 12.5: ≤ 0,1).

| ID | scénář | reakce | odhoz m | KILLED s výpadem | chycení max | posun drženého m |
|---|---|---|---|---|---|---|
| H1 | pillar_walk | - | - | 0/0 | 1 | 0.00 |
| S3 | hide_quiet | - | - | 0/0 | 1 | 0.00 |
| P6a | cone_center_stand | - | - | 0/0 | 1 | 0.00 |
| P6d | peri_walk | - | - | 0/0 | 1 | 0.00 |
| P6l | peri_walk_hearing | - | - | 0/0 | 1 | - |

## Periferie (periferni_videni.md, sekce 6 a 9)

Časy od startu pokusu: první `glimpse` a vstup do CHASE (medián, min–max). Úhel a vzdálenost prvního zahlédnutí (medián). Přes zeď = `glimpse` s paprskem zdi (musí být 0). Signál u INVESTIGATE = přechody WANDER → INVESTIGATE s událostí `alert` ve stejném snímku. První signál = zdroj prvního `alert` v pokusu (noise / glimpse / glance). Signál → CHASE = od prvního `alert` do CHASE téže zombie (s, medián, min–max).

| ID | scénář | zahlédnutí | 1. zahlédnutí s | CHASE | signál → CHASE s | úhel ° | vzdál. m | přes zeď | signál u INVESTIGATE | první signál |
|---|---|---|---|---|---|---|---|---|---|---|
| P6a | cone_center_stand | 0/20 | - | 20/20, 0.3 (0.3–0.3) | - | - | - | 0 | - | - |
| P6d | peri_walk | 20/20 | 1.1 (1.1–1.2) | 20/20, 1.7 (1.7–1.8) | 0.55 (0.55–0.55) | 77 | 4.9 | 0 | 20/20 | glimpse 20 |
| P6l | peri_walk_hearing | 0/20 | - | 20/20, 1.1 (1.1–1.2) | 0.55 (0.55–0.55) | - | - | 0 | 20/20 | noise 20 |
