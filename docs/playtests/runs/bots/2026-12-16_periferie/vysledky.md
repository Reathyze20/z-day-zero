# Boti: periferní vidění (periferni_videni.md, sekce 6 a 9)

Bot (tools/bot_runs.py), 20 opakování, semínka 1001…1020, stejná v obou bězích. Sestavení exp/boj 25e677e
(periferie, signál pozornosti, P6a–P6l v řidiči bota). Tabulky jednotlivých běhů:

- `pred/` = regrese S3, S8, S9, H1–H4, P1 na snímku 70b484f (před periferií i signálem pozornosti).
- `pred_p6/` = P6a–P6l na 25e677e s `--tune tune_peripheral_range=0` (periferie vypnutá, A/B, sekce 4).
  P6 na 70b484f pustit nejde (řidič neuměl `hold`, `zombie_yaw`, `zombie_deaf`). Signál pozornosti
  v tomto běhu hraje (vypnout ho nejde), na zrak nemá vliv.
- `po/` = P6a–P6l + S3, S8, S9, H1–H4, P1 na 25e677e s výchozími `tune_*`.
- `vse_5x/` = celý katalog 5 opakování na 25e677e (kontrola, že žádný jiný scénář nespadl; S1 a S2
  0/5 ESCAPED jsou stejné jako v běhu 2026-12-16_15-42 před periferií).

## Kritéria sekce 6

| # | kritérium | cíl | před (periferie vypnutá) | po | splněno |
|---|---|---|---|---|---|
| 1 | P6b stání v pásmu: zahlédnutí / CHASE | 0 / 0 | 0/20 / 0/20 | 0/20 / 0/20 | ano |
| 1 | P6c otáčení na místě | 0 / 0 | 0/20 / 0/20 | 0/20 / 0/20 | ano |
| 1 | P6h chůze za zády (~165°) | 0 / 0 | 0/20 / 0/20 | 0/20 / 0/20 | ano |
| 1 | P6i chůze za autem v pásmu | 0 / 0 | 0/20 / 0/20 | 0/20 / 0/20 | ano |
| 1 | `glimpse` s paprskem přes zeď, všechny běhy | 0 | 0 | 0 (po i vse_5x) | ano |
| 2 | P6d chůze 5 m z boku: zahlédnutí | 5/5, 0,9–1,3 s | 0/20 | 20/20, medián 1,1 s (1,1–1,2) | ano |
| 2 | P6d CHASE od startu | do 2,2 s | 0/20 | 20/20, medián 1,5 s (1,5–1,6) | ano |
| 2 | P6f plížení 2,5 m z boku: zahlédnutí | 5/5, 0,9–1,3 s | 0/20 | 20/20, medián 1,2 s (1,1–1,3) | ano |
| 2 | P6f CHASE od startu | do 2,2 s | 0/20 | 20/20, medián 1,6 s (1,5–1,7) | ano |
| 2 | P6e chůze 8,5 m / P6g plížení 4 m | 0/5 | 0/20 / 0/20 | 0/20 / 0/20 | ano |
| 3 | P6j krok 0,6 s / stát 0,4 s | prozradí do 6 s, 5/5 | 0/20 | 20/20, medián 1,7 s (1,6–2,5) | ano |
| 3 | P6k krok 0,3 s / stát 0,7 s | nic do 10 s, 5/5 | 0/20 | 0/20 | ano |
| 4 | P6a střed: CHASE | do 0,5 s, 5/5 | 20/20, 0,3 s | 20/20, 0,3 s | ano |
| 4 | S3 / S8 / S9 ESCAPED | nezhorší o > 1/5 | 0/20 / 15/20 / 18/20 | 0/20 / 15/20 / 18/20 | ano (beze změny) |
| 4 | H1–H4 CAUGHT, medián s | v mezích | 20/20 (2,5 / 2,2 / 2,3 / 1,9) | 20/20 (2,5 / 2,2 / 2,3 / 1,9) | ano (beze změny) |
| 4 | P1 `sneak_behind` odhalen (vzdálenost) | neodhalení ≥ 3/5 jinak ladit | 20/20 (1,4 m) | 20/20 (1,4 m) | beze změny, viz pozn. 2 |
| 3F | `alert` u každého WANDER → INVESTIGATE (P6d, P6f, P6l) | 100 % | – (P6d, P6f bez INVESTIGATE), P6l 20/20 | 20/20, 20/20, 20/20 (P1 20/20) | ano, viz pozn. 3 |

Úhel a vzdálenost prvního zahlédnutí (medián): P6d 77°, 4,9 m; P6f 69°, 2,5 m; P6j 62°, 5,0 m.

## Otázka 1 (P6l, zombie slyší)

Chůze 5 m z boku: první je ve **20/20 hluk** kroku (`alert` zdroj `noise`), CHASE za 1,0 s (1,0–1,1),
zahlédnutí 0/20 (zombie už je v INVESTIGATE, periferie běží jen ve WANDER). Bez sluchu (P6d) je CHASE
za 1,5 s. U chůze v dosahu kroku tedy periferie nic nemění, rozhoduje sluch. Periferie přidává riziko
tam, kde sluch nedosáhne: plížení 2–3 m z boku (P6f) a chůze dál než dosah kroku do 7 m.

## Poznámky

1. **P6j prozradí dřív, než říká odhad ve specifikaci** (~5 s ze součtu +0,6 / −0,4 za cyklus): medián
   1,7 s, tedy už ve druhém kroku. Hráč po puštění kláves ještě dobrzďuje, rychlost nad
   `tune_peripheral_min_speed` 0,5 m/s trvá i kus „stání“, takže měřič klesá kratší dobu, než stojí.
   Kritérium (do 6 s) je splněné; P6k (0,3 / 0,7) i tak neprozradí nic. Kdyby režisér chtěl, aby krátké
   zastavení víc pomáhalo, je to `tune_peripheral_decay` nahoru (1,0 → 1,5–2) nebo
   `tune_peripheral_min_speed` nahoru (0,5 → 0,8). Bez verdiktu z hraní neměním.
2. **P1 `sneak_behind`**: odhalení zůstává 20/20 na 1,4 m jako před změnou, vždy hlukem kroku
   (první signál `noise` 20/20), žádné zahlédnutí. Pokles neodhalení pod 3/5, kvůli kterému by se
   podle kritéria 4 ladil `tune_peripheral_half_angle` / `tune_peripheral_sneak_range`, periferie
   nezpůsobila (P1 bylo 0/20 neodhalení už před ní, BUG-25: cíl je „odhalen nejdál na 2 m“).
3. **Pořadí `alert` a `glimpse`**: zahlédnutí a signál přijdou ve stejném fyzikálním snímku (měřič
   se naplní → přechod do INVESTIGATE → signál). V záznamu je `glimpse` o řádek dřív se stejným časem.
   Hráč vidí a slyší signál dřív, než se zombie pohne (zaražení 0,2 s, pak ohlédnutí), CHASE ho
   nikdy nepředběhne.
