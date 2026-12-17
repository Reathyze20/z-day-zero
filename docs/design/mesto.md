# Procedurální město (0.0.4b)

Stav: návrh ke schválení producentem (autonomní režim, log 2026-12-17). Navazuje na ADR 0003
(exteriéry z OSM, výřez podle seedu), ADR 0004 (interiéry až 0.0.5a), `osm-pipeline.md`
(zjednodušeno na greybox, Blender se pro město v pilotu nepoužívá), `telo_a_utek.md` (ploty, auta,
dveře, přeskok) a `zombie_prochazeni.md` (POI, domov). Testovací ulice z 0.0.3e zůstává ruční scéna,
město ji nenahrazuje ani nemění.

## 1. Záměr

Nástroj předzpracuje OSM Dobříše, seed vybere výřez ~400 × 400 m a hra z polygonů postaví
exteriéry a ulice jako greybox, rozdělené do zón 2 × 2; stejný seed = stejná mapa.

## 2. Cíl pro hráče

Hráč se ocitne ve skutečné Dobříši, kterou pozná podle náměstí, kostela a hlavní ulice (pilíř 4
Známé místo). Ulice, ploty a auta mají stejné rozměry a chování jako v testovací ulici, takže
útěk funguje stejně, jen v pravém městě: těsné uličky zvedají napětí, otevřené náměstí je
nebezpečné. Každý seed je jiný kus města s jiným startem a domovem, ale vždy hratelný: cesta
domů existuje, má aspoň dvě varianty a nikde nevede dlouho bez úkrytu.

## 3. Architektura v kostce

| Vrstva | Kde | Co dělá |
|---|---|---|
| Příprava dat (offline) | `tools/prepare_city.py` + `tools/city_classify.py` (Python, shapely) | OSM (Overpass) + RÚIAN → zjednodušené polygony → `game/data/cities/<mesto>.city.json.gz` |
| Data ve hře | `CityData` (static parser) | načte soubor, dlaždice 100 × 100 m, dotaz na obdélník |
| Seed | `CitySeed` (static) | `CZ-XXXXX` → střed výřezu, start, domov, auta, zombie, barvy |
| Kontrola seedu | `SeedReport` (static) | průchodnost, trasa start → domov, mapa otevřenosti, rozestupy úkrytů |
| Stavba | `CityBuilder` (uzel ve skupině `tunable`) | greybox extruze, ulice, ploty, auta, okraj, navmesh, POI |
| Zóny | `CityZones` (static) | `zone_of(pos)`, sousednost, formát pro šíření (0.0.9a) |
| Rozměry | `CityMetrics` (konstanty) | jedna tabulka metrik (sekce 5), čte ji builder i report |
| Ověření | `tools/level_plan.py`, `tools/analyze_runs.py` | 2D náhled seedu s vrstvami otevřenosti, trasy a heatmapy |

Souřadnice všude: metry od středu města, +x východ, +y jih (= Godot x, z). Mapa je vždy
severem nahoru (papírová mapa v 0.0.10 použije stejný podklad), výřez se neotáčí.

## 4. Pravidla

### Data a nástroj

1. `prepare_city.py --city <kód obce | název>` vyrobí soubor města bez ručního zásahu; město je
   parametr, Dobříš je jen výchozí hodnota.
2. Nástroj stahuje z Overpass budovy (`building=*`), ulice (`highway=*`), bariéry (`barrier=fence|wall|hedge|gate`),
   plochy (`amenity=parking`, `place=square`, `highway=pedestrian` plochy, `leisure=park`, `landuse=grass`)
   a body POI (`entrance`, `barrier=gate`, `amenity=*` na náměstí); z RÚIAN počet podlaží, počet bytů a způsob využití.
3. Budova OSM se spáruje s RÚIAN centroidem uvnitř polygonu; bez páru se patra odhadnou z `building:levels`,
   jinak z typu z `classify_building` (rodinný dům 2, bytový dům 4, panelák 8, garáž 1).
4. Každý půdorys se offline zjednoduší na pravé úhly (ADR 0004) s tolerancí `--simplify_tol`;
   budovy menší než `--min_area` se zahodí.
5. Hra nic nestahuje: čte jen soubor z `game/data/cities/`, který je v gitu.
6. Každý prvek nese `osm_id` (dohledatelnost a atribuce ODbL); nástroj zapíše `docs/licenses/odbl.md`
   a hra ukazuje „© přispěvatelé OpenStreetMap“ v rohu obrazovky po celou hru.
