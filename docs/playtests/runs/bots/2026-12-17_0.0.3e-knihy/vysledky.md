# Boti: 2026-12-17_0.0.3e-knihy

Bot (tools/bot_runs.py), 20 opakování, semínka 1001…1020. Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md.

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| H1 | pillar_walk | 20 | 18/0/0/0/2 | 6.3 | - | 6 | 0 | 0 | 18 | 0/20 | ztráta zblízka 6 | chycen do 10 s ve 4/5 |
| S8 | gap_escape | 20 | 5/15/0/0/0 | 18.8 | - | 0 | 20 | 5 | 5 | 0/20 | - | únik (ESCAPED) ve 4/5 |
| S9 | corner_escape | 20 | 0/20/0/0/0 | - | - | 0 | 20 | 0 | 0 | 0/20 | - | únik (ESCAPED) ve 4/5 |
| O1 | fight_crowbar | 20 | 20/0/0/0/0 | 4.3 | 40/40 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | zásahy ≥ 50 %, min 3 rány |
| O1z | fight_crowbar_heavy | 20 | 20/0/0/0/0 | 4.2 | 37/40 (92 %) | 0 | 0 | 0 | 20 | 0/20 | - | KILLED 40–60 % (obrana 111) |
| V1z | two_zombies_fight_heavy | 20 | 20/0/0/0/0 | 2.6 | 20/20 (100 %) | 0 | 0 | 0 | 20 | 20/20 (5.3 m) | víc zombie 20 | CAUGHT ≥ 90 % (obrana 111) |

## Boj (sekce 12.8 obrany)

Reakce = nezabíjející zásahy se zapotácením, cukem nebo pádem (kolo 2B). Odhoz = medián `knockback_applied` zapotácejících zásahů (m). KILLED s výpadem = pokusy KILLED, kde zombie před zabitím začala výpad. Chycení max = nejvíc chycení v jednom pokusu (i po výsledku, do konce pokusu botem). Posun drženého = nejdál, kam se hráč po prvním chycení posunul (m, 12.5: ≤ 0,1).

| ID | scénář | reakce | odhoz m | KILLED s výpadem | chycení max | posun drženého m |
|---|---|---|---|---|---|---|
| H1 | pillar_walk | - | - | 0/0 | 1 | 0.00 |
| S8 | gap_escape | - | - | 0/0 | 1 | 0.00 |
| O1 | fight_crowbar | 40/40 (100 %) | 0.63 | 0/0 | 1 | - |
| O1z | fight_crowbar_heavy | 37/37 (100 %) | 0.63 | 0/0 | 1 | 0.00 |
| V1z | two_zombies_fight_heavy | 20/20 (100 %) | 0.63 | 0/0 | 1 | 0.00 |

## Zóny (obrana kolo 2B, pravidlo 73)

Zásahy podle zóny H / T / N (hlava, trup, nohy). Podraž. / sraž. = zásahy, které zombii podrazily (nohy) nebo srazily (hlava). Dorazení = zásahy hlavy ležící zombie. Útěk po kulhání = ESCAPED po zásahu, který zombii rozkulhal (z ESCAPED). Kopnutí = zásahy kopnutím (sekce 14). Útěk po podražení = ESCAPED po podražení (z ESCAPED, pravidlo 111).

| ID | scénář | zóny | kopnutí | podraž. / sraž. | dorazení | útěk po kulhání | útěk po podražení |
|---|---|---|---|---|---|---|---|
| O1 | fight_crowbar | H0 T40 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |
| O1z | fight_crowbar_heavy | H0 T37 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |
| V1z | two_zombies_fight_heavy | H0 T20 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |

## Výdrž (telo_a_utek.md, pravidlo 58)

Vyčerpán = pokusy s aspoň jedním vzorkem unaveného běhu (`tired_run`). Podíly = část vzorků hráčů v unaveném běhu a ve sprintu.

| ID | scénář | vyčerpán | unavený běh | sprint |
|---|---|---|---|---|
| S8 | gap_escape | 0/20 | 0 % | 11 % |
| S9 | corner_escape | 0/20 | 0 % | 14 % |

## Srovnání s cast1 (pravidla 79–85, 87, 88 + upřesnění 80 a 83 z 2026-12-17), výchozí hodnoty

| ID | cast1 (n=20) | teď (n=20) | cíl | splněno |
|---|---|---|---|---|
| H1 | 0 C, 20 T | **18 C, 2 T, medián 6,3 s** | chycen ≥ 18/20 | ano (na hraně) |
| S8 | útěk 15/20, 5 C (17,4 s) | útěk 15/20, 5 C (18,8 s) | beze změny | ano |
| S9 | útěk 20/20 | útěk 20/20 | beze změny | ano |
| O1 | 20 C (4,3 s), 40/40 | 20 C (4,3 s), 40/40 | beze změny | ano |
| O1z | 10 C / 10 K, H28 T7 N25, 25 kopnutí | 20 C, H0 T37 N0, 0 kopnutí | beze změny | **ne, ale ne kvůli těmto pravidlům** |
| V1z | 20 C (2,6 s), N20, 20 kopnutí | 20 C (2,6 s), T20, 0 kopnutí | beze změny | ano (výsledek), zóny viz O1z |

Výpady v záznamech: O1 20, O1z 20, V1z 40, S8 5, S9 0, H1 26 (cast1 H1 0: zombie teď hráče u sloupu vidí a dojde na výpad).
Kmitání CHASE ↔ SEARCH (pravidlo 88): 0 ve všech scénářích. Přelezení: plot v těchto scénářích nikdo nepotká.

**O1z / V1z (zóny a kopnutí):** změna vznikla už v kroku 1, commit `a1e5c18` (pravidla 65–67, buffer vstupu
a tabulka stav × vstup). O1z po 5 se semínky 1001–1005: `e55b02d` 2 C / 3 K, H8 T1 N6, 6 kopnutí → `a1e5c18`
5 C, H0 T7 N0, 0 kopnutí. Stejně na `23512cc` (konec kroku 1), `fe7f1f9` (79) i `011e65a` (80–82). Bot `heavy`
po tom commitu nekope ani nemíří do hlavy (pravděpodobně mu tabulka stav × vstup nebo buffer mění stisk útoku
a kopnutí); pravidla 79–88 na tom nic nemění. Rozbor a oprava bota nebo pravidla 65–67 patří mimo tento krok.

**H1:** bez upřesnění 0/5 (zombie po zahlédnutí za rohem vyletěla ven se zrychlením 8 a obrácení kroužení
bot zrcadlil). Ladění v mezích bez upřesnění nepomohlo (po 5: `tune_close_range` 4 + `tune_close_accel` 40,
`tune_loop_radius` 2, `tune_chase_accel` 14, vše najednou = vždy 0/5). S upřesněním: práh rohu cesty 0,15 m 0/5,
0,05 m 4/5; výjimka kroužení jen se zrakem 18/20, bez zraku 18/20 (zvolena), bez výjimky 0/5.
