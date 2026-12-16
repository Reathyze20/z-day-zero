# Boti: 2026-12-16_1700_boj-po

Bot (tools/bot_runs.py), 20 opakování, semínka 1001…1020. Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md. Sestavení exp/boj 26259d4 (obrana sekce 12 P1 + P2, BUG-23, BUG-24, BUG-25).

## Před a po proti kritériím 12.8

Před = `docs/playtests/runs/bots/2026-12-16_boj-baseline/` (aa20aed, po `zombie_honicka`, před sekcí 12), varianty O1e, O2e, O4h = `.../2026-12-16_boj-baseline/varianty/` (3d919a9: jen 12.1 a 12.2, bez připraveného úderu a držení). Obojí 20 opakování, stejná semínka.

| # | kritérium | cíl | před | po | splněno |
|---|---|---|---|---|---|
| 1 | reakce na nezabíjející zásah, O1 / O2 / O3 | 100 % | 50 % / 50 % / 100 % | 100 % / 100 % / 100 % | ano |
| 2 | medián odhozu O1 | ≥ 0,55 m | 0,48 | 0,63 | ano |
| 2 | medián odhozu O2 | ≤ 0,35 m | 0,01 | 0,31 | ano |
| 3 | poměr zásahů O1e / O2e | ≥ 60 % | 100 % / 100 % | 100 % / 100 % | ano (bot to nerozliší, viz pozn. 1) |
| 4 | KILLED v O1 | nejvýš +15 pb | 0/20 | 0/20 (+0 pb) | ano |
| 4 | zabití v O1 s výpadem | ≥ 30 % | – (0 zabití) | – (0 zabití) | neměřitelné, viz pozn. 2 |
| 4 | V1 CAUGHT | ≥ 90 % | 20/20 | 20/20 | ano |
| 4 | O4 nikdy KILLED | 0 | 0/20 | 0/20 | ano |
| 5 | O4h chycení na pokus | 1 | 3–5 (max 5) | 1 (20/20 chycen, max 1, posun drženého 0,00 m) | ano |
| 5 | O1–O5 nejvíc chycení v pokusu | 1 | 1 | 1 | ano |

Další měření tohoto kola:

| scénář | co | před | po |
|---|---|---|---|
| S4g (BUG-23) | hledání po chycení: hledání / nalezen / konec do WANDER | 30 / 18 / 3 (10 opak., d59a9e5 bez opravy) | 132 / 121 / 0 (20 opak.) |
| O7 (BUG-25) | první zásah nic netušící zombie (× 2) | 0/8 pokusů (bot pouštěl Ctrl) | 5/19 pokusů (26 %, cíl ≥ 1/4); KILLED 5/20, vždy až druhou ranou (94,4 + 47,2), 5/5 s výpadem |
| P1 / P2 | vzdálenost odhalení (plížení / chůze) | 1,4 m / 3,4 m | 1,4 m / 3,4 m (P1 ≤ 2 m, P2 dřív než P1) |
| V1 | nejvíc chycení v pokusu | 2 | 1 (chycení ukončí pokus, druhá zombie nechytí) |
| O1 / O2 / O3 / O4 / O5 / V1 | medián do chycení s | 3,5 / 2,5 / 4,1 / 3,1 / 6,0 / 3,3 | 3,5 / 2,5 / 4,0 / 3,1 / 5,9 / 2,5 |