7. Příprava projde i na druhém malém městě (jen data a histogram typů budov, hra ho v pilotu nenabízí).

### Seed a výřez

8. Seed má tvar `CZ-XXXXX` (5 znaků Crockford base32), je vidět v rohu obrazovky a jde zadat v ladicím poli.
9. Stejný seed na stejném souboru města dává bit po bitu stejný výřez, start, domov, auta, zombie a barvy (test).
10. Výřez je čtverec `SLICE_SIZE` (konstanta, ne tune); jeho střed se vybírá jen ze seznamu platných
    středů v souboru města (mřížka po 50 m, předem prověřená, viz pravidlo 33).
11. Platný střed obsahuje aspoň jeden orientační bod (náměstí, kostel, hlavní ulice) a aspoň
    `MIN_BUILDINGS` budov.
12. Start hráče leží na chodníku nebo ulici, domov je obytná budova 200–300 m po trase od startu
    a leží v jiné zóně než start.

### Stavba (greybox)

13. Budova = extruze zjednodušeného půdorysu do výšky `patra × FLOOR_HEIGHT`, plochá střecha, barva
    z greybox palety podle typu a seedu (odstín, ne typ, se mění seedem).
14. Budovy se slučují do jedné sítě na dlaždici 100 × 100 m (vertex color místo materiálů).
15. Budova, jejíž centroid je ve výřezu, se staví celá; ostatní se nestaví.
16. Každá budova má 1–2 místa pro dveře (`door_slots`) na hraně přivrácené k nejbližší ulici
    (nebo na uzlu `entrance` z OSM), vidět jako tmavý obdélník `DOOR_W × DOOR_H`; vstoupit nejde (0.0.5a).
17. Ulice jsou ploché pásy podle třídy `highway` (šířky v sekci 5), chodníky o 2 cm výš, bez kolize navíc.
18. Bariéry z OSM se kvantují do tří tříd podle typu, ne podle tagu `height`: plot 1,0 m (přelezitelný),
    živý plot 1,4 m (nepřelezitelný, blokuje zrak), zeď 1,8 m (nepřelezitelná); branka 1,2 m přelezitelná.
19. Stejný vzhled = stejné chování: každá třída překážky má jeden tvar a barvu a žádná jiná třída
    je nesdílí (plot, který nejde přelézt, vypadá jinak).
20. Auta (kvádr 4,2 × 1,8 × 1,5 m, nepřelezitelná) stojí podélně u obytných ulic a v řadách na parkovištích,
    hustota `tune_car_density`, mezery mezi auty 1,2–1,8 m (průchod pro 1–1,5 osoby).
21. Přelezitelné překážky se do navmeshe nepečou (zombie je přeleze, jako v aréně), ostatní ano.
22. Navmesh se peče v kódu jen pro výřez (agent_radius 0,35 = kapsle, cell_size 0,25).
23. Žádný průchod mezi nepřelezitelnými překážkami není užší než `PASS_1` (1,2 m); užší mezera se při
    stavbě uzavře (sloučí), aby hráč neviděl skulinu, kterou neprojde.
24. Fyzikální vrstvy jako v aréně: budovy, zdi, živé ploty a auta ve vrstvách 1+2 (blokují zrak a sluch),
    ploty jen ve vrstvě 1; smysly z 0.0.4a platí beze změny.

### Okraj výřezu

25. Kde ulice protíná hranici výřezu, stojí karanténní zátaras (greybox 1,8 m, výstražná barva, nepřelezitelný).
26. Mezi zátarasy vede souvislá neviditelná kolize; hráč ani zombie výřez neopustí.
27. Za hranicí se do vzdálenosti `RING` staví okolní město jako statické kvádry (obdélník budovy, MultiMesh)
    bez kolize, navmeshe a interiérů.

### Zóny a POI

28. Výřez se dělí na mřížku `ZONE_GRID` × `ZONE_GRID` (2 × 2); `zone_of(pos)` vrátí id zóny pro každý bod
    výřezu a body na hranici patří deterministicky zóně s nižším indexem.
29. Zóny se předávají šíření ve formátu ze sekce 6; město stav zóny nedrží (jen `Events.zone_state_changed`).
30. POI z města: křižovatky a rohy bloků → `corner`, branky a vchody → `gate`, parkoviště, náměstí, park → `open`;
    každé ve skupině `wander_poi`, s meta `poi_type` a `zone_id`, aspoň 0,6 m od zdí.
