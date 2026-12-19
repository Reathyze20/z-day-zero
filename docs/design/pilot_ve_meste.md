# Pilot ve městě (0.0.12, integrační milník před 0.1.0)

Stav: návrh designéra 2026-12-19, čeká na schválení producentem (autonomní režim).
Nová mechanika tu nevzniká. Specifikace jen spojuje to, co je schválené a postavené jinde:
`interiery.md` (krok 5, pravidla 40–47), `domov.md`, `loot.md`, `start_a_finale.md`, `sireni.md`.
Kde se pravidlo jen přebírá, odkazuje se na něj a znovu se nepíše.

## 1. Záměr

„Chci mít pilot, tedy zombíky, domov a možnost prozkoumávat. Abych ti to ozkoušel.“ (režisér 2026-12-19)

## 2. Cíl pro hráče

Hráč spustí hru a je rovnou na ulici města, ne v aréně. Šíření běží a zombie přibývají. Hráč najde domov,
vejde do něj a zabarikáduje se. Potom vyráží do okolních domů, garáží a sklepů, otevírá dveře,
prohledává skříňky a bedny a nese úlovek domů. Cítí napětí z toho, co je za zavřenými dveřmi a kolik hluku
smí udělat, a úlevu, když za sebou doma zavře. Jde o lidskou hodnotu **bezpečí, které si vybojuju sám**
(pilíř 3). Je to poprvé, kdy jde celá otázka pilotu („utíkat, schovat se, vrátit se domů s lootem“) zahrát
v jednom běhu.

## 3. Pravidla

Řez rozsahu (rozhodnutí designéra): **vstoupit jde do každé budovy**, kterou `BuildingPlan` nepovažuje za kulisu
(pravidlo 10 `interiery.md`). Výběr jen některých budov by nic neušetřil, protože kód životního cyklu je
stejný pro tři budovy i pro tři sta. Cenu drží `tune_interior_max` a poloměr vzniku. Když neprojde výkon
(pravidlo 30), řeže se podle pořadí v kap. 7. Nábytek z 0.0.5b je jen v domově a ostatní místnosti mají
jen kontejnery. Pořadí kousků odpovídá pořadí, v jakém je režisér hraje (kap. 7).

### A. Hra startuje do pilotu (kousek 1)

1. `run/main_scene` je scéna pilotu (`city_spread.tscn`, `spread_mode`). Hřiště a aréna zůstávají
   dostupné přes F6 (jen debug) a pro boty. Test: hlavní scéna v `project.godot`.
2. Každé spuštění bez zadaného seedu vezme nový seed (čerstvé město, jak chce 0.1.0). Zadaný seed (F1 / argument)
   má přednost. Seed je vidět jako dnes.
3. `tools/hraj.py` i `tools/run_godot.py` bez parametrů spouštějí pilot.

### B. Budovy ve městě jsou průchozí (kousek 1)

4. Životní cyklus interiérů platí ve městě beze změny podle `interiery.md` pravidel 40–46: vznik v okruhu
   `tune_interior_spawn_radius` od vstupních dveří, zánik za `tune_interior_drop_radius`, nejvýš
   `tune_interior_max` současně, stavba rozložená po snímcích. Test „vznik a zánik s hysterezí“ na plánu města.
5. Při vzniku interiéru zmizí budova ze sloučené sítě dlaždice (id budovy v UV2, shader zahodí její
   fragmenty) a její kolize v dlaždici se vypne. Zapne se kolize skořepiny (pravidlo 43). Při zániku se
   všechno vrátí. Test: po vzniku a zániku má dlaždice stejnou kolizi jako před nimi.
6. Navigační síť interiéru se na síť ulice napojí odkazem ve vstupních dveřích (pravidlo 28). Zombie v CHASE
   jde za hráčem dovnitř i do patra (pravidlo 29). Bez interiéru žádný odkaz není a zombie zůstane u zdi.
7. Zombie, která zůstala v interiéru za `tune_interior_drop_radius`, není v CHASE ani SEARCH a hráč ji
   `tune_interior_evict_s` nevidí, se přesune před nejbližší vstupní dveře budovy (mimo dohled, princip 10).
   Interiér pak smí zaniknout. Takto se uzavírá díra po pravidle 44, kterou slíbilo 0.0.5b. Test: interiér
   se zombií ve WANDER zanikne nejpozději do `tune_interior_evict_s` + 1 s.
