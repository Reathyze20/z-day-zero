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