31. Domov procházení zombie je zóna, ve které vznikla: vybírá jen POI se stejným `zone_id`.
32. Pro hraní se ze seedu umístí 1–3 zombie (`tune_city_zombies`) aspoň 30 m po trase od startu a mimo jeho výhled.

### Kontrola seedu (průchodnost, trasa, otevřenost)

33. `SeedReport.check(city, seed)` vrátí pro každý seed: počet budov, obytných budov, start, domov,
    délku trasy, dvě varianty trasy, nejdelší úsek bez úkrytu, podíly otevřenosti a verdikt OK / FAIL s důvodem.
34. Průchodnost se počítá na mřížce `GRID_CELL` (0,5 m): přelezitelné buňky jsou průchozí,
    v celém výřezu nesmí být uzavřená průchozí oblast větší než `MAX_POCKET` bez spojení se zbytkem.
35. Trasa start → domov musí existovat, mít délku 200–300 m a druhou variantu, která s první sdílí nejvýš
    `tune_route_overlap_max` délky (druhá se hledá s penalizací buněk první trasy).
36. Na trase nesmí být víc než jeden úsek delší než `tune_route_max_gap` (18 m = 4 s běhu) bez nástroje útěku
    (přelezitelná překážka, roh budovy, mezera mezi auty, úzký průchod).
37. Mapa otevřenosti: každá průchozí buňka dostane vzdálenost k nejbližší nepřelezitelné překážce
    a třídu těsné (< 1,2 m) / střední / otevřené (> `tune_open_radius`); report uvádí podíly ve výřezu a na trase.
38. Ladicí příkaz `--city-scan` prověří všechny středy mřížky (pravidlo 10) a zapíše `game/data/cities/<mesto>.centers.json`
    (OK / FAIL + důvod); hra mapuje seedy jen na středy OK. Když u seedu selže start nebo domov, deterministicky
    se zkusí další kandidát ve stejném výřezu (max 10), pak další střed.

### Ladění a ověření

39. F3 kreslí hranice a id zón, POI, trasu start → domov a buňky těsné/otevřené (barevně, přes terén).
40. `SeedReport` umí zapsat `docs/levels/seed_<SEED>.json` (zóny, start, domov, trasy, budovy, překážky, `base_map`,
    vrstva otevřenosti); `level_plan.py` z něj vyrobí HTML náhled stejně jako u ručních úrovní.
41. `level_plan.py` dostane obecnou vrstvu `overlays: [{name, cell, origin, values}]` (mřížka hodnot), kterou používá
    otevřenost i heatmapa.
42. Hlavička záznamu pokusů (`k: "run"`) nese `city` a `seed`; `tools/analyze_runs.py --heatmap` sečte vzorky hráče
    (x, z) do buněk 2 m a zapíše je jako overlay do `docs/levels/seed_<SEED>.json` (plus body chycení a proměn).

## 5. Tabulka metrik (vstup generátoru)

Jediný zdroj rozměrů pro město a `/level` (level-up kap. 5); v kódu `CityMetrics`. Hodnoty z 0.0.3e se nemění.

| Metrika | Hodnota | Odkud / proč |
|---|---|---|
| Tělo hráče a zombie | průměr 0,7 m, výška 1,8 m | kapsle `player.tscn`, `zombie.tscn` |
| Průchod pro 1 osobu (`PASS_1`) | 1,2 m | nejužší průchozí; hráč i zombie jen v řadě |
| Průchod 1,5 osoby (`PASS_15`) | 1,8 m | hráč se zombie se těsně mine (míjení = riziko) |
| Průchod 2 osob (`PASS_2`) | 2,4 m | chodník, pohodlné míjení |
| Mezery mezi auty | 1,2–1,8 m | `PASS_1`–`PASS_15` |
| Ulice (vozovka) | primary 8 m, residential 6 m, service 4 m, footway/path 2 m | OSM `highway`, `width` má přednost |
| Plot / branka (přelezitelné) | 1,0 / 1,2 m, tloušťka ≤ 0,5 m | `Vault` 0,8–1,2 m |
| Živý plot (hranice) | 1,4 m | první, co nejde přelézt; vypadá jinak (zelený, objemný) |
| Zeď, zátaras | 1,8 m | nepřelezitelné |
| Auto | 4,2 × 1,8 × 1,5 m | nepřelezitelné, blokuje zrak |
| Blokace zraku | > 1,2 m | `VIEW_BLOCK_HEIGHT` |
| Dveře (`DOOR_W × DOOR_H`) | 1,0 × 2,1 m | otvor pro 0.0.5a |
| Dosah E / dotek / rameno | 1,5 / 1,0 / 1,3 m | `telo_a_utek.md`, měří se od středu trupu |
| Rychlosti | plížení 1,6, chůze 3,5, běh 4,5, unavený 4,0, sprint 6,5 m/s | 0.0.3e |
| Rozestup úkrytů na trase | 9–18 m (2–4 s běhu) | game-feel kap. 8 |
| Výška patra (`FLOOR_HEIGHT`) | 3,0 m | greybox |

