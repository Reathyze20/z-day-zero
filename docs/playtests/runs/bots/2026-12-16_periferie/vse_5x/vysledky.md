# Boti: 2026-12-16_17-26

Bot (tools/bot_runs.py), 5 opakování, semínka 1001…1005. Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md.

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| H1 | pillar_walk | 5 | 5/0/0/0/0 | 2.2 | - | 0 | 0 | 0 | 5 | 0/5 | - | chycen do 10 s ve 4/5 |
| H2 | car_walk | 5 | 5/0/0/0/0 | 2.2 | - | 6 | 0 | 0 | 5 | 0/5 | ztráta zblízka 6 | chycen do 20 s ve 3/5 |
| H3 | pillar_sprint | 5 | 5/0/0/0/0 | 2.3 | - | 0 | 0 | 0 | 5 | 0/5 | - | chycen po vyčerpání staminy |
| H4 | sprint_escape | 5 | 5/0/0/0/0 | 1.9 | - | 0 | 0 | 0 | 5 | 0/5 | - | — (útěk jen s úkrytem) |
| S1 | break_los_stand | 5 | 5/0/0/0/0 | 7.0 | - | 0 | 0 | 0 | 5 | 0/5 | - | únik (ESCAPED) ve 4/5 |
| S2 | break_los_sneak | 5 | 5/0/0/0/0 | 7.4 | - | 0 | 0 | 0 | 5 | 0/5 | - | únik (ESCAPED) ve 4/5 |
| S3 | hide_quiet | 5 | 5/0/0/0/0 | 3.0 | - | 0 | 1 | 1 | 5 | 0/5 | - | najde ≤ 10 % (cíl 0) |
| S4 | stand_open | 5 | 5/0/0/0/0 | 5.7 | - | 0 | 0 | 0 | 5 | 0/5 | - | najde ≥ 80 % |
| S4g | stand_after_grab | 5 | 5/0/0/0/0 | 1.1 | - | 0 | 0 | 0 | 5 | 0/5 | - | najde ≥ 80 % (BUG-23: 76 %) |
| S8 | gap_escape | 5 | 1/4/0/0/0 | 10.7 | - | 0 | 5 | 1 | 1 | 0/5 | - | únik (ESCAPED) ve 4/5 |
| S9 | corner_escape | 5 | 1/4/0/0/0 | 5.1 | - | 0 | 4 | 0 | 1 | 0/5 | - | únik (ESCAPED) ve 4/5 |
| P1 | sneak_behind | 5 | 5/0/0/0/0 | 3.6 | - | 0 | 2 | 2 | 5 | 5/5 (1.3 m) | - | odhalí nejdál na 2 m (BUG-25) |
| P2 | walk_behind | 5 | 5/0/0/0/0 | 1.8 | - | 0 | 0 | 0 | 5 | 5/5 (3.4 m) | - | odhalí dřív než plížení |
| P3 | sprint_near | 5 | 5/0/0/0/0 | 2.0 | - | 0 | 0 | 0 | 5 | 5/5 (9.9 m) | - | přitáhne zombii |
| O1 | fight_crowbar | 5 | 5/0/0/0/0 | 3.5 | 10/10 (100 %) | 0 | 0 | 0 | 5 | 0/5 | - | zásahy ≥ 50 %, min 3 rány |
| O2 | fight_knife | 5 | 5/0/0/0/0 | 2.5 | 10/10 (100 %) | 0 | 0 | 0 | 5 | 0/5 | - | zásahy ≥ 50 %, min 3 rány |
| O3 | fight_chair | 5 | 5/0/0/0/0 | 4.0 | 10/10 (100 %) | 0 | 0 | 0 | 5 | 0/5 | - | rozbije se, slabá |
| O4 | fight_bare | 5 | 5/0/0/0/0 | 3.1 | 10/10 (100 %) | 0 | 0 | 0 | 5 | 0/5 | - | nezabije |
| O5 | hit_and_run | 5 | 5/0/0/0/0 | 5.8 | 5/5 (100 %) | 5 | 0 | 0 | 5 | 0/5 | ztráta zblízka 5 | aspoň někdy uspěje |
| O1e | fight_crowbar_early | 5 | 5/0/0/0/0 | 3.8 | 10/10 (100 %) | 0 | 0 | 0 | 5 | 0/5 | - | zásahy ≥ 60 % (playtest 3: 43 %) |
| O2e | fight_knife_early | 5 | 5/0/0/0/0 | 2.6 | 10/10 (100 %) | 0 | 0 | 0 | 5 | 0/5 | - | zásahy ≥ 60 % (playtest 3: 43 %) |
| O4h | fight_bare_hold | 5 | 5/0/0/0/0 | 3.1 | 10/10 (100 %) | 0 | 0 | 0 | 5 | 0/5 | - | 1 chycení na pokus, hráč se nehýbe |
| O7 | sneak_kill | 5 | 4/0/1/0/0 | 9.4 | 8/9 (89 %) | 0 | 0 | 0 | 4 | 5/5 (1.8 m) | - | ×2 aspoň v 1/4 pokusů, nezabije jednou ranou |
| V1 | two_zombies_fight | 5 | 5/0/0/0/0 | 2.6 | 5/10 (50 %) | 0 | 0 | 0 | 5 | 5/5 (5.5 m) | - | téměř vždy chycen |
| V2 | two_zombies_run | 5 | 5/0/0/0/0 | 5.8 | - | 0 | 0 | 0 | 5 | 0/5 | - | ESCAPED jen s úkrytem |
| R1 | wander_coverage | 5 | 3/0/0/0/2 | 23.8 | - | 0 | 0 | 0 | 3 | 4/5 (10.0 m) | - | zaseklá 0, 8 oktantů |
| P6a | cone_center_stand | 5 | 5/0/0/0/0 | 1.6 | - | 0 | 0 | 0 | 5 | 5/5 (6.1 m) | - | CHASE do 0,5 s, 5/5 |
| P6b | peri_stand | 5 | 0/0/0/0/5 | - | - | 0 | 0 | 0 | 0 | 0/5 | - | nic, 5/5 |
| P6c | peri_spin | 5 | 0/0/0/0/5 | - | - | 0 | 0 | 0 | 0 | 0/5 | - | nic, 5/5 |
| P6d | peri_walk | 5 | 5/0/0/0/0 | 2.6 | - | 0 | 0 | 0 | 5 | 5/5 (4.9 m) | - | zahlédnutí 0,9–1,3 s, CHASE do 2,2 s, 5/5 |
| P6e | peri_walk_far | 5 | 0/0/0/0/5 | - | - | 0 | 0 | 0 | 0 | 0/5 | - | nic, 5/5 |
| P6f | peri_sneak_near | 5 | 5/0/0/0/0 | 2.3 | - | 0 | 0 | 0 | 5 | 5/5 (2.5 m) | - | zahlédnutí 0,9–1,3 s, CHASE do 2,2 s, 5/5 |
| P6g | peri_sneak_far | 5 | 0/0/0/0/5 | - | - | 0 | 0 | 0 | 0 | 0/5 | - | nic, 5/5 |
| P6h | behind_walk | 5 | 0/0/0/0/5 | - | - | 0 | 0 | 0 | 0 | 0/5 | - | nic, 5/5 |
| P6i | peri_wall | 5 | 0/0/0/0/5 | - | - | 0 | 0 | 0 | 0 | 0/5 | - | nic, 5/5, žádný glimpse |
| P6j | peri_stutter | 5 | 5/0/0/0/0 | 3.2 | - | 0 | 0 | 0 | 5 | 5/5 (5.0 m) | - | zahlédnutí do 6 s, 5/5 |
| P6k | peri_freeze | 5 | 0/0/0/0/5 | - | - | 0 | 0 | 0 | 0 | 0/5 | - | nic do 10 s, 5/5 |
| P6l | peri_walk_hearing | 5 | 5/0/0/0/0 | 2.1 | - | 0 | 0 | 0 | 5 | 5/5 (4.9 m) | - | informativní: hluk, nebo glimpse první; čas do CHASE |