8. Budovy, které jsou kulisa (pravidlo 10), zůstávají plné kvádry bez dveří. Popisek u nich nevzniká.
9. Zamčené dveře a páčení beze změny (`interiery.md` 3.3, `tune_flat_locked_share`, `tune_other_locked_share`).
   Každá budova, která není kulisa, má aspoň jedny vstupní dveře, které jdou otevřít nebo vypáčit.
10. Stav dveří, výdrž barikád, poloha tlačeného nábytku, prohledané kontejnery a položené předměty drží
    `BuildingDiff` (pravidlo 46, `domov.md` 4 a 20, `loot.md` 9). Test „zahodit, vytvořit, stejný stav“
    přidá kontejner a položený předmět.

### C. Domov (kousek 2)

11. Domov je budova `home_id` ze `SeedReport` (obytný typ, `CityPlan.DWELLING_TYPES`). Je ve skupině
    `safe_home`, nikdy nezaniká a do `tune_interior_max` se nepočítá (pravidlo 45).
12. **Byt domova** tvoří místnosti přízemí domovské budovy. U rodinného domu je to celé přízemí, u bytového
    domu a paneláku místnosti přízemí kromě chodby a schodiště. Vstupní dveře bytu nejsou nikdy zamčené.
13. Byt domova má vždy **dva východy**: vstupní dveře a zadní dveře, nebo okno v přízemí na protější
    straně (`domov.md` 38). Když je generátor nedá, `BuildingPlan` přidá zadní dveře do vnější zdi
    nejdál od vstupu (stejný mechanismus jako `BACK_DOORS` v testovací ulici). Test na 24 seedech.
14. Vybavení bytu: skříň (`Pushable`, ≥ 50 kg) a stůl (`stul.tres`) v místnosti u vstupu, kladivo, nůž,
    pánev a kohoutek (`water_tap`, `WaterSupply.is_on` beze změny) v jiné místnosti. Prkna v bytě nejsou
    (`start_a_finale` 5). Kladivo už neleží u dveří na ulici (log 373 je tím splněný).
15. Barikády, bouchání, úzká místa a tlačení platí v domově beze změny podle `domov.md` 1–36. Barikádovat
    jde kdekoli (`domov.md` 37), i v cizí budově.
16. V domovské budově se nespawnuje (`sireni.md` 22). Zombie dovnitř přijde jen za hráčem nebo přes
    povolený otvor.
17. Scénář F6 „domov“ na testovací ulici a plán `docs/levels/domov_byt.json` zůstávají pro boty D1–D6.
    Ve městě se domov generuje a `domov_byt.json` slouží jen jako vzor pravidel 13 a 14.

### D. Prozkoumávání a loot (kousek 3)

18. Kontejnery vznikají s interiérem na `Room.loot_anchors` (u zdi, mimo dveřní otvor a schodiště)
    podle typu budovy:

    | Typ budovy | Kontejnery |
    |---|---|
    | `panelak`, `bytovy_dum`, `bytovy_dum_maly` | `skrinka` `tune_flat_cupboards` na byt (místnost mimo chodbu); s podílem `tune_cellar_share` `sklep_bedna` 1–2 v místnosti přízemí u schodiště („sklep“) |
    | `rodinny_dum` | `skrinka` 1–2; s podílem `tune_cellar_share` `sklep_bedna` 1 |
    | `garaz_vedlejsi` | `garaz_police` 1 |
    | `jina` | `obchod_police` 1–2 (zjevně prázdné) v největší místnosti, `sklad` 1 v nejmenší zadní místnosti |
    | `velka_jina` | `sklad` 1–2 |
    | `kostel` | nic |

19. Počet kontejnerů v budově a jejich `container_id` = `"<building_id>:<room_id>:<index>"` jsou
    deterministická funkce seedu. Obsah určuje `LootRules.roll` beze změny (`loot.md` 16). Test: stejný seed,
    stejné kontejnery i obsah po zániku a novém vzniku.
20. `kryt_co` je ve výřezu právě `tune_shelter_count` krát, ve „sklepě“ budov typu `panelak` nebo
    `velka_jina`. Vybírá je `SeedReport` (deterministicky, mimo domov, výdejnu a startovní zónu).
21. Na `tune_car_trunk_share` zaparkovaných aut je `auto_kufr`. Je to jediný loot na ulici.
22. `richness` počítá vzdálenost od dveří domova a stav zóny, ve které kontejner leží (`loot.md` 17–18).
    `richness_at` bere id zóny jako `StringName` (`z_<c>_<r>`), stejně jako šíření. Padlá zóna dává 0.