## 6. Formát zón (rozhraní pro šíření 0.0.9a)

```json
{"id": "z_0_1", "polygon": [[-200, 0], [0, 0], [0, 200], [-200, 200]],
 "center": [-100, 100], "neighbors": ["z_0_0", "z_1_1"],
 "dwellings": 412, "building_ids": [1203, 1207]}
```

- `id`: `StringName` `z_<sloupec>_<řádek>`, stabilní pro daný seed; stejný typ jako v `Events.zone_state_changed`.
- `polygon`: v pilotu obdélník, ale šíření smí počítat jen s polygonem (pozdější nepravidelné zóny nic nerozbijí).
- `neighbors`: 4-sousednost (sdílená hrana). `dwellings`: součet bytů z RÚIAN (hustota lidí pro šíření).
- Rozhraní: `CityZones.zones() -> Array[Dictionary]`, `zone_of(pos: Vector2) -> StringName`, `neighbors(id) -> Array[StringName]`.
- Stav zóny (klid → nervozita → chaos → padlá) drží šíření, ne město.

## 7. Laditelná čísla a parametry nástroje

| Název | Výchozí | Jednotka | Rozmezí | Co se stane, když zvětším |
|---|---|---|---|---|
| `tune_car_density` | 0,5 | podíl | 0–1 | víc aut u ulic: víc krytu a úzkých míst, méně volných cest |
| `tune_car_gap_min` | 1,2 | m | 1,2–1,8 | mezery mezi auty širší, průchod snazší i pro zombie |
| `tune_city_zombies` | 2 | ks | 1–30 | víc zombií pro hraní (30 = zátěžový test G3) |
| `tune_route_max_gap` | 18 | m | 9–30 | report pustí delší „dálniční“ úseky bez úkrytu |
| `tune_route_overlap_max` | 0,5 | podíl | 0,3–0,8 | druhá varianta trasy smí víc kopírovat první |
| `tune_open_radius` | 5 | m | 3–10 | méně buněk se počítá za otevřené |
| `tune_home_min` / `tune_home_max` | 200 / 300 | m po trase | 150–400 | domov dál od startu, delší cesta |
| `--simplify_tol` (nástroj) | 0,5 | m | 0,2–2 | hrubší půdorysy, méně trojúhelníků, méně věrné |
| `--min_area` (nástroj) | 12 | m² | 5–30 | zmizí víc kůlen a přístřešků |
| `--tile` (nástroj) | 100 | m | 50–200 | méně dlaždic a draw calls, hrubší načítání |

Konstanty (nejsou tune, mění je jen rozhodnutí): `SLICE_SIZE` 400 m, `ZONE_GRID` 2, `RING` 150 m,
`GRID_CELL` 0,5 m, `MAX_POCKET` 25 m², `MIN_BUILDINGS` 40, metriky ze sekce 5.

## 8. Mimo rozsah

- Interiéry, vstup do budov, zamčené/otevřené dveře (0.0.5a, ADR 0004); tady jen `door_slots`.
- Šíření nákazy a stavy zón (0.0.9a, větev exp/sireni); tady jen formát a `zone_of`.
- Modely budov, střechy se sklonem, textury, finální grafika (pravidlo „Nejdřív zábava“, log 2026-12-16).
- Obří svět a streamování celého města (GDD „Co NEDĚLÁME“: výřez pevné velikosti).
- Vozidla k jízdě; auta jsou statická kulisa (GDD „Co NEDĚLÁME“). Zvuk prostředí jen náraz do zátarasu a auta.
- Ruční patch vrstva budov (řez: místo ní seznam FAIL středů), LOD a slučování budov napříč dlaždicemi (jen pokud G3 nevyjde).
- Generativní AI pro cokoli viditelného (ADR 0002). Výběr jiného města než Dobříše ve hře.

## 9. Jak poznáme, že to funguje

Měřitelné (G3, na vývojovém PC; jednou integrovaná grafika jako dolní mez, otázka 17):

