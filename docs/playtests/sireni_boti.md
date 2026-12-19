# Boti plochy šíření (G5)

Rychlost šíření 2,0, seedy 1, 2, 4, 5, 6

Kolo 2 (2026-12-18): seedy vybrané podle různého pořadí pádu zón (`--seeds distinct`). B1, B2 a B3 jsou z běhu po commitu f8f08b0, B4 z běhu po opravě, že odcházející přebytek fronty nezabírá kvótu zóny. Hodnota -1 znamená, že událost nenastala.

| Bot | Seed | Přežil | Chycení | Předzvěst s | Zvuk→průchod s | Hlava / člen nejblíž m | Uzlů fronty ve 40 m | Členů v dosahu hluku | Odlákáno | Přidáno hlukem | Uzlů max | Kruh chaos / padlá (f) | Model s |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| B1 | 1 | ano | 0 | 59.0 | 105.0 | 17 / 37 | 6 | -1 | 0 | 0 | 12 | 2.0 / 2.0 (1.23) | 501.0 |
| B1 | 2 | ano | 0 | 42.0 | 88.0 | 17 / 14 | 7 | -1 | 0 | 0 | 13 | 2.4 / 2.9 (1.23) | 484.0 |
| B1 | 4 | ano | 0 | 59.0 | 105.0 | 17 / 37 | 6 | -1 | 0 | 0 | 12 | 2.0 / 2.0 (1.23) | 501.0 |
| B1 | 5 | ano | 0 | 63.0 | 93.0 | 19 / 17 | 5 | -1 | 0 | 0 | 12 | 2.0 / 2.0 (1.23) | 489.0 |
| B1 | 6 | ano | 0 | 42.0 | 88.0 | 17 / 14 | 7 | -1 | 0 | 0 | 13 | 2.7 / 2.7 (1.23) | 484.0 |
| B2 | 1 | ano | 0 | 59.0 | 106.0 | 16 / 12 | 6 | 6 | 6 | 0 | 12 | 2.0 / 2.7 (1.23) | 502.0 |
| B2 | 2 | ano | 0 | 40.0 | 87.0 | 16 / 15 | 7 | 7 | 8 | 1 | 17 | 2.7 / 2.0 (1.23) | 483.0 |
| B2 | 4 | ano | 0 | 59.0 | 106.0 | 16 / 38 | 6 | 6 | 6 | 0 | 12 | 2.0 / 2.7 (1.23) | 502.0 |
| B2 | 5 | ano | 0 | 61.0 | 94.0 | 18 / 16 | 5 | 5 | 7 | 2 | 12 | 2.0 / 2.1 (1.23) | 490.0 |
| B2 | 6 | ano | 0 | 40.0 | 87.0 | 16 / 15 | 8 | 8 | 9 | 1 | 17 | 2.3 / 3.0 (1.23) | 483.0 |
| B3 | 1 | ne | 3 | 10.0 | 58.0 | 0 / – | 0 | -1 | 0 | 0 | 3 | 2.8 / 2.0 (0.93) | 454.0 |
| B3 | 2 | ne | 2 | 24.0 | 85.0 | 0 / – | 0 | -1 | 0 | 0 | 3 | 3.0 / 3.0 (1.23) | 481.0 |
| B3 | 4 | ne | 2 | 56.0 | 117.0 | 0 / – | 0 | -1 | 0 | 0 | 3 | 2.8 / 3.0 (1.23) | 513.0 |
| B3 | 5 | ne | 2 | 45.0 | 105.0 | 0 / 1 | 8 | -1 | 0 | 0 | 14 | 2.8 / 4.0 (1.23) | 501.0 |
| B3 | 6 | ne | 2 | 3.0 | 51.0 | 0 / 1 | 0 | -1 | 0 | 1 | 4 | 2.9 / 0.7 (1.08) | 447.0 |
| B4 | 1 | ano | 0 | 56.0 | 117.0 | 0 / 46 | 0 | -1 | 0 | 0 | 4 | 2.8 / 3.0 (1.23) | 608.0 |
| B4 | 2 | ne | 2 | 24.0 | 85.0 | 0 / 24 | 0 | -1 | 0 | 0 | 13 | 3.0 / 3.2 (1.23) | 576.0 |
| B4 | 4 | ne | 2 | 56.0 | 117.0 | 0 / 16 | 0 | -1 | 0 | 0 | 10 | 2.0 / 2.1 (1.23) | 608.0 |
| B4 | 5 | ne | 2 | 45.0 | 105.0 | 0 / 1 | 9 | -1 | 0 | 0 | 12 | 1.0 / 1.5 (1.23) | 596.0 |
| B4 | 6 | ano | 0 | 24.0 | 85.0 | 0 / – | 0 | -1 | 0 | 0 | 5 | 3.4 / 3.5 (1.23) | 576.0 |

## Kritéria
- B1 průchod (hlava ≤ 30 m a člen ≤ 20 m) 3 z 5 (cíl všechny): NE.
- B1 přežil 5 z 5 (cíl aspoň 4 z 5).
- Předzvěst nejméně 40.0 s (cíl aspoň 20 s): ok.
- Zvuk→průchod (B1, B2) nejvýš 106.0 s (cíl nejvýš 180 s): ok.
- B2 odlákáno po seedech [6, 8, 6, 7, 9], platných běhů 1 (≥ 8 členů fronty v dosahu hluku; cíl aspoň 3 ve 4 z 5): NE.
- B4 průměr rezidentů v kruhu 50 m v cíl × f ± 1 (chaos i padlá) 0 z 5 (cíl 4 z 5): NE.
- B3 nejvíc uzlů 14, 99. percentil fyzikálního snímku None ms (headless, bez vykreslení; FPS se headless změřit nedá).
