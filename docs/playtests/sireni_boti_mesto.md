# Boti šíření ve městě CZ-7K3QX (G5, pilot)

Rychlost šíření 2,0, seedy 1, 2, 3, 4, 5

Kolo 2 (2026-12-18): seedy vybrané podle různého pořadí pádu zón (`--seeds distinct`), ve městě existují jen 2 průběhy (seedy 1 = 4 = 5, 2 = 3). B1 a B2 jsou z běhu po commitu f8f08b0, B4 z běhu po opravě, že odcházející přebytek fronty nezabírá kvótu zóny. Zvuk→průchod -1 znamená, že průchod nenastal (hlava 21 m > `tune_front_pass_dist` 20 m).

| Bot | Seed | Přežil | Chycení | Předzvěst s | Zvuk→průchod s | Hlava / člen nejblíž m | Uzlů fronty ve 40 m | Členů v dosahu hluku | Odlákáno | Přidáno hlukem | Uzlů max | Kruh chaos / padlá (f) | Model s |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| B1 | 1 | ano | 0 | -1.0 | -1.0 | 21 / 20 | 6 | -1 | 0 | 0 | 14 | 3.5 / 6.5 (1.26) | 1501.0 |
| B1 | 2 | ano | 0 | 114.0 | 181.0 | 20 / 20 | 5 | -1 | 0 | 0 | 15 | 4.5 / 5.3 (1.26) | 577.0 |
| B1 | 3 | ano | 0 | 114.0 | 181.0 | 20 / 20 | 5 | -1 | 0 | 0 | 15 | 4.5 / 5.3 (1.26) | 577.0 |
| B1 | 4 | ne | 2 | -1.0 | -1.0 | 21 / 20 | 6 | -1 | 0 | 0 | 14 | 3.9 / 5.8 (1.26) | 1501.0 |
| B1 | 5 | ano | 0 | -1.0 | -1.0 | 21 / 20 | 6 | -1 | 0 | 0 | 14 | 3.9 / 6.7 (1.26) | 1501.0 |
| B2 | 1 | ano | 0 | 100.0 | 176.0 | 6 / 30 | 7 | 7 | 1 | 0 | 17 | 3.6 / 3.8 (1.26) | 605.0 |
| B2 | 2 | ano | 0 | 111.0 | 181.0 | 5 / 19 | 5 | 5 | 6 | 1 | 13 | 4.8 / 5.4 (1.26) | 592.0 |
| B2 | 3 | ne | 2 | 111.0 | 181.0 | 5 / 19 | 5 | 5 | 6 | 1 | 13 | 4.9 / 5.4 (1.26) | 592.0 |
| B2 | 4 | ne | 2 | 100.0 | 176.0 | 6 / 1 | 6 | 6 | 1 | 0 | 14 | 3.3 / 2.5 (1.26) | 605.0 |
| B2 | 5 | ne | 2 | 100.0 | 176.0 | 6 / 1 | 8 | 8 | 3 | 0 | 17 | 3.2 / 2.6 (1.26) | 605.0 |
| B4 | 1 | ne | 2 | 100.0 | 160.0 | 0 / 1 | 5 | -1 | 0 | 0 | 14 | 3.7 / 4.3 (1.48) | 789.0 |
| B4 | 2 | ne | 2 | 100.0 | 160.0 | 0 / 1 | 6 | -1 | 0 | 0 | 17 | 3.8 / 6.5 (1.48) | 779.0 |
| B4 | 3 | ne | 2 | 100.0 | 160.0 | 0 / 1 | 6 | -1 | 0 | 0 | 11 | 1.6 / 2.6 (1.48) | 779.0 |
| B4 | 4 | ne | 2 | 100.0 | 160.0 | 0 / 1 | 5 | -1 | 0 | 0 | 14 | 3.6 / 4.5 (1.48) | 789.0 |
| B4 | 5 | ne | 2 | 100.0 | 160.0 | 0 / 1 | 5 | -1 | 0 | 0 | 16 | 3.7 / 5.4 (1.48) | 789.0 |

## Kritéria
- B1 průchod (hlava ≤ 30 m a člen ≤ 20 m) 2 z 5 (cíl všechny): NE.
- B1 přežil 4 z 5 (cíl aspoň 4 z 5).
- Předzvěst nejméně 100.0 s (cíl aspoň 20 s): ok.
- Zvuk→průchod (B1, B2) nejvýš 181.0 s (cíl nejvýš 180 s): NE.
- B2 odlákáno po seedech [1, 6, 1, 6, 3], platných běhů 1 (≥ 8 členů fronty v dosahu hluku; cíl aspoň 3 ve 4 z 5): NE.
- B4 průměr rezidentů v kruhu 50 m v cíl × f ± 1 (chaos i padlá) 1 z 5 (cíl 4 z 5): NE.
- B3 nejvíc uzlů 0, 99. percentil fyzikálního snímku None ms (headless, bez vykreslení; FPS se headless změřit nedá).