| Kritérium | Cíl |
|---|---|
| Výřez s 30 zombie s plnou AI na navmeshi | ≥ 120 FPS průměr, 1 % low ≥ 60 FPS; integrovaná grafika ≥ 60 FPS bez zombie |
| Celá Dobříš (všechny exteriéry, bez AI) | ≥ 60 FPS, paměť < 2 GB (rozhodne o LOD a slučování) |
| Výřez: načtení + stavba + navmesh | < 3 s (navmesh smí péct ve vlákně, hra čeká za obrazovkou seedu) |
| Paměť hry ve výřezu | < 1 GB |
| Soubor města | < 5 MB (gz) |
| Příprava dat Dobříše | < 2 min (s cache Overpass), druhé město projde bez úprav kódu |
| Determinismus | test: 3 seedy × 2 běhy = shodný hash výřezu |
| Hratelné seedy | aspoň 3 ručně prohrané + ≥ 70 % středů OK v `--city-scan` |
| Průchodnost | 0 FAIL u prohraných seedů; F3 ani heatmapa neukazují místo, kde hráč uvízl |

Zábava (playtest, k otázce pilotu „je útěk městem napínavý?“):

- Hráč bez nápovědy pozná, kde ve městě je (pojmenuje náměstí nebo ulici) do 30 s.
- Hráč aspoň jednou použije plot nebo mezeru mezi auty k útěku a nezkusí přelézt živý plot podruhé.
- Heatmapa ukáže, že hráči z 3 pokusů nejdou stejnou trasou (využijí obě varianty).
- V těsných úsecích (mapa otevřenosti) hráč zpomalí nebo se rozhlíží, na otevřeném zrychlí.

## 10. Kroky stavby (1 týden)

1. **Den 1 – nejlevnější test výkonu:** dnešní výstup RÚIAN (`art/previews/city/`) extrudovat v Godotu,
   napéct navmesh 400 × 400 m, změřit FPS, paměť a čas pečení. Až potom rozšiřovat data.
2. `prepare_city.py`: Overpass, párování s RÚIAN, pravé úhly, dlaždice, `--city`, `odbl.md`, druhé město + histogram; Python testy.
3. `CityData` + `CitySeed` + `CityZones` (static) + testy; ladicí pole seedu.
4. `CityBuilder`: budovy, ulice, bariéry, auta, okraj, navmesh, POI se `zone_id`; domov zombie = zóna.
5. `SeedReport` + `--city-scan`, F3 vrstvy, zápis `seed_<SEED>.json`, overlays v `level_plan.py`; 2D náhled 3 seedů.
6. Heatmapa v `analyze_runs.py`, `city`/`seed` v hlavičce záznamu; zátěžový test G3 (30 zombie, celá Dobříš).
7. QA, hraní, `/verdikt`, release 0.0.4.

Řez při nestíhání (v tomto pořadí): bez RÚIAN párování (OSM tagy + odhad) → POI jen mřížka bodů na ulicích →
bez druhé varianty trasy v reportu → bez heatmapy (jen trasa v F3). Nikdy se neškrtá determinismus, průchodnost,
okraj a měření G3.

## 11. Kompromisy a nejlevnější test

- **Cena:** největší kus pilotu mimo hratelnost; vazby na smysly (vrstvy), procházení (POI, domov), přeskok (`Vault`),
  šíření (zóny), papírovou mapu (podklad). Hráč se nic nového neučí, proto se nesmí změnit ani jeden rozměr z 0.0.3e.
- **Riziko:** výkon navmeshe a 30 zombií na 400 × 400 m; skuliny a slepé kapsy ze skutečných dat. Obojí se řeší
  stavbou a měřením (den 1, `--city-scan`), ne odhadem (principy 19–21).
- **Emoce a hodnota:** známé místo dává útěku osobní váhu (strach o „svoji“ ulici, ne o abstraktní level);
  těsné ulice nesou napětí, otevřené plochy zranitelnost. Hratelnost má přednost před věrností, kromě orientačních
  bodů (rozhodnutí režiséra).
- **Nejlevnější test:** krok 1 (extruze dnešních RÚIAN dat, bez Overpass a bez seedu, půl dne), pak jeden seed
  na papíře přes `level_plan.py` s vrstvou otevřenosti, než se postaví zbytek.

## 12. Technické poznámky (čistá logika = `static func` + test)

