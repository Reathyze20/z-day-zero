# Oblouk běhu 0.0.10: měření proti tabulce G

Kolo G specifikace `docs/design/start_a_finale.md`. Měří se jen **svět** (šíření, den a noc, výdejna,
očekávané OPEN a DEPARTED), hráč se nesimuluje. Výsledek ukazuje, co oblouk umožňuje, ne co hráč zažije.

## Jak měření zopakovat

```bash
python tools/sim_arc.py --seeds 1-24                         # město Dobříš, tabulka milníků (min)
python tools/sim_arc.py --seeds 1-24 --close-target 780      # varianta tune_opportunity_close_target_s
python tools/sim_arc.py --seeds 1-24 --json out.json         # surová data po seedech
```

Nástroj spouští `game/tools/sim_arc.gd` (headless Godot): pro každý kód seedu stejné kroky jako hra
(`SeedReport.resolve` → start a domov, graf zón města, předpověď `SpreadSim` s hráčem doma, výběr výdejny
`FinaleLogic.choose_dispensary`), milníky skládá `ArcLogic` (`game/scripts/finale/arc_logic.gd`).
OPEN a DEPARTED se počítají ze vzorce pravidla 26 (evakuaci staví jiná větev). Seedy 1–24 = kódy
`CitySeed.from_int(1..24)`, všechny mají OK výřez. Výchozí čísla (spec kap. 4) beze změny.

## Výsledek (město Dobříš, 24 seedů, čas v min na ose)

| milník | tabulka G | medián | min | max | v toleranci |
|---|---|---|---|---|---|
| start → nervozita | 0,9 | 0,9 | 0,9 | 0,9 | 24/24 |
| start → chaos | 3,3 | 3,3 | 3,3 | 3,3 | 24/24 |
| pád zóny výdejny | 9,4 | 9,4 | 9,4 | 15,4 | 18/24 |
| soumrak | 10 | 10,0 | 10,0 | 10,0 | |
| fronta v zóně domova | 12,6 | 16,1 | 12,6 | 16,8 | 7/24 |
| vše padlé | 15,4 | 16,1 | 15,4 | 16,8 | 11/24 před svítáním |
| svítání | 16 | 16,0 | 16,0 | 16,0 | |
| `front_done` | ~16 | 18,3 | 16,1 | 20,3 | 11/24 (±2 min) |
| OPEN (očekávané) | ~16 | 18,0 | 16,1 | 18,0 | 24/24 (±2 min) |
| DEPARTED (očekávané) | ~18,5 | 20,5 | 18,6 | 20,5 | 24/24 (±2 min) |

Doplněk: zdroj padne vždy v 9,4 min, fronta vyráží v 10,9 min, startovní zóna padne mezi 12,6 a 15,4 min.
Trasa start → domov: medián 241 m (207–297). Trasa domov → výdejna: medián 125 m (14–249), náhradní budova
v jiné zóně 6× z 24, bez výdejny 0×.

## Nálezy

1. **Začátek sedí přesně a nemá rozptyl.** Nervozita 0,9 a chaos 3,3 min jsou u všech seedů stejné (startovní
   zóna je vždy sousedem zdroje, `tune_seed_start` je pevné). Začátek je tedy stejný v každém běhu, rozdíly
   mezi seedy vznikají až od pádu zdroje. Je to v pořádku pro čitelnost, ale ať to režisér ví.
2. **Výdejna je ve 18 z 24 seedů v zóně zdroje** (pád 9,4 min). Je to číslo z tabulky G, ale zdroj je v chaosu
   od první sekundy (`tune_seed_start` 0,35 > práh chaosu 0,3), takže výprava je do zóny s hustotou chaosu,
   což je riziko přímo z kap. 7 specifikace. Varianta `tune_opportunity_close_target_s` 660 nic nemění,
   780 (horní mez) přesune výdejnu v 23 z 24 seedů do poslední zóny, která padne až v 15,4 min (okno výdejny by
   se zavřelo uprostřed noci a tabulka G se rozpadne). **Nechávám 570.** Kdyby výprava na playtestu byla
   „sebevražda, ne volba“, je to věc režiséra: buď ladit zdroj/chaos (spec kap. 4 to zakazuje), nebo přijmout
   780 a posunout tabulku.
