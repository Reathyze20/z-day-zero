# Boti: bot-kop

Bot (tools/bot_runs.py), 20 opakování, semínka 1001…1020. Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md.

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| O1 | fight_crowbar | 20 | 20/0/0/0/0 | 4.3 | 40/40 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | zásahy ≥ 50 %, min 3 rány |
| O1z | fight_crowbar_heavy | 20 | 2/0/18/0/0 | 5.9 | 58/62 (94 %) | 0 | 0 | 0 | 2 | 0/20 | - | KILLED 40–60 % (obrana 111) |
| K1 | kick_and_run | 20 | 2/18/0/0/0 | 2.7 | 18/20 (90 %) | 18 | 18 | 0 | 2 | 0/20 | ztráta zblízka 18 | KILLED 0 %, ESCAPED po podražení ≥ 1/4 (obrana 111) |
| V1z | two_zombies_fight_heavy | 20 | 20/0/0/0/0 | 2.5 | 0/20 (0 %) | 0 | 0 | 0 | 20 | 20/20 (5.3 m) | víc zombie 20 | CAUGHT ≥ 90 % (obrana 111) |

## Boj (sekce 12.8 obrany)

Reakce = nezabíjející zásahy se zapotácením, cukem nebo pádem (kolo 2B). Odhoz = medián `knockback_applied` zapotácejících zásahů (m). KILLED s výpadem = pokusy KILLED, kde zombie před zabitím začala výpad. Chycení max = nejvíc chycení v jednom pokusu (i po výsledku, do konce pokusu botem). Posun drženého = nejdál, kam se hráč po prvním chycení posunul (m, 12.5: ≤ 0,1).

| ID | scénář | reakce | odhoz m | KILLED s výpadem | chycení max | posun drženého m |
|---|---|---|---|---|---|---|
| O1 | fight_crowbar | 40/40 (100 %) | 0.63 | 0/0 | 1 | - |
| O1z | fight_crowbar_heavy | 20/40 (50 %) | - | 18/18 | 1 | 0.00 |
| K1 | kick_and_run | 18/18 (100 %) | - | 0/0 | 1 | - |
| V1z | two_zombies_fight_heavy | - | - | 0/0 | 1 | - |

## Zóny (obrana kolo 2B, pravidlo 73)

Zásahy podle zóny H / T / N (hlava, trup, nohy). Podraž. / sraž. = zásahy, které zombii podrazily (nohy) nebo srazily (hlava). Dorazení = zásahy hlavy ležící zombie. Útěk po kulhání = ESCAPED po zásahu, který zombii rozkulhal (z ESCAPED). Kopnutí = zásahy kopnutím (sekce 14). Útěk po podražení = ESCAPED po podražení (z ESCAPED, pravidlo 111).

| ID | scénář | zóny | kopnutí | podraž. / sraž. | dorazení | útěk po kulhání | útěk po podražení |
|---|---|---|---|---|---|---|---|
| O1 | fight_crowbar | H0 T40 N0 | 0 | 0 / 0 | 0 | 0/0 | 0/0 |
| O1z | fight_crowbar_heavy | H58 T0 N0 | 0 | 0 / 20 | 38 | 0/0 | 0/0 |
| K1 | kick_and_run | H0 T0 N18 | 18 | 18 / 0 | 0 | 18/18 | 18/18 |

## Výdrž (telo_a_utek.md, pravidlo 58)

Vyčerpán = pokusy s aspoň jedním vzorkem unaveného běhu (`tired_run`). Podíly = část vzorků hráčů v unaveném běhu a ve sprintu.

| ID | scénář | vyčerpán | unavený běh | sprint |
|---|---|---|---|---|
| K1 | kick_and_run | 0/20 | 0 % | 11 % |

## Rozbor O1z / V1z: proč zmizely kopy (2026-12-17, programátor)

**Hypotéza:** bot „heavy“ kope z drženého nápřahu; od `a1e5c18` (pravidla 66, 67) hra takový kop zahodí.
**Důkaz:** záznamy hlavního běhu (`../`) mají v každém pokusu `presses.dropped`: O1z `{"kick": 2}` ve 20/20,
V1z `{"kick": 1}` ve 20/20. Tabulka 67 dává RMB během nápřahu „O“, nápřah drží zámek neurčitě dlouho
(`Melee.lock_left` = INF > `tune_input_buffer`), takže pravidlo 66 kop zahodí s gestem „nejde“.
Bot pak pustil nápřah (`drop_attack`) a udeřil do trupu (H0 T37). Kopnutí ve hře funguje (K1 18 kopnutí).
**Závěr:** hra dělá, co říká schválená tabulka 67; chyba je v botovi (spoléhal na kop z nápřahu z doby
před 67). Oprava bota: z nápřahu nekope, o kopu rozhodne před nápřahem (`BotPlan.kick_first`: zombie
dojde na dosah kopnutí dřív, než se nápřah nabije).

| ID | cast1 | po 66/67, starý bot | opravený bot | cíl |
|---|---|---|---|---|
| O1z | 10 C / 10 K, H28 T7 N25, 25 kopnutí, 28 dorazení | 20 C, H0 T37, 0 kopnutí, 40 zahozených kopů | **2 C / 18 K**, H58, 0 kopnutí, 20 sražení, 38 dorazení, 0 zahozených | KILLED 40–60 % → **ne (90 %)** |
| V1z | 20 C, N20, 20 kopnutí | 20 C, T20, 20 zahozených | 20 C, 0 zásahů, 0 zahozených | CAUGHT ≥ 90 % → ano |
| O1 | 20 C, 40/40 | 20 C, 40/40 | 20 C, 40/40 | beze změny → ano |
| K1 | – | – | 2 C / 18 E, 18 kopnutí, útěk po podražení 18/18 | KILLED 0 %, útěk ≥ 1/4 → ano |

Kopy se na úroveň cast1 vrátit nedají bez změny pravidla: cast1 kopal z drženého nápřahu, když zombie
ve výpadu (6 m/s) doběhla dřív, než se nápřah nabil. Bot začíná nápřah ~7,6 m před zombií (AIM_START_LEAD
1 s), nápřah (~0,6 s) se stihne nabít, takže racionální volba je rána do hlavy, ne kop. O1z proto zabíjí
90 % místo 40–60 %. Rozhodnutí pro designéra a režiséra: má RMB během nápřahu nápřah zrušit a kopnout
(tabulka 67 „P (zruší nápřah)“ jako E), nebo zůstává „O“ a cíl O1z se přeladí?