23. Platí `loot.md` 20: očekávaný počet užitečných předmětů ve výřezu je nejvýš polovina počtu kontejnerů.
    Statistický test přes 24 seedů se počítá z plánu města, bez scény.
24. Kontejner za zamčenými dveřmi (`behind_lock`) má `richness` × `tune_locked_bonus`. Páčení se tak vyplatí
    a stojí hluk (`tune_pry_noise_radius`).
25. **Výdejna** (`start_a_finale` 20–24) má pulty uvnitř své budovy, v místnosti přízemí nejblíž vstupu.
    Vstupní dveře výdejny nejsou zamčené. Po zavření jsou dveře v `BuildingDiff` ve stavu BROKEN a pulty
    jsou prázdné (pravidlo 24 tamtéž, jen místo tmavého kvádru). Spawn uvnitř je zakázaný jako dnes.

### E. Rezidenti v budovách (kousek 4, P2, škrtá se první)

26. Při vzniku interiéru mimo domov a výdejnu vznikne s pravděpodobností `tune_resident_chance × míra
    nákazy zóny` jedna zombie v náhodné místnosti, která není chodba. Je ve WANDER a v klidu.
    Počítá se do limitu populace šíření (`sireni.md`), nikdy ho nepřekročí.
27. Rezident zaniká s interiérem jen v klidu (pravidlo 7). Když je vzbuzený, interiér drží (pravidlo 44).
    Stejná budova ho po novém vzniku znovu nedostane, když ho hráč zabil (zapíše se do `BuildingDiff`).

### F. Měření a výkon (každý kousek)

28. RunRecorder zapisuje navíc: počet navštívených budov mimo domov, počet vstupů do domova, prohledané
    kontejnery podle typu budovy, počet páčení (dokončených / přerušených) a honičky, které skončily
    v budově (hráč uvnitř, zombie ztratila stopu).
29. F3 ukazuje počet živých interiérů, jejich frontu stavby a id budovy pod kurzorem.
30. **Brána výkonu I5** (měří se výhradně se zámkem, 3 seedy, bot obchází 10 budov a vrací se domů):
    - žádný snímek nad 16,6 ms, který způsobil vznik nebo zánik interiéru,
    - 1 % low nejvýš o 5 % horší než stejný bot na stejných seedech bez interiérů (nezávislý dluh BUG-37
      se měří zvlášť a tuhle bránu neblokuje),
    - paměť nejvýš +100 MB při `tune_interior_max` interiérech, interiér nejvýš 6 draw calls.

## 4. Laditelná čísla

Pravidla 4–9 používají čísla z `interiery.md` kap. 4 (`tune_interior_spawn_radius` 25 m,
`tune_interior_drop_radius` 40 m, `tune_interior_max` 8, `tune_interior_build_budget_ms` 2,0, zámky a
páčení). Ve městě poprvé vznikají v kódu na uzlu `Interiors`, výchozí hodnoty se nemění.
Nová čísla jsou na uzlu `Interiors` (skupina `tunable`), čísla lootu na uzlu, který kontejnery města
rozmisťuje (název volí programátor, skupina `tunable`).

| Název | Výchozí | Jednotka | Rozmezí | Co se stane, když zvětším |
|---|---|---|---|---|
| `tune_interior_evict_s` | 5 | s | 2–20 | Zombie zůstávají v opuštěných budovách déle, interiéry déle drží paměť. |
| `tune_shelter_count` | 1 | ks | 0–3 | Víc krytů CO, bohatá výprava je dostupnější a méně vzácná. |
| `tune_car_trunk_share` | 0,3 | podíl | 0–0,6 | Víc lootu na ulici, méně důvodů lézt do budov. |
| `tune_cellar_share` | 0,6 | podíl | 0,2–1 | Víc obytných budov má sklep s bednou, prkna a voda jsou blíž. |
| `tune_flat_cupboards` | 1 | ks/byt | 0–2 | Víc skříněk v bytech, víc krátkých a levných zastávek. |
| `tune_locked_bonus` | 1,5 | × | 1–2,5 | Zamčené budovy jsou bohatší, páčení s hlukem se vyplatí víc. |
| `tune_resident_chance` | 0,4 | pravd. | 0–1 | Víc zombií za zavřenými dveřmi, prozkoumávání je napjatější a dražší. |

