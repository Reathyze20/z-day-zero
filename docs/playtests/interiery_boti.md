# Interiéry 0.0.5a: boti I1–I4 (2026-12-17)

Testovací ulice `scenes/building/interior_street.tscn` (3 kvádrové budovy, seed 1), 20 opakování, seed 1000.
Spuštění: `godot --headless --fixed-fps 60 --path game -s res://tests/interior_bots.gd -- --scenario=I1
--repeat=20 --seed=1000 [--out=soubor] [--lead=m]`. Surové výsledky: `runs/bots/2026-12-17_interiery/`.

| Bot | Kritérium (interiery.md 6.2) | Výsledek | Splněno |
|---|---|---|---|
| I1 Do patra (dum2, 2 podlaží, náskok 6 m) | zombie v patře 20/20, nestojí > 2 s | 20/20, nejdelší stání 0,1 s, nahoře za ~7,2 s | ano |
| I2 Zavřít (dum1) | nechycen 20/20, bouchá a SEARCH 20/20, průchod 0× | nechycen 20/20, bouchá 20/20, SEARCH 20/20, průchod 0× | ano |
| I3 Okno, dveře otevřené | chycen ≥ 18/20 | 20/20 | ano |
| I3z Okno, dveře zavřené | bouchá do okna 20/20, dovnitř 0× | 20/20, dovnitř 0× | ano |
| I4 Páčení, zombie 7 m za rohem (přestavěno) | zombie u dveří do 6 s po prasknutí ≥ 10/20 | 20/20 | ano |
| I4o Páčení, zombie 12 m na volném prostranství | totéž | 20/20 | ano |
| ~~I4 původní (18 m za rohem)~~ | ~~10–18/20 do konce páčení + 3 s~~ | 0/20 | nahrazeno |

## I2: oprava cesty za zavřenými dveřmi

První běh I2 měl bouchání jen 1/5. Po zavření dveří vedla nejbližší dosažitelná cesta k cíli (poslední
známé místo uvnitř) za dům k severní zdi. Zombie tam došla, bouchat neměla do čeho a přešla do SEARCH.
Pravidlo 37 („cesta k poslednímu známému místu vede jimi“) teď řeší `DoorLogic.detour_barrier`: zombie
jde k zavřené překážce s nejkratší cestou k ní + vzdušnou čarou k cíli (okno jen když cíl vidí).

## I4 původní (18 m za rohem): kritérium bylo s výchozími čísly nesplnitelné

- Zombie stojí 18 m od dveří a roh domu je mezi ní a dveřmi, takže zeď hluk tlumí (`tune_wall_muffle` 0,5).
  Páčení má dosah 15 m → 7,5 m, prasknutí 22 m → 11 m. Zombie neuslyší ani jedno.
- Ani bez zdi to nevyjde: páčení (15 m) na 18 m nedosáhne. Prasknutí uslyší ve 4,0 s a za 3 s by
  musela ujít ~16 m (vyšetřování 2,2 m/s).
- S náskokem 12 m (`--lead=12`) je výsledek také 0/5, protože roh pořád tlumí.
- Rozhodne designér: buď jiné umístění nebo vzdálenost (např. 12 m bez zdi v cestě), nebo dosah páčení,
  nebo cíl. Čísla jsem neladil. Bot sám páčí správně (vypáčeno za 4,03 s = `tune_pry_time`).

## I4 a I4o po přestavbě (rozhodnutí producenta v logu 2026-12-17)

- I4: zombie stojí 1,5 m od boční zdi domu za linií průčelí, 7 m od dveří (zeď mezi, slyší 15 × 0,5 = 7,5 m).
  20/20. Zombie uslyší první úder páčení, přijde ještě během páčení a u bota je v okamžiku prasknutí (4,03 s).
- I4o: zombie 12 m bokem na ulici, bez zdi mezi. 20/20. Ve všech 20 případech chytí bota ještě před
  prasknutím, zhruba 4,1 s od začátku páčení.
- Kritérium (≥ 50 %) je splněné s rezervou. V doslechu je ale páčení skoro jistá prohra, ne sázka.
  Sázku udělá až vzdálenost blízko hranice doslechu nebo víc zombie, rozhodne pocit z hraní.
  Čísla hluku jsou beze změny.
