# Boti plochy šíření (G5)

Rychlost šíření 2,0, seedy 1, 2, 3, 4, 5

| Bot | Seed | Přežil | Chycení | Předzvěst s | Zvuk→průchod s | Odlákáno | Přidáno hlukem | Uzlů max |
|---|---|---|---|---|---|---|---|---|
| B1 | 1 | ano | 0 | 30.0 | 97.0 | 0 | 0 | 17 |
| B1 | 2 | ano | 0 | 30.0 | 74.0 | 0 | 0 | 18 |
| B1 | 3 | ano | 0 | 30.0 | 97.0 | 0 | 0 | 16 |
| B1 | 4 | ano | 0 | 30.0 | 77.0 | 0 | 0 | 16 |
| B1 | 5 | ano | 0 | 30.0 | 81.0 | 0 | 0 | 14 |
| B2 | 1 | ne | 61 | 30.0 | 92.0 | 0 | 0 | 2 |
| B2 | 2 | ne | 22 | 30.0 | 60.0 | 2 | 2 | 12 |
| B2 | 3 | ne | 53 | 30.0 | 92.0 | 1 | 1 | 3 |
| B2 | 4 | ne | 58 | 30.0 | 87.0 | 0 | 0 | 11 |
| B2 | 5 | ne | 46 | 30.0 | 76.0 | 5 | 0 | 17 |
| B3 | 1 | ne | 77 | -1.0 | 177.0 | 0 | 6 | 8 |
| B3 | 2 | ne | 206 | -1.0 | -1.0 | 0 | 3 | 3 |
| B3 | 3 | ne | 70 | -1.0 | 177.0 | 0 | 1 | 6 |
| B3 | 4 | ne | 67 | -1.0 | 201.0 | 0 | 5 | 3 |
| B3 | 5 | ne | 132 | 30.0 | 65.0 | 0 | 2 | 17 |
| B4 | 1 | ne | 46 | 30.0 | 92.0 | 0 | 0 | 3 |
| B4 | 2 | ne | 24 | 30.0 | 60.0 | 0 | 0 | 11 |
| B4 | 3 | ne | 58 | 30.0 | 92.0 | 0 | 0 | 2 |
| B4 | 4 | ne | 57 | 30.0 | 87.0 | 0 | 0 | 11 |
| B4 | 5 | ne | 37 | 30.0 | 76.0 | 0 | 0 | 17 |

## Kritéria
- B1 přežil 5 z 5 (cíl aspoň 4 z 5).
- Předzvěst nejméně 30.0 s (cíl aspoň 20 s): ok.
- Zvuk→průchod (B1, B2) nejvýš 97.0 s (cíl nejvýš 180 s): ok.
- B2 odlákáno po seedech [0, 2, 1, 0, 5] (cíl aspoň 3): ok.
- B3 nejvíc uzlů 17, 99. percentil fyzikálního snímku None ms (headless, bez vykreslení; FPS se headless změřit nedá).

## Výkon (okenní běh `spread_perf.gd`, 30 zombií, 60 s)
- 1% low FPS 53,4 (cíl ≥ 50), průměr 59,9 FPS (vsync).
- Fyzikální krok průměr 4,65 ms, p99 81 ms; čas samotné AI není izolován (cíl ≤ 3 ms neprokázán).