## 5. Mimo rozsah

- **Stavbař zombie a jiné finální modely**: proud postav (výjimka 2026-12-18). Pilot běží s kapslemi.
  Když bude stavbař hotový, nasadí ho proud postav bez změny logiky.
- **Nábytek a drobnosti v cizích budovách** (zbytek 0.0.5b): jen domov má skříň a stůl. Ostatní místnosti
  mají jen kontejnery. Jde o hustotu, ne o otázku pilotu.
- **Podzemí a skutečné sklepy**: „sklep“ je označená místnost v přízemí.
- **Popelnice na dvorech, chaty, obchodování, výroba, hlad** (`loot.md` 5, GDD „Co NEDĚLÁME“).
- **Nová grafika** (pravidlo „nejdřív zábava“). Skořepiny, kontejnery i nábytek jsou greybox.
- **Fronta ve městě (BUG-36) a výkon AI v honičce (BUG-37)** se opravují ve vlastních úkolech. Tady se jen
  měří, aby je interiéry nezhoršily.
- **Víc domovů, přestěhování, co-op**: 0.2.0.

## 6. Jak poznáme, že je to zábavné

Otázka pilotu: „Je zábavné utíkat před rychlou zombií, schovávat se a vracet se domů s lootem?“

1. V prvním běhu hráč do 5 minut sám vejde do domova a aspoň jednou za sebou zavře nebo zabarikáduje
   (RunRecorder: vstup do domova, `door_state_changed`).
2. Během běhu navštíví aspoň 3 budovy mimo domov a aspoň jednou donese domů předmět, pro který šel.
   V F2 nebo nahlas řekne proč („šel jsem pro prkna do garáže“).
3. Aspoň jedna honička skončí v budově: hráč vběhne dovnitř, zavře, schová se nebo odejde druhým východem
   a zombie ztratí stopu (RunRecorder, pravidlo 28).
4. Hráč aspoň jednou odloží páčení nebo prohledávání kvůli hluku, nebo páčí a v poznámce zváží riziko.
   Verdikt má znít „tohle je pilot“, ne „tohle je aréna s domy“.

## 7. Kompromisy a nejlevnější test

**Emoce a hodnota** (experience-engine, pravidlo 1): napětí za zavřenými dveřmi, úleva doma, hodnota
„bezpečí, které jsem si vybojoval“. Bez průchozích budov a domova to město nedá. Režisér to ve městě
nemohl zahrát, a proto viděl „arénu“.

**Co to stojí** (pravidlo 2):
- Vývoj ~4–6 kol týmu (asi 4 dny). 0.1.0 se posune asi o týden. Kód interiérů, domova i lootu existuje,
  nové je napojení na město.
- Výkon je hlavní riziko. Město už teď nedrží 1 % low 120 (BUG-37) a interiéry přidávají draw calls a
  navigační odkazy. Brána 30 proto měří přírůstek, ne absolutní číslo.
- Složitost pro hráče roste málo. Ovládání (E, páčení, tlačení, kladivo) zná z testovací ulice.
- Vazby: šíření (spawn, populace), finále (výdejna, start, kladivo), záznam pokusů, F6 scénáře, boti D1–D6.
  Známá chyba BUG-41 (náraz ve tmě u kontejnerů) se v tmavých interiérech projeví častěji, QA ji ověří
  v kousku 3.

**Kousky v pořadí hraní** (po každém hraje režisér, `co_zkusit.md` max 6 bodů):

| Kousek | Obsah | Odhad | Co ověří |
|---|---|---|---|
| 1 | Pravidla 1–10: hra startuje do města, do budov jde vejít, zombie jde za hráčem dovnitř | 2 kola | „Můžu do domů, zombie za mnou“ |
| 2 | Pravidla 11–17: domov v bytě, dva východy, barikády, kladivo, kohoutek | 1–2 kola | „Doma se zabarikáduju“ |
| 3 | Pravidla 18–25 a 28: loot v budovách a autech, výdejna uvnitř | 1–2 kola | Celá otázka pilotu |
| 4 | Pravidla 26–27: rezidenti (P2) | 1 kolo | Napětí za dveřmi |

Brána 30 a pravidlo 29 se ověřují v každém kousku.