## Boj (sekce 12.8 obrany)

Reakce = nezabíjející zásahy se zapotácením nebo cukem. Odhoz = medián `knockback_applied` zapotácejících zásahů (m). KILLED s výpadem = pokusy KILLED, kde zombie před zabitím začala výpad. Chycení max = nejvíc chycení v jednom pokusu (i po výsledku, do konce pokusu botem). Posun drženého = nejdál, kam se hráč po prvním chycení posunul (m, 12.5: ≤ 0,1).

| ID | scénář | reakce | odhoz m | KILLED s výpadem | chycení max | posun drženého m |
|---|---|---|---|---|---|---|
| H1 | pillar_walk | - | - | 0/0 | 1 | 0.00 |
| H2 | car_walk | - | - | 0/0 | 1 | 0.00 |
| H3 | pillar_sprint | - | - | 0/0 | 1 | 0.00 |
| H4 | sprint_escape | - | - | 0/0 | 1 | 0.00 |
| S1 | break_los_stand | - | - | 0/0 | 1 | 0.00 |
| S2 | break_los_sneak | - | - | 0/0 | 1 | - |
| S3 | hide_quiet | - | - | 0/0 | 1 | 0.00 |
| S4 | stand_open | - | - | 0/0 | 1 | 0.00 |
| S4g | stand_after_grab | - | - | 0/0 | 6 | 0.00 |
| S8 | gap_escape | - | - | 0/0 | 1 | - |
| S9 | corner_escape | - | - | 0/0 | 1 | - |
| P1 | sneak_behind | - | - | 0/0 | 1 | 0.00 |
| P2 | walk_behind | - | - | 0/0 | 1 | - |
| P3 | sprint_near | - | - | 0/0 | 1 | - |
| O1 | fight_crowbar | 10/10 (100 %) | 0.63 | 0/0 | 1 | 0.00 |
| O2 | fight_knife | 10/10 (100 %) | 0.31 | 0/0 | 1 | 0.00 |
| O3 | fight_chair | 10/10 (100 %) | 0.53 | 0/0 | 1 | - |
| O4 | fight_bare | 10/10 (100 %) | 1.20 | 0/0 | 1 | - |
| O5 | hit_and_run | 5/5 (100 %) | 0.63 | 0/0 | 1 | 0.00 |
| O1e | fight_crowbar_early | 10/10 (100 %) | 0.63 | 0/0 | 1 | 0.00 |
| O2e | fight_knife_early | 10/10 (100 %) | 0.31 | 0/0 | 1 | 0.00 |
| O4h | fight_bare_hold | 10/10 (100 %) | 1.20 | 0/0 | 1 | 0.00 |
| O7 | sneak_kill | 7/7 (100 %) | 0.63 | 1/1 | 1 | 0.00 |
| V1 | two_zombies_fight | 5/5 (100 %) | 0.63 | 0/0 | 1 | 0.00 |
| V2 | two_zombies_run | - | - | 0/0 | 1 | - |
| R1 | wander_coverage | - | - | 0/0 | 1 | - |
| P6a | cone_center_stand | - | - | 0/0 | 1 | - |
| P6d | peri_walk | - | - | 0/0 | 1 | - |
| P6f | peri_sneak_near | - | - | 0/0 | 1 | - |
| P6j | peri_stutter | - | - | 0/0 | 1 | - |
| P6l | peri_walk_hearing | - | - | 0/0 | 1 | 0.00 |

