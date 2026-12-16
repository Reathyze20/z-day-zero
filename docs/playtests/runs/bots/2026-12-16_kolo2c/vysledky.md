# Boti: 2026-12-16_kolo2c

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| P6h | behind_walk | 20 | 0/0/0/0/20 | - | - | 0 | 0 | 0 | 0 | 0/20 | - | nic, 5/5 |
| P6a | cone_center_stand | 20 | 20/0/0/0/0 | 1.6 | - | 0 | 0 | 0 | 20 | 20/20 (6.0 m) | - | CHASE do 0,5 s, 5/5 |
| O1 | fight_crowbar | 20 | 20/0/0/0/0 | 3.5 | 40/40 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | zásahy ≥ 50 %, min 3 rány |
| O1z | fight_crowbar_heavy | 20 | 10/0/10/0/0 | 6.0 | 53/63 (84 %) | 0 | 0 | 0 | 10 | 0/20 | - | KILLED 40–60 % (obrana 111) |
| S8 | gap_escape | 20 | 5/15/0/0/0 | 10.8 | - | 0 | 20 | 5 | 5 | 0/20 | - | únik (ESCAPED) ve 4/5 |
| K1 | kick_and_run | 20 | 20/0/0/0/0 | 11.7 | 18/20 (90 %) | 18 | 0 | 0 | 20 | 0/20 | ztráta zblízka 18 | KILLED 0 %, ESCAPED po podražení ≥ 1/4 (obrana 111) |
| P6k | peri_freeze | 20 | 0/0/0/0/20 | - | - | 0 | 0 | 0 | 0 | 0/20 | - | nic do 10 s, 5/5 |
| P6g | peri_sneak_far | 20 | 0/0/0/0/20 | - | - | 0 | 0 | 0 | 0 | 0/20 | - | nic, 5/5 |
| P6f | peri_sneak_near | 20 | 20/0/0/0/0 | 2.5 | - | 0 | 0 | 0 | 20 | 20/20 (2.5 m) | - | zahlédnutí 0,9–1,3 s, CHASE do 2,2 s, 5/5 |
| P6c | peri_spin | 20 | 0/0/0/0/20 | - | - | 0 | 0 | 0 | 0 | 0/20 | - | nic, 5/5 |
| P6b | peri_stand | 20 | 0/0/0/0/20 | - | - | 0 | 0 | 0 | 0 | 0/20 | - | nic, 5/5 |
| P6j | peri_stutter | 20 | 20/0/0/0/0 | 3.3 | - | 0 | 0 | 0 | 20 | 20/20 (5.0 m) | - | zahlédnutí do 6 s, 5/5 |
| P6d | peri_walk | 20 | 20/0/0/0/0 | 2.8 | - | 0 | 0 | 0 | 20 | 20/20 (4.9 m) | - | zahlédnutí 0,9–1,3 s, CHASE do 2,2 s, 5/5 |
| P6e | peri_walk_far | 20 | 0/0/0/0/20 | - | - | 0 | 0 | 0 | 0 | 0/20 | - | nic, 5/5 |
| P6l | peri_walk_hearing | 20 | 20/0/0/0/0 | 2.2 | - | 0 | 0 | 0 | 20 | 20/20 (4.9 m) | - | informativní: hluk, nebo glimpse první; čas do CHASE |
| P6i | peri_wall | 20 | 0/0/0/0/20 | - | - | 0 | 0 | 0 | 0 | 0/20 | - | nic, 5/5, žádný glimpse |
| H1 | pillar_walk | 20 | 20/0/0/0/0 | 2.5 | - | 0 | 0 | 0 | 20 | 0/20 | - | chycen do 10 s ve 4/5 |
| V1 | two_zombies_fight | 20 | 20/0/0/0/0 | 2.5 | 20/24 (83 %) | 0 | 0 | 0 | 20 | 20/20 (5.5 m) | víc zombie 8 | téměř vždy chycen |
| V1z | two_zombies_fight_heavy | 20 | 20/0/0/0/0 | 2.5 | 18/20 (90 %) | 0 | 0 | 0 | 20 | 20/20 (5.5 m) | víc zombie 6 | CAUGHT ≥ 90 % (obrana 111) |

## Boj (sekce 12.8 obrany)

Reakce = nezabíjející zásahy se zapotácením, cukem nebo pádem (kolo 2B). Odhoz = medián `knockback_applied` zapotácejících zásahů (m). KILLED s výpadem = pokusy KILLED, kde zombie před zabitím začala výpad. Chycení max = nejvíc chycení v jednom pokusu (i po výsledku, do konce pokusu botem). Posun drženého = nejdál, kam se hráč po prvním chycení posunul (m, 12.5: ≤ 0,1).

