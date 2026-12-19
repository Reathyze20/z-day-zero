# Výkon šíření: 30 zombií, město vs. plocha (BUG-37), 2026-12-17

Okenní běh `game/tests/spread_perf.gd`, 60 s po 5 s zahřátí, výhradní Godot se zámkem (0 jiných běhů).
Režisér po měření ohlásil náročnou hru (Path of Exile 2); čísla jsou z doby těsně předtím, přesto je ber
s rezervou (**možná měřeno při zátěži**). Fyzikální krok = `TIME_PHYSICS_PROCESS` (AI zombií + fyzika).

| Scéna | Zombie | Průměr FPS | 1% low FPS* | Fyz. krok průměr | Fyz. krok p99 |
|---|---|---|---|---|---|
| město CZ-7K3QX | 30 | 60,0 | 58,9 | 10,97 ms | 38,19 ms |
| město CZ-7K3QX | 0 | 60,0 | 59,8 | 0,75 ms | 1,14 ms |
| plocha šíření | 30 | 60,0 | 60,0 | 4,13 ms | 10,61 ms |

\* 1% low bylo počítané z `delta`, které je při vsync vyhlazené a špičky skrývá; skript teď měří skutečný čas
snímku (`Time.get_ticks_usec`). Přeměřit.

## Dočasné měření skriptu zombie (instrumentace, necommitnutá)

| Scéna | `_physics_process` zombií na snímek | `_begin_leg` (volání, průměr) | Smysly na snímek |
|---|---|---|---|
| město | 3,67 ms | 77×, 6,8 ms | 0,20 ms |
| plocha | 1,99 ms | 62×, 1,3 ms | 0,19 ms |

Závěr: na městě se BUG-37 potvrdil a je horší (p99 38 ms). Jeden úsek bloudění stojí průměrně 6,8 ms, protože
se ptá `map_get_path` na každé POI zóny (~0,7 ms za dotaz na navmeshi města). Když několik zombií plánuje ve stejném
snímku, vzniká špička. Oprava: fronta cest `tune_paths_per_frame` (výchozí 4 dotazy na snímek pro všechny zombie,
úsek se dopočítá v dalších snímcích). Průměr ~10 ms nad základem tvoří ze 2/3 fyzika těl a z 1/3 skript zombií,
cíl „AI ≤ 3 ms“ na městě zatím nesplňujeme ani bez špiček (3,67 ms včetně `move_and_slide`).

## Po opravě (fronta cest, 4 dotazy na snímek), výhradní měření po dohrání režiséra

Skutečný čas snímku (`Time.get_ticks_usec`), proto 1% low nejde srovnat s tabulkou výše.

| Scéna | Zombie | Průměr FPS | 1% low FPS | Fyz. krok průměr | Fyz. krok p99 |
|---|---|---|---|---|---|
| město CZ-7K3QX | 30 | 60,0 | 42,6 | 9,04 ms | 16,18 ms |
| město CZ-7K3QX | 0 | 60,0 | 47,0 | 0,68 ms | 1,01 ms |
| plocha šíření | 30 | 60,0 | 48,5 | 3,49 ms | 7,45 ms |

- Špičky jsou pryč: p99 fyzikálního kroku na městě kleslo z 38 na 16 ms, na ploše z 10,6 na 7,5 ms.
- Průměrný snímek drží 60 FPS. 1% low < 50 má i prázdné město (47,0), takže ho nezpůsobuje AI, ale
  vykreslování nebo časování snímků (vsync). Dřívější „1% low ≥ 50“ bylo zkreslené vyhlazeným `delta`.
- Cíl G5 „AI ≤ 3 ms“ na městě nesplněn: 30 zombií přidá k fyzikálnímu kroku ~8,4 ms
  (skript zombií ~3,7 ms včetně `move_and_slide`, zbytek fyzika těl ve městě). Na ploše ~2,8 ms nad základem
  (základ plochy neměřen, odhad z města).

## Body hledání a honička se živým hráčem (BUG-37), výhradní měření 2026-12-17 večer

Metodika: zámek `godot_exclusive.lock`, 0 jiných běhů Godotu, okenní běh `spread_perf.gd -- --scene=city
--vsync=off --walk --immortal --seed=N`, 30 zombií 12–24 m kolem hráče, hráč chodí po navmeshi, 60 s po 5 s
zahřátí. `--immortal` ukončí každou rvačku vyproštěním (zombie odskočí a honí dál). Časy jsou průměry úseků
`PerfProbe` (ms za fyzikální krok = ms na snímek × FPS / 60), ne `TIME_PHYSICS_PROCESS` (nejhorší krok
za sekundu). Fyzika je nedeterministická, takže stejný seed nedá stejnou honičku; proto počet rvaček.