## Periferie (periferni_videni.md, sekce 6 a 9)

Časy od startu pokusu: první `glimpse` a vstup do CHASE (medián, min–max). Úhel a vzdálenost prvního zahlédnutí (medián). Přes zeď = `glimpse` s paprskem zdi (musí být 0). Signál u INVESTIGATE = přechody WANDER → INVESTIGATE s událostí `alert` ve stejném snímku. První signál = zdroj prvního `alert` v pokusu (noise / glimpse / glance).

| ID | scénář | zahlédnutí | 1. zahlédnutí s | CHASE | úhel ° | vzdál. m | přes zeď | signál u INVESTIGATE | první signál |
|---|---|---|---|---|---|---|---|---|---|
| P1 | sneak_behind | 0/5 | - | 5/5, 3.2 (3.1–3.3) | - | - | 0 | 5/5 | noise 5 |
| P2 | walk_behind | 0/5 | - | 5/5, 1.4 (1.3–1.4) | - | - | 0 | 5/5 | noise 5 |
| P3 | sprint_near | 0/5 | - | 5/5, 1.2 (1.2–1.2) | - | - | 0 | 5/5 | noise 5 |
| O7 | sneak_kill | 0/5 | - | 5/5, 7.6 (3.8–10.8) | - | - | 0 | 4/4 | noise 4 |
| V1 | two_zombies_fight | 0/5 | - | 5/5, 1.7 (1.6–1.7) | - | - | 0 | 5/5 | noise 5 |
| P6a | cone_center_stand | 0/5 | - | 5/5, 0.3 (0.3–0.3) | - | - | 0 | - | - |
| P6b | peri_stand | 0/5 | - | 0/5 | - | - | 0 | - | - |
| P6c | peri_spin | 0/5 | - | 0/5 | - | - | 0 | - | - |
| P6d | peri_walk | 5/5 | 1.1 (1.1–1.2) | 5/5, 1.5 (1.5–1.6) | 77 | 4.9 | 0 | 5/5 | glimpse 5 |
| P6e | peri_walk_far | 0/5 | - | 0/5 | - | - | 0 | - | - |
| P6f | peri_sneak_near | 5/5 | 1.2 (1.1–1.3) | 5/5, 1.6 (1.5–1.7) | 71 | 2.5 | 0 | 5/5 | glimpse 5 |
| P6g | peri_sneak_far | 0/5 | - | 0/5 | - | - | 0 | - | - |
| P6h | behind_walk | 0/5 | - | 0/5 | - | - | 0 | - | - |
| P6i | peri_wall | 0/5 | - | 0/5 | - | - | 0 | - | - |
| P6j | peri_stutter | 5/5 | 1.7 (1.6–1.8) | 5/5, 2.0 (2.0–2.1) | 62 | 5.0 | 0 | 5/5 | glimpse 5 |
| P6k | peri_freeze | 0/5 | - | 0/5 | - | - | 0 | - | - |
| P6l | peri_walk_hearing | 0/5 | - | 5/5, 1.0 (1.0–1.0) | - | - | 0 | 5/5 | noise 5 |