Poznámky:
1. Bot klikne podle `click_dist` a v O1e a O2e trefil 100 % už před připraveným úderem (12.3), takže kritérium 3 bot neodliší. Jestli brzké kliknutí trefí u člověka (playtest 3: 43 %), musí říct režisér.
2. V O1 bot dá dvě rány a je chycen, zabití nenastane před ani po. Náhradní údaj: v O7 začala zombie výpad před zabitím v 5/5 zabití.
3. Sloupec SEARCH v hlavní tabulce končí výsledkem pokusu; u S4g (výsledek = první chycení) proto ukazuje 0. Čísla S4g v tabulce výše jsou do konce pokusu botem.
4. S3: 17/20 pokusů chycen v honičce za 3,0 s, 3/20 nalezen hledáním (15 %, cíl ≤ 10 %). Na aa20aed (před tímto kolem) dává S3 se stejnými semínky totožné časy (ověřeno 5 opakováními), není to regrese tohoto kola.

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| S3 | hide_quiet | 20 | 20/0/0/0/0 | 3.0 | - | 0 | 3 | 3 | 20 | 0/20 | - | najde ≤ 10 % (cíl 0) |
| S4 | stand_open | 20 | 20/0/0/0/0 | 5.7 | - | 0 | 0 | 0 | 20 | 0/20 | - | najde ≥ 80 % |
| S4g | stand_after_grab | 20 | 20/0/0/0/0 | 1.1 | - | 0 | 0 | 0 | 20 | 0/20 | - | najde ≥ 80 % (BUG-23: 76 %) |
| P1 | sneak_behind | 20 | 20/0/0/0/0 | 3.8 | - | 0 | 13 | 13 | 20 | 20/20 (1.4 m) | - | odhalí nejdál na 2 m (BUG-25) |
| P2 | walk_behind | 20 | 20/0/0/0/0 | 1.6 | - | 0 | 1 | 1 | 20 | 20/20 (3.4 m) | - | odhalí dřív než plížení |
| O1 | fight_crowbar | 20 | 20/0/0/0/0 | 3.5 | 40/40 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | zásahy ≥ 50 %, min 3 rány |
| O2 | fight_knife | 20 | 20/0/0/0/0 | 2.5 | 40/40 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | zásahy ≥ 50 %, min 3 rány |
| O3 | fight_chair | 20 | 20/0/0/0/0 | 4.0 | 40/40 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | rozbije se, slabá |
| O4 | fight_bare | 20 | 20/0/0/0/0 | 3.1 | 40/40 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | nezabije |
| O5 | hit_and_run | 20 | 20/0/0/0/0 | 5.9 | 20/20 (100 %) | 20 | 0 | 0 | 20 | 0/20 | ztráta zblízka 20 | aspoň někdy uspěje |
| O1e | fight_crowbar_early | 20 | 20/0/0/0/0 | 3.7 | 40/40 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | zásahy ≥ 60 % (playtest 3: 43 %) |
| O2e | fight_knife_early | 20 | 20/0/0/0/0 | 2.6 | 40/40 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | zásahy ≥ 60 % (playtest 3: 43 %) |
| O4h | fight_bare_hold | 20 | 20/0/0/0/0 | 3.1 | 40/40 (100 %) | 0 | 0 | 0 | 20 | 0/20 | - | 1 chycení na pokus, hráč se nehýbe |
| O7 | sneak_kill | 20 | 15/0/5/0/0 | 9.1 | 38/39 (97 %) | 0 | 6 | 6 | 15 | 20/20 (1.8 m) | - | ×2 aspoň v 1/4 pokusů, nezabije jednou ranou |
| V1 | two_zombies_fight | 20 | 20/0/0/0/0 | 2.5 | 20/24 (83 %) | 0 | 0 | 0 | 20 | 20/20 (5.5 m) | víc zombie 8 | téměř vždy chycen |

## Boj (sekce 12.8 obrany)

Reakce = nezabíjející zásahy se zapotácením nebo cukem. Odhoz = medián `knockback_applied` zapotácejících zásahů (m). KILLED s výpadem = pokusy KILLED, kde zombie před zabitím začala výpad. Chycení max = nejvíc chycení v jednom pokusu (i po výsledku, do konce pokusu botem). Posun drženého = nejdál, kam se hráč po prvním chycení posunul (m, 12.5: ≤ 0,1).

| ID | scénář | reakce | odhoz m | KILLED s výpadem | chycení max | posun drženého m |
|---|---|---|---|---|---|---|
| S3 | hide_quiet | - | - | 0/0 | 1 | 0.00 |
| S4 | stand_open | - | - | 0/0 | 1 | 0.00 |
| S4g | stand_after_grab | - | - | 0/0 | 6 | 0.00 |
| P1 | sneak_behind | - | - | 0/0 | 1 | 0.00 |
| P2 | walk_behind | - | - | 0/0 | 1 | 0.00 |
| O1 | fight_crowbar | 40/40 (100 %) | 0.63 | 0/0 | 1 | 0.00 |
| O2 | fight_knife | 40/40 (100 %) | 0.31 | 0/0 | 1 | 0.00 |
| O3 | fight_chair | 40/40 (100 %) | 0.53 | 0/0 | 1 | - |
| O4 | fight_bare | 40/40 (100 %) | 1.20 | 0/0 | 1 | 0.00 |
| O5 | hit_and_run | 20/20 (100 %) | 0.63 | 0/0 | 1 | 0.00 |
| O1e | fight_crowbar_early | 40/40 (100 %) | 0.63 | 0/0 | 1 | 0.00 |
| O2e | fight_knife_early | 40/40 (100 %) | 0.31 | 0/0 | 1 | 0.00 |
| O4h | fight_bare_hold | 40/40 (100 %) | 1.20 | 0/0 | 1 | 0.00 |
| O7 | sneak_kill | 33/33 (100 %) | 0.63 | 5/5 | 1 | 0.00 |
| V1 | two_zombies_fight | 20/20 (100 %) | 0.63 | 0/0 | 1 | 0.00 |