| ID | scénář | reakce | odhoz m | KILLED s výpadem | chycení max | posun drženého m |
|---|---|---|---|---|---|---|
| P6a | cone_center_stand | - | - | 0/0 | 1 | 0.00 |
| O1 | fight_crowbar | 40/40 (100 %) | 0.63 | 0/0 | 1 | 0.00 |
| O1z | fight_crowbar_heavy | 25/43 (58 %) | 0.63 | 5/10 | 1 | 0.00 |
| S8 | gap_escape | - | - | 0/0 | 1 | - |
| K1 | kick_and_run | 18/18 (100 %) | - | 0/0 | 1 | 0.00 |
| P6f | peri_sneak_near | - | - | 0/0 | 1 | 0.00 |
| P6j | peri_stutter | - | - | 0/0 | 1 | 0.00 |
| P6d | peri_walk | - | - | 0/0 | 1 | 0.00 |
| P6l | peri_walk_hearing | - | - | 0/0 | 1 | - |
| H1 | pillar_walk | - | - | 0/0 | 1 | 0.00 |
| V1 | two_zombies_fight | 20/20 (100 %) | 0.63 | 0/0 | 1 | 0.00 |
| V1z | two_zombies_fight_heavy | 18/18 (100 %) | - | 0/0 | 1 | 0.00 |

## Zóny (obrana kolo 2B, pravidlo 73)

Zásahy podle zóny H / T / N (hlava, trup, nohy). Podraž. / sraž. = zásahy, které zombii podrazily (nohy) nebo srazily (hlava). Dorazení = zásahy hlavy ležící zombie. Útěk po kulhání = ESCAPED po zásahu, který zombii rozkulhal (z ESCAPED). Kopnutí = zásahy kopnutím (sekce 14). Útěk po podražení = ESCAPED po podražení (z ESCAPED, pravidlo 111).

| ID | scénář | zóny | kopnutí | podraž. / sraž. | dorazení | útěk po kulhání | útěk po podražení |
|---|---|---|---|---|---|---|---|
| O1 | fight_crowbar | H0 T40 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |
| O1z | fight_crowbar_heavy | H28 T7 N18 | 18 | 18 / 0 | 28 | 0/0 | 0/0 |
| K1 | kick_and_run | H0 T0 N18 | 18 | 18 / 0 | 0 | 0/0 | 0/0 |
| V1 | two_zombies_fight | H0 T20 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |
| V1z | two_zombies_fight_heavy | H0 T0 N18 | 18 | 18 / 0 | 0 | 0/0 | 0/0 |

## Periferie (periferni_videni.md, sekce 6 a 9)

Časy od startu pokusu: první `glimpse` a vstup do CHASE (medián, min–max). Úhel a vzdálenost prvního zahlédnutí (medián). Přes zeď = `glimpse` s paprskem zdi (musí být 0). Signál u INVESTIGATE = přechody WANDER → INVESTIGATE s událostí `alert` ve stejném snímku. První signál = zdroj prvního `alert` v pokusu (noise / glimpse / glance). Signál → CHASE = od prvního `alert` do CHASE téže zombie (s, medián, min–max).

| ID | scénář | zahlédnutí | 1. zahlédnutí s | CHASE | signál → CHASE s | úhel ° | vzdál. m | přes zeď | signál u INVESTIGATE | první signál |
|---|---|---|---|---|---|---|---|---|---|---|
| P6h | behind_walk | 0/20 | - | 0/20 | - | - | - | 0 | - | - |
| P6a | cone_center_stand | 0/20 | - | 20/20, 0.3 (0.3–0.3) | - | - | - | 0 | - | - |
| P6k | peri_freeze | 0/20 | - | 0/20 | - | - | - | 0 | - | - |
| P6g | peri_sneak_far | 0/20 | - | 0/20 | - | - | - | 0 | - | - |
| P6f | peri_sneak_near | 20/20 | 1.2 (1.1–1.3) | 20/20, 1.8 (1.7–1.9) | 0.55 (0.55–0.55) | 69 | 2.5 | 0 | 20/20 | glimpse 20 |
| P6c | peri_spin | 0/20 | - | 0/20 | - | - | - | 0 | - | - |
| P6b | peri_stand | 0/20 | - | 0/20 | - | - | - | 0 | - | - |
| P6j | peri_stutter | 20/20 | 1.7 (1.6–2.5) | 20/20, 2.2 (2.2–3.0) | 0.55 (0.55–0.55) | 62 | 5.0 | 0 | 20/20 | glimpse 20 |
| P6d | peri_walk | 20/20 | 1.1 (1.1–1.2) | 20/20, 1.7 (1.7–1.8) | 0.55 (0.55–0.55) | 77 | 4.9 | 0 | 20/20 | glimpse 20 |
| P6e | peri_walk_far | 0/20 | - | 0/20 | - | - | - | 0 | - | - |
| P6l | peri_walk_hearing | 0/20 | - | 20/20, 1.1 (1.1–1.2) | 0.55 (0.55–0.55) | - | - | 0 | 20/20 | noise 20 |
| P6i | peri_wall | 0/20 | - | 0/20 | - | - | - | 0 | - | - |
