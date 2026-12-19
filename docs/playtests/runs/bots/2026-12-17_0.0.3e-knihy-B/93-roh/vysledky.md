# Boti: 93-roh

Bot (tools/bot_runs.py), 20 opakování, semínka 1001…1020. Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md.

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| H1 | pillar_walk | 20 | 18/0/0/0/2 | 6.3 | - | 6 | 0 | 0 | 18 | 0/20 | ztráta zblízka 6 | chycen do 10 s ve 4/5 |
| H7 | house_corner | 20 | 20/0/0/0/0 | 3.8 | - | 20 | 0 | 0 | 20 | 0/20 | ztráta zblízka 20 | přeběhnutí v rohu ano, návrat k rohu 0 |

## Boj (sekce 12.8 obrany)

Reakce = nezabíjející zásahy se zapotácením, cukem nebo pádem (kolo 2B). Odhoz = medián `knockback_applied` zapotácejících zásahů (m). KILLED s výpadem = pokusy KILLED, kde zombie před zabitím začala výpad. Chycení max = nejvíc chycení v jednom pokusu (i po výsledku, do konce pokusu botem). Posun drženého = nejdál, kam se hráč po prvním chycení posunul (m, 12.5: ≤ 0,1).

| ID | scénář | reakce | odhoz m | KILLED s výpadem | chycení max | posun drženého m |
|---|---|---|---|---|---|---|
| H1 | pillar_walk | - | - | 0/0 | 1 | 0.00 |
| H7 | house_corner | - | - | 0/0 | 1 | 0.00 |

## Cesta (pravidlo 93)

Návraty = kolikrát zombie znovu zamířila na roh cesty, který do 1 s předtím odškrtla (`wp_return`, cíl 0). Pokusy = v kolika pokusech aspoň jeden. Kmitání = nález CHASE ↔ SEARCH (musí zůstat 0).

| ID | scénář | návraty | pokusy s návratem | kmitání |
|---|---|---|---|---|
| H1 | pillar_walk | 0 | 0/20 | 0 |
| H7 | house_corner | 0 | 0/20 | 0 |

## Srovnání (pravidlo 93, 2026-12-17)

| H1 `pillar_walk` (20×) | C/T | medián s | ztráty zblízka | návraty k rohu | kmitání |
|---|---|---|---|---|---|
| před 93 (0.0.3e-knihy) | 18/2 | 6.3 | 6 | – | 0 |
| okruh 0,6 + přepočet 1,0 | 20/0 | 11.5 | 40 | 21 v 11/20 | 0 |
| okruh 0,6, bez přepočtu | 20/0 | 11.5 | 40 | 21 v 11/20 | 0 |
| okruh 0,35 + přepočet 1,0 (**výchozí**) | 18/2 | 6.3 | 6 | 0 | 0 |

Okruh 0,6 zkracuje roh sloupu tak, že tělo zombie (poloměr 0,35) drhne o roh (navmesh 0,5 m): úhlopříčka
od rohu sloupu k rohu cesty je 0,71 m a zkratka z 0,6 m ji zmenší asi na 0,13 m. Proto výchozí 0,35
a minutý roh řeší kritérium „za zombií“. Návraty v řádku 0,6 počítané ještě bez okraje `RETURN_MARGIN`.

H7 `house_corner`: 20/20 chycen (medián 3,8 s), přeběhnutí rohu domu 1,7–2,0 m (z poloh zombie), návrat 0.
Kontrola S8, S9, O1, V1z (složka `93-kontrola`): stejné jako před změnou (S8 5/15, S9 0/20, O1 20 C 40/40,
V1z 20 C).