**Pořadí řezu**, když se to nestíhá nebo neprojde brána 30: (1) rezidenti (kousek 4), (2) `kryt_co` a
`auto_kufr`, (3) `tune_interior_max` 8 → 4 a poloměr vzniku 25 → 18 m, (4) průchozí jsou jen budovy do
`tune_opportunity_max_dist` od trasy start–domov–výdejna, ostatní mají zamčené dveře, které nejdou
vypáčit. Nikdy se neřeže: domov (pravidla 11–16), zombie za hráčem dovnitř (6), dva východy domova (13).

**Nejlevnější test** (pravidlo 5): už po kousku 1, bez lootu. Bot na 3 seedech vejde do 10 budov a projde
bránou 30. Pak režisér 5 minut hraje jen „najdi domov a schovej se před honičkou v nějakém domě“. Když
honička přes budovu nebaví, loot to nespraví a vrací se to k `interiery.md` a `telo_a_utek.md`.

## 8. Otevřené otázky pro režiséra

1. **Rezidenti za zavřenými dveřmi** (zombie, která už v budově je): mají být v prvním hraní pilotu, nebo
   až potom, co si zkusíš prázdné budovy? Doporučuji až potom (kousek 4). Prozkoumávání pak strašíš
   jen hlukem, který způsobíš sám.
2. **Když nevyjde výkon**: je pro tebe důležitější „vejdu do každého domu“ (menší okruh, domy se otevírají
   těsně před tebou), nebo plynulost (průchozí jsou jen domy podél tvé trasy)? Doporučuji první variantu.
3. **Stavbař**: chceš ho v pilotu vidět hned, jak bude hotový, i když ostatní zombie zůstanou kapsle?
   Nebo až do 0.1.0, aby vzhled nemíchal verdikt o zábavě? Doporučuji až po verdiktu 0.1.0.

Rozhodnuto bez režiséra (zapíše producent do logu): hlavní scéna = pilot, hřiště přes F6 (pravidlo 1),
nový seed při každém spuštění (2), byt domova = přízemí domovské budovy (12), „sklep“ = místnost
v přízemí (18), brána výkonu měří přírůstek proti BUG-37 (30), zařazení jako 0.0.12 před 0.1.0.

## Soulad s knihami

| Princip / doporučení | Jak ho plní |
|---|---|
| Princip 1, emoce a lidská hodnota (experience-engine 1) | Kap. 2 a 7: napětí za dveřmi, úleva doma, bezpečí vybojované vlastníma rukama. |
| Princip 2, očekávání, a 22, playtest s očekáváním | Kap. 6 předem říká, co má režisér udělat a říct. Kritéria měří RunRecorder (pravidlo 28). |
| Princip 9, strukturovaná nepředvídatelnost | Loot podle typu budovy (čitelné: garáž = nářadí) a seedu (která garáž je plná, se nedá naučit). Rezidenti podle zóny. |
| Princip 10, podvádí jen mimo dohled | Přesun zombie z opuštěného interiéru (7) a zavření výdejny (25) jen mimo záběr. |
| Princip 16, střídání intenzity | Domov je klidný prostor, ulice a cizí budovy jsou napětí. Výprava a návrat tvoří rytmus. |
| Princip 17, příběh ze systémů | Žádný skript. Domov, loot i zombie vznikají ze seedu, šíření a hluku. |
| Princip 19, jádro první | Milník nic nepřidává, jen dává do města jádro, které už existuje. |
| Princip 20, kousek = jedna otázka, nejlevnější test (experience-engine 5) | Kap. 7: kousky s jednou otázkou, první test bez lootu. |
| Principy 26 a 27, hluk po průchodech a sdílení cest | Interiér se napojuje na síť ulice dveřmi (6). Sluch po průchodech ze `zivy_svet.md` funguje i v budovách. Cenu drží `tune_interior_max` (4, 30). |
| Plán z knih ř. 75, mapa otevřenosti a trasa start → domov | Částečně: pořadí řezu (4) chrání trasu start–domov–výdejna. Celá mapa otevřenosti zůstává v `/level`. |
| Plán z knih ř. 96, loot čitelný z 14 m | Vědomě odloženo. Kontejnery jsou greybox s popiskem `E` (`loot.md` 32) a čitelnost se ověří v playtestu 0.1.0. Důvod: pravidlo „nejdřív zábava“. |
| Plán z knih ř. 136 a 163, cizí hráč před koncem 0.1.0 | Mimo tento milník. Až bude pilot hratelný, je to první vhodná chvíle. |