| Logika | Kde | Test |
|---|---|---|
| Parser souboru města, dotaz na obdélník | `CityData` | `test_city_data.gd` (malý vzorový soubor v `tests/data/`) |
| Seed: tvar, validace, hash → střed, start, domov | `CitySeed` | `test_city_seed.gd` (determinismus, neplatný seed) |
| `zone_of`, sousednost, export zón | `CityZones` | `test_city_zones.gd` (rohy, hranice, 4-sousednost) |
| Kvantování bariér, rozmístění aut, uzavření skulin | `CityLayout` | `test_city_layout.gd` |
| Rastr, průchodnost, trasa a varianta, úseky bez úkrytu, otevřenost | `SeedReport` | `test_seed_report.gd` (ruční mřížky 20 × 20) |
| Zjednodušení na pravé úhly, párování, dlaždice | `tools/city_classify.py`, `prepare_city.py` | `tools/tests/test_city_*.py` |
| Heatmapa (binning) | `tools/analyze_runs.py` | `tools/tests/test_analyze_runs.py` |

Technická rozhodnutí (zapsat do `docs/decisions/log.md` při stavbě): sloučená síť na dlaždici místo uzlu na budovu;
navmesh agent_radius 0,35 a cell 0,25; „zakázané seedy“ se řeší jako zakázané středy (`centers.json`);
výška z RÚIAN/OSM, ne z tagu `height` u bariér; jedna vrstva `overlays` v `level_plan.py` pro otevřenost i heatmapu.

## 13. Otevřené otázky pro režiséra

1. **Kde smí výřez ležet:** jen tam, kde je aspoň jeden orientační bod (náměstí, kostel, hlavní ulice), nebo
   i na okraji Dobříše (rodinné domy, zahrady, pole)? Návrh: vždy s orientačním bodem (pilíř 4), okraje až po 0.1.0.
2. **Pocit z okraje:** má karanténní uzávěra už v greyboxu působit jako „někdo nás tu zavřel“ (vojenské zátarasy,
   pás bez lidí), nebo stačí neutrální hranice hřiště, dokud příběh vypuknutí nepřijde na řadu?

## 14. Soulad s knihami

| Princip / doporučení | Jak ho specifikace plní |
|---|---|
| Postava je měřítko světa, jedna tabulka metrik (level-up kap. 5) | sekce 5 `CityMetrics`, generátor i `/level` čtou jen ji; 1,4 m živý plot ukazuje hranici |
| Rozestupy v sekundách běhu, tobogán ne lepidlo (game-feel kap. 8, princip 7) | pravidlo 36 (18 m = 4 s), auta podélně s ulicí, kolize kvádrem bez zachytávání |
| Stejný vzhled = stejné chování, soudržnost abstrakce (game-feel kap. 8) | pravidla 18–19: tři třídy bariér podle typu, ne podle tagu výšky |
| Dojem prostoru: těsné = napětí, otevřené = zranitelnost (game-feel kap. 8) | mapa otevřenosti (37), F3 a náhled; kritérium zábavy o změně tempa |
| Mapa otevřenosti, kontrola trasy, heatmapa (level-up kap. 6, dle `plan-z-knih.md`) | pravidla 35–42; trasa existuje a má dvě varianty |
| Strach a vyhýbání, nepřítel mezi hráčem a cílem (level-up kap. 11) | domov v jiné zóně, 1–3 zombie mimo výhled po trase; odchylka: rozmístění na cestu cíleně až s šířením (0.0.9a) |
| Aktivní oblast, vzdálenost po trase, nav síť jako paměť (l4d-ai §3) | vzdálenosti po trase (12, 32, 35), navmesh jen výřezu; zombie mimo výřez jako čísla zóny až 0.0.9a (odchylka: v pilotu nejsou) |
| Strukturovaná nepředvídatelnost (princip 9) | město je skutečné a stálé, seed mění výřez, start, domov, auta a zombie |
| Jádro první, nejistota se řeší stavbou a testem (principy 19–21) | krok 1 měří výkon dřív než data; `--city-scan` místo odhadu |
| Nesouvisející systémy přes signály (princip 14, Observer) | zóny jen data + `Events.zone_state_changed`, město nezná šíření |
| Výkon (game-programming-patterns) | výtah má jen Observer, State, Event Queue; dlaždice (prostorové dělení), sloučené sítě a MultiMesh jsou obecná technika, potvrdí je až měření G3 |

## 15. Stav po implementaci (programátor, 2026-12-17)

### Krok 1: nejlevnější test výkonu