| Běh | Rvaček | FPS | Skripty fyziky / krok | Zombie / krok | Body hledání / volání (max) | Cesta honičky / krok |
|---|---|---|---|---|---|---|
| před, seed 1 | 8 | 542 | 4,29 ms | 3,4 ms | 8,23 ms (9,80) | 0,2 ms |
| před, seed 2 | 75 | 525 | 6,40 ms | 4,9 ms | 6,60 ms (8,73) | 1,8 ms |
| před, seed 3 | 27 | 519 | 5,15 ms | 4,1 ms | 6,36 ms (8,52) | 0,8 ms |
| po, seed 1 | 110 | 435 | 7,74 ms | 6,3 ms | 0,84 ms (2,27) | 2,5 ms |
| po, seed 2 | 94 | 488 | 6,83 ms | 5,3 ms | 0,76 ms (3,11) | 2,0 ms |
| po, seed 3 | 88 | 473 | 7,05 ms | 5,5 ms | 0,89 ms (2,84) | 2,1 ms |

- Výběr bodů hledání zlevnil ~8× a jeho špička klesla z ~9 na ≤ 3 ms (kandidáti bez `map_get_closest_point`,
  262 µs na navmeshi města, cesty rozložené do 0,1 s).
- Cíl AI ≤ 3 ms za krok v honičce zblízka nesplněn: zombie 5,3–6,3 ms. Polovinu nese přepočet cesty honičky
  (`map_get_path` ~0,44 ms pokaždé, když se předpověď hráče posune o > 1 cm). Oprava mění chování honičky,
  návrh je v `docs/bugs.md` (BUG-37), potřebuje návrháře.
- Snímek: p99 8–11 ms, nejhorší 15–28 ms, 0 snímků nad 33,4 ms ve všech šesti bězích.

## Přepočet cesty honičky (BUG-37, kolo 2), výhradní měření 2026-12-18

Stejná metodika jako výše (zámek, 0 jiných Godotů, okno, `--scene=city --vsync=off --walk --immortal --seed=N`,
60 s po 5 s zahřátí). Před = `zombie.gd` z commitu c9e57a3 (cesta honičky při posunu předpovědi o > 1 cm),
po = přepočet až po posunu cíle o > 1 m nebo po 0,1 s (`HuntLogic.chase_repath_due`). Čísla za fyzikální krok.

| Běh | Rvaček | FPS | 1% low | Snímek p99 (max) | Skripty fyziky | Zombie | Mozek zombie | Cesta honičky |
|---|---|---|---|---|---|---|---|---|
| před, seed 1 | 49 | 466 | 78,7 | 11,7 ms (21,3) | 5,57 ms | 4,41 ms | 2,79 ms | 1,22 ms |
| před, seed 2 | 22 | 498 | 81,9 | 11,1 ms (37,7) | 5,00 ms | 3,93 ms | 2,05 ms | 0,66 ms |
| před, seed 3 | 93 | 468 | 85,4 | 10,9 ms (15,5) | 7,19 ms | 5,67 ms | 4,21 ms | 2,10 ms |
| po, seed 1 | 90 | 576 | 111 | 8,1 ms (12,9) | 5,31 ms | 3,77 ms | 2,36 ms | 0,37 ms |
| po, seed 2 | 12 | 564 | 121 | 7,2 ms (30,2) | 3,84 ms | 2,97 ms | 1,22 ms | 0,08 ms |
| po, seed 3 | 49 | 592 | 114 | 7,9 ms (15,4) | 4,25 ms | 3,04 ms | 1,53 ms | 0,22 ms |

- Cesta honičky zlevnila 3–8× (dotaz `map_get_path` stojí dál ~0,44 ms, je jich méně), i při stejném nebo vyšším
  počtu rvaček (seed 1: 49 → 90).
- Zombie za krok 3,9–5,7 → 3,0–3,8 ms. Cíl AI ≤ 3 ms je splněn jen v 1 ze 3 běhů, zbytek nese mozek zombie
  (`z_brain`, nejhorší volání až 11 ms, nevysvětleno). Otevřené v BUG-37.
- Snímek p99 kleslo z 11 na 7–8 ms, 1% low FPS z ~80 na 111–121.
