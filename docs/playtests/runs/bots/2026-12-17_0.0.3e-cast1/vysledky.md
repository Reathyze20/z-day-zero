# Boti: 2026-12-17_0.0.3e-cast1

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| S9 | corner_escape | 20 | 0/20/0/0/0 | - | - | 0 | 20 | 0 | 0 | 0/20 | - | únik (ESCAPED) ve 4/5 |
| O1 | fight_crowbar | 20 | 20/0/0/0/0 | 4.3 | 40/40 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | zásahy ≥ 50 %, min 3 rány |
| O1z | fight_crowbar_heavy | 20 | 10/0/10/0/0 | 6.7 | 60/63 (95 %) | 0 | 0 | 0 | 10 | 0/20 | - | KILLED 40–60 % (obrana 111) |
| S8 | gap_escape | 20 | 5/15/0/0/0 | 17.4 | - | 0 | 20 | 5 | 5 | 0/20 | - | únik (ESCAPED) ve 4/5 |
| H1 | pillar_walk | 20 | 0/0/0/0/20 | - | - | 0 | 20 | 0 | 0 | 0/20 | konec hledání u hráče 19, kroužení 4 | chycen do 10 s ve 4/5 |
| V1z | two_zombies_fight_heavy | 20 | 20/0/0/0/0 | 2.6 | 20/20 (100 %) | 0 | 0 | 0 | 20 | 20/20 (5.3 m) | víc zombie 20 | CAUGHT ≥ 90 % (obrana 111) |

## Boj (sekce 12.8 obrany)

Reakce = nezabíjející zásahy se zapotácením, cukem nebo pádem (kolo 2B). Odhoz = medián `knockback_applied` zapotácejících zásahů (m). KILLED s výpadem = pokusy KILLED, kde zombie před zabitím začala výpad. Chycení max = nejvíc chycení v jednom pokusu (i po výsledku, do konce pokusu botem). Posun drženého = nejdál, kam se hráč po prvním chycení posunul (m, 12.5: ≤ 0,1).

| ID | scénář | reakce | odhoz m | KILLED s výpadem | chycení max | posun drženého m |
|---|---|---|---|---|---|---|
| O1 | fight_crowbar | 40/40 (100 %) | 0.63 | 0/0 | 1 | - |
| O1z | fight_crowbar_heavy | 32/50 (64 %) | 0.63 | 5/10 | 1 | 0.00 |
| S8 | gap_escape | - | - | 0/0 | 1 | - |
| V1z | two_zombies_fight_heavy | 20/20 (100 %) | - | 0/0 | 1 | 0.00 |

## Zóny (obrana kolo 2B, pravidlo 73)

Zásahy podle zóny H / T / N (hlava, trup, nohy). Podraž. / sraž. = zásahy, které zombii podrazily (nohy) nebo srazily (hlava). Dorazení = zásahy hlavy ležící zombie. Útěk po kulhání = ESCAPED po zásahu, který zombii rozkulhal (z ESCAPED). Kopnutí = zásahy kopnutím (sekce 14). Útěk po podražení = ESCAPED po podražení (z ESCAPED, pravidlo 111).

| ID | scénář | zóny | kopnutí | podraž. / sraž. | dorazení | útěk po kulhání | útěk po podražení |
|---|---|---|---|---|---|---|---|
| O1 | fight_crowbar | H0 T40 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |
| O1z | fight_crowbar_heavy | H28 T7 N25 | 25 | 18 / 0 | 28 | 0/0 | 0/0 |
| V1z | two_zombies_fight_heavy | H0 T0 N20 | 20 | 20 / 0 | 0 | 0/0 | 0/0 |

## Srovnání s cíli 0.0.3e (spec `docs/design/telo_a_utek.md` kap. 7), výchozí hodnoty

| ID | základ (po-merge-main n=10 / kolo2c n=20) | teď (n=20) | cíl | splněno |
|---|---|---|---|---|
| H1 | 10/0 C, medián 2,5 s / 20/0 C | **0 C, 20 T** (zombie hráče u sloupu nikdy nevidí, 19× konec hledání u hráče) | chycen ≥ 18/20 | **ne** |
| S8 | útěk 8/10 / 15/20 | útěk 15/20 | útěk ≥ 15/20 | ano (na hraně) |
| S9 | útěk 4/5 (2026-12-16_15-42) | útěk 20/20 | útěk ≥ 15/20 | ano |
| V1z | 10 C / 20 C | 20 C | beze změny | ano |
| O1z | 5 C / 5 K / 10 C / 10 K | 10 C / 10 K | beze změny (KILLED 40–60 %) | ano |
| O1 | 20 C | 20 C | beze změny | ano |

Výpady v záznamech: O1 20 (všechny skončily bez chycení, zombie je zasažená dřív, než doběhne), O1z 20, V1z 40, S8 5, S9 0, H1 0
(zombie hráče u sloupu nevidí, výpad se spouští jen při vidění, pravidlo 19). Přelezení: plot v těchto scénářích nikdo nepotká.

### H1: proč zombie kolem sloupu nechytí

Bot chodí kolem sloupu 1 × 1 m a reaguje na polohu zombie, takže sloup drží mezi sebou a zombie (vzdálenost 2,2–2,9 m).
Paprsek zraku sloup protne vždy, blízký smysl (1,5 m) zeď taky blokuje. Zombie se tedy řídí jen hlukem kroků
(8 m, á 0,55 s), běží za hráčem stejným směrem kolem sloupu, a když bot stojí, dojde na poslední známé místo a hledá.
V základu chytala zombie za 2,5 s díky obrácení směru kolem překážky (`tune_circle_time`, „kroužení“) a výběru strany,
které spec v K4 / pravidle 15 a kap. 4 odstraňuje. Bez nich H1 nejde splnit laděním v mezích:

| přepis | H1 |
|---|---|
| výchozí (`tune_chase_accel` 8) | 0/20 |
| `tune_chase_accel` 11 | 0/20 |
| `tune_chase_accel` 13 | 0/20 (SEARCH jen 4×, jinak kroužení dokola) |
| `tune_chase_accel` 14 + `tune_noise_lead_factor` 0 | 0/20 |
| `tune_chase_accel` 14 + `tune_noise_lead_factor` 1 | 0/20 |

Žádné ladění se nepoužilo, výchozí hodnoty zůstaly. Rozhodnutí patří režisérovi (viz zpráva programátora).