Měřeno `game/tests/city_perf.gd` (okno, vsync vypnutý, žádný jiný Godot neběžel), data RÚIAN
z `art/previews/city/mesto.json` (2 638 budov, výška z `pocetpodlazi`, jinak odhad podle typu),
sloučená síť na dlaždici 100 × 100 m, kolize `ConcavePolygonShape3D` na dlaždici, navmesh jen
výřezu 400 × 400 m kolem středu (náměstí), stín slunce, SSAO, mlha. RTX 4070 SUPER.

| Měření | Výřez 400 × 400 m | Celá Dobříš (bez AI) |
|---|---|---|
| Budovy / dlaždice / trojúhelníky | 148 / 16 / 3 583 | 2 638 / 323 / 52 894 |
| Načtení + stavba | 18 + 26 ms | 19 + 120 ms |
| Pečení navmeshe (cell 0,25) | 600 ms (3 384 polygonů) | 600 ms (jen výřez) |
| FPS průměr / 1 % low | 1 530 / 994 | 1 609 / 1 051 |
| Draw calls | 25 | 26 |
| Paměť (statická Godot / video / celý proces) | 63 / 215 MB / – | 76 / 218 / 571 MB |

Pečení s `cell_size` 0,125 (poloměr 0,375) trvá 2,75 s, proto zůstává 0,25 (viz log). Výkon
s velkou rezervou, krok 2 může pokračovat. Integrovaná grafika a 30 zombie: krok 6.

### Krok 2: příprava dat

`python tools/prepare_city.py` (výchozí `--city dobris`, také `Dobříš` nebo kód `540153`) vyrobí
`game/data/cities/dobris.city.json.gz`. Druhé město se podle producenta neověřuje (pravidlo 7 škrtnuto).

| Měření | Dobříš (poloměr 1 200 m) |
|---|---|
| Budovy OSM ≥ 12 m² / s párem RÚIAN | 3 115 / 2 349 |
| Typy | rodinný dům 1 394, jiná 852, garáž 648, bytový dům malý 83, velká jiná 61, bytový dům 41, panelák 32, kostel 4 |
| Ulice / bariéry / plochy / křižovatky | 1 024 / 166 (plot 109, zeď 24, živý plot 23, brána 10 + 22 branek z uzlů) / 139 / 521 |
| Orientační body | 28× náměstí, 5× kostel, 58 úseků hlavní ulice |
| Platné středy výřezu (krok 50 m) | 700 |
| Dveře | 3 350 (každá budova aspoň jedny) |
| Velikost / čas | 232 kB; 25 s se stažením, 2 s z cache |

Půdorysy: 69 % má 4 vrcholy, 18 % 6, zbytek 8–18 (všechny pravoúhlé, odchylka od 90° pod 1°, žádná stěna kratší než `--simplify_tol`). Soubor je deterministický
(dvakrát stejný MD5). Pole prvků se jmenuje `osm_id` podle pravidla 6.

### Krok 3: čistá logika

`game/scripts/city/`: `city_metrics.gd` (jediná tabulka rozměrů greyboxu), `city_data.gd`
(načtení souboru města, budovy po dlaždicích), `city_seed.gd` (`CZ-` + 5 znaků Crockford Base32,
proudy splitmix64 podle jména), `city_zones.gd` (mřížka `z_<sloupec>_<řádek>` ve světových
souřadnicích, sousednost), `city_layout.gd` (výřez, auta, POI). Testy `test_city_data`,
`test_city_seed`, `test_city_zones`, `test_city_layout` (15), malá data `tests/data/mini.city.json`.

### Krok 4: stavba výřezu

`CityPlan.make` (čistý plán, test determinismu) a `CityBuilder.build` (scéna). Scéna
`scenes/level/city.tscn`, scénář F6 „mesto“, smoke test se seedem `CZ-7K3QX`.

| Měření (seed `CZ-7K3QX`, střed 200, −450) | Hodnota |
|---|---|
| Budovy / kvádry (ploty, zdi, auta, zátarasy) / POI | 365 / 394 / 36 |
| Auta (v testu determinismu, hustota 0,5) | 203 |
| Dlaždice / trojúhelníky výřezu | 22 / 9 174 |
| Plán / stavba / z toho pečení navmeshe | 38 ms / 780 ms / 717 ms (headless při testech; výhradní měření s oknem viz krok 6) |

Dočasné do kroku 5: start hráče je osa ulice nejblíž středu výřezu (5 m od okraje), zombie stojí
na POI aspoň 30 m vzdušnou čarou a mimo výhled. Vzdálenost po trase a kontrola průchodů 1,2 m
mezi auty přijdou se `SeedReport`. Střechy a vnitřky budov dávají v navmeshi izolované ostrůvky,
hráč ani zombie se na ně nedostanou, takže nevadí.

