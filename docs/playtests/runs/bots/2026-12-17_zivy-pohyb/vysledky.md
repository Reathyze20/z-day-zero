# Boti: 2026-12-17_zivy-pohyb

Bot (tools/bot_runs.py), 20 opakování, semínka 1001…1020. Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md.

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| H1 | pillar_walk | 20 | 0/0/0/0/20 | - | - | 0 | 20 | 0 | 0 | 0/20 | konec hledání u hráče 19, kroužení 4 | chycen do 10 s ve 4/5 |
| S8 | gap_escape | 20 | 5/15/0/0/0 | 17.4 | - | 0 | 20 | 5 | 5 | 0/20 | - | únik (ESCAPED) ve 4/5 |
| S9 | corner_escape | 20 | 0/20/0/0/0 | - | - | 0 | 20 | 0 | 0 | 0/20 | - | únik (ESCAPED) ve 4/5 |
| O1 | fight_crowbar | 20 | 20/0/0/0/0 | 4.3 | 40/40 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | zásahy ≥ 50 %, min 3 rány |
| O1z | fight_crowbar_heavy | 20 | 10/0/10/0/0 | 6.7 | 60/63 (95 %) | 0 | 0 | 0 | 10 | 0/20 | - | KILLED 40–60 % (obrana 111) |
| V1z | two_zombies_fight_heavy | 20 | 20/0/0/0/0 | 2.6 | 20/20 (100 %) | 0 | 0 | 0 | 20 | 20/20 (5.3 m) | víc zombie 20 | CAUGHT ≥ 90 % (obrana 111) |

## Boj (sekce 12.8 obrany)

Reakce = nezabíjející zásahy se zapotácením, cukem nebo pádem (kolo 2B). Odhoz = medián `knockback_applied` zapotácejících zásahů (m). KILLED s výpadem = pokusy KILLED, kde zombie před zabitím začala výpad. Chycení max = nejvíc chycení v jednom pokusu (i po výsledku, do konce pokusu botem). Posun drženého = nejdál, kam se hráč po prvním chycení posunul (m, 12.5: ≤ 0,1).

| ID | scénář | reakce | odhoz m | KILLED s výpadem | chycení max | posun drženého m |
|---|---|---|---|---|---|---|
| S8 | gap_escape | - | - | 0/0 | 1 | - |
| O1 | fight_crowbar | 40/40 (100 %) | 0.63 | 0/0 | 1 | - |
| O1z | fight_crowbar_heavy | 32/50 (64 %) | 0.63 | 5/10 | 1 | 0.00 |
| V1z | two_zombies_fight_heavy | 20/20 (100 %) | - | 0/0 | 1 | 0.00 |

## Zóny (obrana kolo 2B, pravidlo 73)

Zásahy podle zóny H / T / N (hlava, trup, nohy). Podraž. / sraž. = zásahy, které zombii podrazily (nohy) nebo srazily (hlava). Dorazení = zásahy hlavy ležící zombie. Útěk po kulhání = ESCAPED po zásahu, který zombii rozkulhal (z ESCAPED). Kopnutí = zásahy kopnutím (sekce 14). Útěk po podražení = ESCAPED po podražení (z ESCAPED, pravidlo 111).

| ID | scénář | zóny | kopnutí | podraž. / sraž. | dorazení | útěk po kulhání | útěk po podražení |
|---|---|---|---|---|---|---|---|
| O1 | fight_crowbar | H0 T40 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |
| O1z | fight_crowbar_heavy | H28 T7 N25 | 25 | 18 / 0 | 28 | 0/0 | 0/0 |
| V1z | two_zombies_fight_heavy | H0 T0 N20 | 20 | 20 / 0 | 0 | 0/0 | 0/0 |

## Výdrž (telo_a_utek.md, pravidlo 58)

Vyčerpán = pokusy s aspoň jedním vzorkem unaveného běhu (`tired_run`). Podíly = část vzorků hráčů v unaveném běhu a ve sprintu.

| ID | scénář | vyčerpán | unavený běh | sprint |
|---|---|---|---|---|
| S8 | gap_escape | 0/20 | 0 % | 9 % |
| S9 | corner_escape | 0/20 | 0 % | 12 % |

## Srovnání s cíli 0.0.3e (spec `docs/design/telo_a_utek.md` kap. 7) a s částí 1, výchozí hodnoty

Živý pohyb (pravidla 58–64) se spec výchozími hodnotami: `tune_sprint_drain` 15, `tune_unlock_at` 15,
`tune_regen_delay` 0,5, `tune_tired_run_speed` 4,0, `tune_face_move_when_running` 1, `tune_backpedal_factor` 0,75,
náklon hráč 8° / 10, zombie 6° / 10. Žádné ladění.

| ID | část 1 (`2026-12-17_0.0.3e-cast1`, n=20) | teď (n=20) | cíl | splněno |
|---|---|---|---|---|
| H1 | 0 C, 20 T | 0 C, 20 T (stejné nálezy: konec hledání u hráče 19, kroužení 4) | chycen ≥ 18/20 | **ne** (beze změny, příčina viz část 1) |
| S8 | útěk 15/20, 5 C (medián 17,4 s) | útěk 15/20, 5 C (medián 17,4 s) | útěk ≥ 15/20 | ano (na hraně, beze změny) |
| S9 | útěk 20/20 | útěk 20/20 | útěk ≥ 15/20 | ano |
| V1z | 20 C (2,6 s) | 20 C (2,6 s) | beze změny, chycen | ano |
| O1z | 10 C / 10 K | 10 C / 10 K | beze změny (KILLED 40–60 %) | ano |
| O1 | 20 C (4,3 s) | 20 C (4,3 s) | beze změny, chycen | ano |

Výsledky jsou shodné s částí 1 na stejných semínkách, a to se dalo čekat:

- Výdrž botů v S8 a S9 nekleslá pod 52 (sprint 9 a 12 % vzorků), takže vyčerpání a unavený běh (58, 61)
  se v těchto scénářích neprojeví (0/20 vyčerpaných). Nižší čerpání sprintu jim jen nechá víc výdrže.
- Headless bot nemá kurzor (`cursor_yaw()` je null), takže se natáčel po směru pohybu už před pravidlem 62;
  chůze pozpátku (63) nastane jen v pár snímcích při obratu a náklon (64) je jen obraz.

Unavený běh tedy boti zatím neověřují. Ověří ho scénáře U1/U2 (část 2) nebo hraní.