3. **Fronta zdaleka nevstoupí do zóny domova v ~12,6 min** (jen 7 z 24 seedů, domov sousedí se zdrojem).
   V ostatních 17 seedech je domov zóna „za rohem“ a fronta tam dorazí až kolem 16 min, tedy se svítáním.
   Vrchol noci „přečkat frontu doma“ (tabulka G, 12–16 min) se v těch bězích přesouvá na 15,6–16,8 min.
   Domov a zdroj vybírá `SeedReport` a graf 2 × 2 nezávisle na sobě, takže je to vlastnost šíření, ne laditelného
   čísla 0.0.10. **Nález pro režiséra** (spec kap. 4 nedovoluje šíření měnit); doporučení: zvážit, zda
   `SeedReport` má mít domov častěji v zóně sousedící se zdrojem, nebo zda je pozdní fronta přijatelná.
4. **Vše padlé před svítáním jen v 11 z 24 seedů** (medián 16,1 min), `front_done` mezi 16,1 a 20,3 min
   (medián 18,3 min), v 13 seedech po pojistce 18 min.
   OPEN tak ve většině běhů nastává pojistkou `tune_evac_open_latest_s` (1080 s = 18 min), DEPARTED v 20,5 min.
   To je těsně nad horní mez cíle 15–20 min (délka běhu 18,6–20,5 min, medián 20,5).
   Test na mřížce 2 × 2 dává podobně 20,05 min.
5. **Návrh pro evakuaci** (jiná větev, tady se nic nemění, obě čísla jsou v rozmezí spec kap. 4):
   `tune_evac_open_latest_s` 1080 → 1020 (17 min) dává DEPARTED nejpozději v 19,5 min, nebo
   `tune_evac_wait_s` 150 → 120 dává 20,0 min. Obě změny jdou jen směrem k cíli 15–20 min, ale zkracují
   okno, ve kterém hráč dobíhá na shromaždiště; nechávám rozhodnutí na výsledku playtestu.
6. **Vzdálenosti jsou rozumné:** start → domov 241 m (při běhu 4–5 m/s kolem 1 min), domov → výdejna 125 m.
   Okno výdejny (6–9,4 min) je dost na cestu tam a zpět i s hledáním.

## Co jsem změnil

Žádné výchozí číslo. Laditelná čísla 0.0.10, která v kódu už jsou (`tune_opportunity_*`, `tune_first_turn_*`,
`tune_civilians_start`, `tune_siren_s`), oblouk nekazí; první proměna a civilisté závisejí na pohybu hráče,
který tahle simulace nemá (ověří playtest 0.1.0). Přibyl nástroj `tools/sim_arc.py`, `ArcLogic` a test
`game/tests/test_arc.gd` (milníky, očekávané OPEN a DEPARTED, tolerance oblouku na mřížce 2 × 2 pro seedy 1 a 2).

## Dodatek 2026-12-18 (producent): oblouk při presetu města, rychlost 2,0

`city_spread.tscn` načítá `mesto_sireni.json` s `tune_spread_speed` 2,0. Měření G bylo při 1,0.
Po opravě BUG-42 (časy osy = reálný čas × rychlost) vychází ve hře v reálných minutách
(`sim_arc.py --seeds 1-8 --set spread_speed=2.0`, hodiny dne ve hře jdou s rychlostí):

| milník | reálně při 2,0 |
|---|---|
| nervozita / chaos | 0,5 / 1,6 |
| pád zdroje / vyražení fronty | 4,7 / 6,2 |
| soumrak / svítání (hodiny ×2) | ~5 / ~8 |
| fronta v zóně domova | 11,5 (7,9–12,1) |
| front_done | 13,9 (11,7–15,3) |
| OPEN (pojistka 1080 s osy) | ~9 |
| DEPARTED | ~10,3 |

Fronta se pohybuje v reálném čase (`tune_front_speed`), rychlost šíření ji nezrychlí. Při 2,0 proto
pojistka otevře evakuaci dřív, než fronta dojde k domovu, a běh trvá asi 10 min (cíl 15–20).
Před opravou (reálné sekundy) by OPEN přišlo s `front_done` ve ~14 min a DEPARTED v ~16,5 min,
shodou okolností blíž cíli, ale proti specifikaci. Rozhodnutí o rychlosti města je na režisérovi.