### Krok 5: kontrola seedu

`SeedReport` (`game/scripts/city/seed_report.gd`, testy `test_seed_report`, `test_city_overlay`) nahradil
dočasný start z kroku 4: start leží na ose ulice aspoň 10 m od okraje, domov je obytná budova v jiné zóně
200–300 m po trase, zombie jen na dosažitelných POI. Nástroj útěku = roh budovy, plot, branka nebo auto
do 4,5 m od trasy (1 s běhu). Kapsy: dvůr mezi budovami nevadí, kapsu za zdí, živým plotem nebo autem
plán otevře (zeď → plot, auto pryč), viz log.

`--city-scan` celé Dobříše (700 středů, headless při jiném běžícím Godotu): **OK 563 z 700
(80 %, cíl ≥ 70 %)**, 1 561 s. Důvody FAIL: 2–5 úseků bez úkrytu delších než 18 m, povolený je jeden (86×), trasa mimo
200–300 m (50×), trasa neexistuje (1×). Uzavřené kapsy ani souběžná varianta (koridor 5 m) žádné.
`dobris.centers.json` drží OK středy, scéna seed mapuje jen na ně.

Náhledy tří seedů (`docs/levels/seed_<SEED>.json` a `.html`), všechny OK:

| Seed | Střed | Trasa / varianta | Sdílí | Nejdelší úsek bez úkrytu |
|---|---|---|---|---|
| `CZ-7K3QX` | 0, −400 | 248 / 277 m | 4 % | 57 m |
| `CZ-DBR15` | 150, −150 | 268 / 290 m | 4 % | 38 m |
| `CZ-NAMES` | −200, 200 | 244 / 261 m | 5 % | 19 m |

Náhled ukazuje budovy, ploty, auta, zátarasy, hranice zón, trasu, variantu a vrstvu otevřenosti
(těsné < 1,2 m, střední, otevřené > 5 m). Ve hře totéž F3 (`city_overlay.gd`).

### Krok 6: heatmapa a zátěž G3

`python tools/analyze_runs.py --since <datum> --heatmap CZ-XXXXX` sečte polohy hráče ve městě po 2 m
a zapíše je do náhledu seedu jako vrstvu (s místy chycení). Záznam pokusu nese značky `city` a `city_seed`.

Zátěž `game/tests/city_g3.gd` (okno, vsync vypnutý, výhradně: žádný jiný Godot, zámek), RTX 4070 SUPER.
30 zombie, hráč jde po trase 4 m/s, každou 1 s hluk 200 m a bloudící zombie dostanou hráče jako cíl
honičky (nejhorší případ: cesty po navmeshi přes výřez). Kamera 22 m. Celá Dobříš `city_perf.gd --full`.

| Kritérium | Cíl | `CZ-7K3QX` | `CZ-DBR15` | Výsledek |
|---|---|---|---|---|
| Výřez, 30 zombie: FPS průměr / 1 % low | ≥ 120 / ≥ 60 | 735 / 259 | 798 / 560 | splněno |
| Fyzika (průměr na snímek fyziky) | – | 7,0 ms | 4,8 ms | rezerva do 16,7 ms |
| Draw calls / primitiva | – | 216 / 71 594 | 124 / 44 328 | – |
| Výřez: plán + kontrola seedu / stavba / pečení | celkem < 3 s | 549 / 1 236 / 656 ms, celkem 1,35 s | 748 / 1 435 / 662 ms, celkem 1,55 s | splněno (bez vlákna) |
| První načtení scény (hra + město) | – | 691 ms + 1,14 s | 622 ms + 1,08 s | – |
| Paměť hry ve výřezu (proces / statická / video) | < 1 GB | 801 / 175 / 318 MB | 796 / 168 / 317 MB | splněno |
| Celá Dobříš bez AI: FPS průměr / 1 % low | ≥ 60 | 1 577 / 951 | | splněno |
| Celá Dobříš: paměť procesu | < 2 GB | 579 MB | | splněno, LOD ani slučování napříč dlaždicemi nejsou potřeba |
| Integrovaná grafika | ≥ 60 FPS bez zombie | neměřeno (na stroji není) | | otevřené |

Krok „stavba“ (1,1–1,4 s) zahrnuje i extruzi a kolize dlaždic; pečení navmeshe proto zatím nemusí
do vlákna. Kontrola seedu `route_mask` přepsaná po řádcích (kryt 535 → 31 ms, výběr trasy 1 032 → 184 ms).
