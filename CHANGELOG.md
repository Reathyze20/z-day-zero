# Changelog

Formát podle [Keep a Changelog](https://keepachangelog.com/cs/1.1.0/),
verzování podle [SemVer](https://semver.org/lang/cs/).

## [Unreleased]

### 0.0.12 Pilot ve městě – kousek 1
- Hra startuje do pilotu: hlavní scéna je město se šířením (`city_spread.tscn`) a každé spuštění bez seedu má nový seed; zadaný seed (F1, `--seed=`) má přednost. `tools/hraj.py` a `tools/run_godot.py` bez parametrů spouštějí pilot.
- F6 v pilotu: klávesa 9 = hřiště, 0 = aréna se scénáři proměny.
- Boti, měření výkonu a kouřové testy šíření si pevný seed CZ-7K3QX připnou samy (`CityLevel.pin_tool_seed`); kouřový test má navíc běh „hřiště“.
- `tools/hraj.py` před spuštěním přeimportuje projekt (zastaralá mezipaměť tříd po sloučení větví).
- Zvuk hry je zatím vypnutý (zástupné zvuky po prvním hraní pilotu nevyhověly); zapíná se v F1 `SoundScape.tune_audio_on` = 1.
- Základ interiérů ve městě: dlaždice města umí skrýt jednotlivou budovu (shader podle id v UV2) a vypnout její kolizi; čistá logika vzniku a zániku interiérů (hystereze 25/40 m, nejvýš 8, domov mimo limit, vystěhování klidných zombie) s testy.
- Interiéry ve městě (pravidla 4–8, 10): do každé budovy kromě kulis jde vejít. Interiér vzniká do 25 m od vstupních dveří a zaniká za 40 m, nejvýš 8 najednou (domov mimo limit a nezaniká), staví se po snímcích (`tune_interior_build_budget_ms`). Skořepina má barvu budovy z města, budova v dlaždici zmizí a vypne se její kolize; zánik vše vrátí. Zombie, která zůstala v opuštěném interiéru a není v honičce, se po `tune_interior_evict_s` s mimo dohled přesune před dveře. Stav dveří, barikád, nábytku, kontejnerů a položených předmětů přežije zánik a nový vznik (`BuildingDiff`). Uzly `Interiors` (F1) a `CityInteriors` v `city_spread.tscn`.
- Vznik interiéru neškube: stavba jde po malých krocích (zeď, dveře, podlahy, navigace patra) a plán interiéru se počítá ve vlákně; nejhorší snímek stavby klesl z ~13 ms na ~2,5 ms.
- Test pravidla 9: každá budova města, která není kulisa, má použitelné vstupní dveře.
- Záznam pokusů ve městě (pravidlo 28, část): vstupy do budov (`building_visit`, domov a první návštěva zvlášť) a honičky, které skončily ztrátou stopy s hráčem v budově (`chase_end_inside`).
- F3 ve městě (pravidlo 29): počet živých interiérů, fronta stavby, čas stavby a id budovy pod kurzorem.

### Způsob práce
- `exp/pilot` (0.0.3–0.0.11) sloučen do `main`; sloučené worktree smazány.
- CLAUDE.md: jedna session = jedno téma, nejvýš 2 souběžné proudy (hra + postavy).
- Příkaz `/hraj`: spustí aktuální build z `main` a ukáže, co zkusit.

### 0.0.11 Živý svět – levné okolí (část D)
- Auto s alarmem (`AlarmCar`, greybox kvádr s blikající oranžovou plochou): spustí ho pád zombie (`zombie_fell`), sražení ranou (`zombie_tripped`) nebo pád ze šplhu v dosahu `tune_alarm_trigger_radius` od karoserie. Pak `tune_alarm_time` s pulsy hluku typu WORLD (`tune_alarm_noise` m každých `tune_alarm_pulse` s), zvuk `tmp_car_alarm`; potom umlkne. Hluk okolí nikdy nespustí CHASE (pravidlo 15, test).
- Pes (`DogSpot`, greybox kapsle): štěká `tune_dog_bark_time` s, když se v `tune_dog_trigger_radius` m hýbe zombie nebo neplížící se hráč; hluk `tune_dog_noise` m, po sérii `tune_dog_cooldown` s pauza, po `tune_dog_max_series` sériích zmizí. Zvuk `tmp_dog_bark`.
- Signály `Events.alarm_started(at)` a `Events.dog_barked(at, series)`, záznam pokusu `alarm_started` a `dog_barked`, souhrn „Levné okolí“ v `export_runs --analyze`.
- Oprava BUG-46: pes se v městě nestavěl (plot do 15 m od trasy tam není). `SpotPicker` má záložní místo na dvoře obytné budovy (rodinný a bytový dům, ne panelák) 2 až 6 m od skutečné trasy, 1,6 m od zdi, mimo budovy, silnice a kvádry; pes je v 54 z 60 seedů (dřív v 0 ze 17). Kontrola nad skutečnými plány: `tests/dog_scan.gd`.
- Oprava BUG-45: záznam Živého světa po F4 odpojí posluchače starého záznamníku (dřív SCRIPT ERROR při každém strhnutí a pádu).
- Pilotní město: `SpotPicker` vybere z plánu až 2 auta u přímé trasy start–domov (≥ 25 m od startu) a 1 psa za plotem u trasy; místa jsou i markery `alarm auta` a `pes` v plánu `docs/levels/seed_*.json`.
### 0.0.11 Živý svět – vnímání
- Režim viditelnosti `tune_view_mode` na hráči: 0 = zorné pole (výchozí), 1 = normální viditelnost, kdy se postavy mimo zorné pole kreslí jako tmavá silueta (`tune_view_silhouette_luma`, `tune_view_silhouette_alpha`) bez štítku a záblesku. Průhled budov a ztmavení platí dál. Presety `viditelnost_p1.json` / `viditelnost_p2.json` pro srovnání naslepo, v F1 na vlastním řádku.
- Zombie slyší hluk z jiné místnosti nebo zvenku po průchodech (dveře, okna, schodiště): vzdálenost se měří po cestě přes průchody, zavřený nebo zatlučený průchod (i neporušené okno) zkracuje dosah (`tune_hear_closed_passage_factor`), prostor bez průchodu neslyší. Zombie jde k průchodu a poslouchá u něj. Nedosažitelný průchod znovu nehledá po dobu `tune_unreachable_retry_s` nebo do změny světa. Záznam pokusu má události `noise_via_passage` a `unreach_repeat`, souhrn `export_runs --analyze` ukáže počet opakovaných hledání nedosažitelného cíle (cíl 0).
### 0.0.11 Živý svět – podráždění
- Podráždění zombie (zivy_svet.md B, pravidla 9–17): úroveň 0–2 vedle `lure_source`. První hluk nebo světlo = dnešní zaražení, druhý v okně `tune_irritation_window` (v zóně NERVOUS/CHAOS × `tune_irritation_zone_factor`) = podrážděné INVESTIGATE bez zaražení (STARTLE, důvod `IRRITATED`, `tune_irritated_speed`, `tune_irritated_turn_speed`) na `tune_irritation_hold`. Podrážděnou rozhoní krok hráče do `tune_irritated_step_chase_range`; hluk zombie ani světlo CHASE nespustí. Úroveň je v F3, nuluje se ve WANDER.
- Strhnutí nejbližší sousedky (C, pravidla 18, 19, 22): běžící zombie v CHASE (`tune_pull_min_speed`) jednou za honičku strhne nejbližší klidnou zombii do `tune_pull_radius` s volným výhledem; ta po `tune_pull_delay_min`–`_max` jde podrážděná (důvod `PULLED`) tam, kam běžící míří, a sama nestrhává (jen 1 skok).
- Měření (F): signály `Events.zombie_irritated` a `zombie_pulled`, události `irritated` a `pulled` v záznamu, souhrn `export_runs --analyze` ukáže podráždění na úroveň 2, podráždění až do honu (CHASE do 15 s), strhnutí a nejdelší řetěz.
### 0.0.11 Živý svět – tělo
- Pád o zeď a roh: honící zombie při rychlosti od `tune_wall_fall_min_speed` může při dotyku zdi nebo ostré zatáčce u zdi upadnout (šance podle rychlosti, úhlu a hloučku, nejvýš `tune_wall_fall_max_chance`, cooldown zombie i globální, výjimky pravidla 5). Leží `tune_wall_fall_lie`, dělá hluk pro ostatní zombie a tupý zvuk `tmp_zombie_fall`. Logika `FallLogic` s testy.
- Zakopnutí o ležící zombii (zapotácení, výjimečně pád) a odstrčení zablokované zombie v hloučku (zakývání a krátký boční posun). Logika `BodyContact` s testy, stav drží komponenta `zombie_live_body.gd`.
- Měření: signály `zombie_fell`, `zombie_body_tripped`, `zombie_shoved` v `Events`, záznam pokusu je zapisuje a `export_runs --analyze` vypíše pády celkem, podle příčiny, z plotu a ve výhledu.
- Scénář F6 „Živý roh“ (klávesa -): aréna s rohem budovy, hlouček 6 zombií, nízký plot, auto s alarmem podél východní zdi hned za rohem a pes za plotem (markery `CarSpot` a `DogSpot`). F4 ho načte znovu.
- 17 nových `tune_wall_fall_*`, `tune_body_trip_*` a `tune_shove_*` v panelu F1.

### Ladění
- Srovnání pohybu naslepo: tlačítka P1 / P2 v panelu F1 přepínají mezi současným pohybem a variantou „dva převody“ (chůze, běh, schéma sprintu, cena ohlédnutí, rozjezd). Záznam pokusu nese nové klíče pohybu. Nové schéma sprintu 2 (jen držený Shift = běh, bez sprintu) podle režiséra. Srovnání pravidla 103 skončilo, 103 zůstává zapnuté.

### Opraveno
- BUG-42: evakuace, pojistka první proměny a výběr výdejny počítají v čase osy (`SpreadModel.axis_time`), takže při presetu města (rychlost šíření 2,0) jdou souběžně s dnem a nocí. Dřív přišla pojistka evakuace až v reálných 18 min.

### Oblouk běhu (0.0.10, kolo G)
- `python tools/sim_arc.py` (`game/tools/sim_arc.gd`) měří na městě po seedech milníky oblouku proti tabulce G; `ArcLogic` (milníky, očekávané OPEN a DEPARTED) a `test_arc.gd` hlídají oblouk na mřížce 2 × 2. Výchozí čísla se nemění, nálezy jsou v `docs/playtests/oblouk_0.0.10.md`.

### První proměna ve městě (0.0.10, kolo H)
- Soused s kousačem stojí na trase start → domov (`tune_first_turn_route_frac`), proměna se spustí při nervozitě startovní zóny a spouštěči 0.0.3c, nejpozději po `tune_first_turn_timeout_s` mimo dohled; soused i kousač se poté počítají do hustoty zóny (`SpreadDirector.adopt/unadopt`). Oprava pádu `ViewField._restore` na uvolněném uzlu.
### 0.0.10 Evakuace a konec (start_a_finale.md, pravidla 25–32)

- Shromaždiště: město vybere jeden průchod v zátarasu ve vzdálenosti `tune_evac_min_dist` 150 až `tune_evac_max_dist` 300 m od domova (`EvacGate`, `FinaleLogic.pick_evac_gate`), vyřízne v zátarasu mezeru a zapíše místo „evakuace“ do mapy a popisku.
- Uzel `Evacuation` (skupiny `tunable`, `evacuation`): automat ANNOUNCED → OPEN → DEPARTED (`FinaleLogic.evac_next`, testy). Otevře se za úsvitu, nejpozději v `tune_evac_open_latest_s` 1080 s, a odjede po `tune_evac_wait_s` 150 s. Za soumraku se ohlásí rozhlasem (pr. 13).
- OPEN: reflektor jako greybox stožár s emisní hlavicí, bez světla. K tomu zvuk `tmp_evac_idle` ze směru reflektoru (procedurální `Synth`), hlášení `evakuace_probiha` a bezpečný okruh `tune_evac_clear_radius` 25 m (`SafeAreas`, platí jako domov). Vstup do mezery ukončí běh výsledkem Evakuován (`Outcome.EVACUATED`, přidaný na konec výčtu).
- DEPARTED: zvuk `tmp_evac_depart` v celém výřezu a kvádr, který zavře průchod. `SpreadDirector.mute()` umlčí rozhlas.
- Konečná obrazovka (Evakuován / Kousnut / Zůstal ve městě) ukazuje seed, dobu běhu, jestli hráč byl ve výdejně a jestli frontu přečkal doma. Tlačítka „Další seed“ a „Znovu stejný seed“. Souhrn jde přes `Events.run_summary` do záznamu pokusu (řádek `summary`).
- `Events.finale_caption` je zrušený i s posluchačem v `start_intro.gd` (neměl emitenta). Baseline `[zdz-arch]` je utažená.
- Ladění: scénář F6 č. 8 „Evakuace“ (úsvit, otevřené shromaždiště, hráč 6 m před mezerou). Kouřový test `--smoke-evac` projde celou cestu až ke konečné obrazovce.

### Změněno (úklid kódu, krok 1: typy místo textových volání)
- Úklid krok 1b: textová volání (`.call`, `has_method`, `.get/.set`) nahrazena `class_name` + `as` + přímým voláním v budovách, scénářích a úrovních, kořisti, utilitách, kameře, výhledu, zvuku, potřebách a záznamu pokusů. Nová `class_name`: `OpeningBarricade`, `WindowPane`, `WindowCurtain`, `OpeningDebug`, `BarricadeRules`, `DoorRules`, `InteriorsRules`, `BuildingDiff`, `LightWindow`, `DebugOverlay`, `PickupItem`, `Neighbour`, `TurnScenario`, `ScenarioMenu`, `CityLevel`, `CityOverlay`, `Playground`, `MovementPlayground`, `SpreadScenarios`, `StartCivilians`, `Dispensary`, `RunRecorder`, `ZombieArena`, `SireniPlocha`, `UtilityGenerator`, `PlayerBreath`. Dluh `dynamic-call` 176 → 44 (zbývá jen `zombie`, `melee`, `spread_director`), `untyped` a `parent-path` 0. Bez změny chování, bez změny `tune_*`.

- `zombie.gd`, `melee.gd` a `spread_director.gd` mají `class_name` (`Zombie`, `PlayerMelee`, `SpreadDirector`). `PlayerMelee` kvůli konstantě `Melee` (preload `melee_logic.gd`) v jiných skriptech.
- Volání `.call("…")`, `has_method` a `.get/.set` na těchto třídách a na `Player` jsou přímá, přes `as`. Chování se nemění. Dluh strážce `[zdz-arch]` 369 → 269 (`dynamic-call` 276 → 176), baseline utažena.

### Architektura: strážce `[zdz-arch]` a pravidla

- `docs/architektura.md`: mapa systémů (kdo vysílá, kdo poslouchá, kdo vlastní stav), 15 pravidel s důvodem a zdrojem, checklist „Jak přidat novou funkci“ a návrh pořadí úklidu dluhu (zombie.gd, melee, spread_director) ke schválení.
- `tools/check_architecture.py` (strážce `[zdz-arch]`, spouští ho `run_tests.py`): hlídá typy, soubory nad 600 ř., cesty `../` stromem, `Input.` mimo vstupní vrstvu, dotazy na skupiny hráče a zombie, volání metod textem, nové autoloady a signály v Events bez emitenta. Ráčna: starý dluh v `tools/architecture_baseline.json` (369 položek v 53 souborech) nesmí růst, `--update-baseline` jen utahuje, výjimka `# arch-ok: <důvod>`. 22 testů v `tools/tests/test_check_architecture.py`.
- Agenti `gameplay-programmer` a `qa-tester` a `CLAUDE.md` odkazují na `docs/architektura.md` a `[zdz-arch]`.
- Nalezeno: signál `Events.finale_caption` má posluchače (`start_intro.gd`), ale nikdo ho nevysílá.
- Úklid krok 2: hráče a zombie hledá jedno místo, `scripts/level/actors.gd` (`Actors.players/zombies/nearest_player/nearest_player_distance/first_player`, čistá logika `nearest_index/nearest_distance`, 3 testy v `test_actors.gd`). Přepsáno 33 souborů, dotazy na skupiny 53 → 0. Strážce povolí dotazy jen v `actors.gd`. Bez změny chování, kromě dvou míst, kde se místo prvního hráče bere nejbližší (ladicí zombie v aréně, záložní zdroj hluku generátoru); s jedním hráčem je to totéž.

### Pilot: živost z knih, body 1 a 2 (zivost_z_knih.md)

- Viditelné vzdání hledání: po `SEARCH_EXPIRED` zombie `tune_giveup_time` (1,2 s) stojí, otočí hlavu o `tune_giveup_head_sweep` (60°) a vzdychne (stávající growl, signál `Events.zombie_gave_up` jako háček). Během vzdání normálně vnímá. F3: „VZDÁVÁ“.
- Hledání v okruhu kolem hluku: zombie se u hluku zastaví v bodě na navmesh v disku kolem vnímaného cíle (`tune_noise_stop_radius` 3,0, `_min` 0,6, `_ref` 8, `tune_noise_shrink` 0,65, `tune_noise_repeat_window` 12). Silnější a opakovaný hluk okruh zmenšuje, odchylka ≤ 4 m. Nová čistá logika `noise_stop_logic.gd`, testy `test_noise_stop.gd`.
- Napětí z vnímajících zombií jen pro tým: nová `tension_logic.gd` (váha podle stavu INVESTIGATE/SEARCH/CHASE, vzdálenosti a zdi, nejvýš `tune_aware_max_count` zombií, vyhlazení `tune_tension_attack`/`_release`), `tune_aware_range` na SpreadDirector, signály `Events.tension_changed` a `tension_sampled`, řádek ve F3 a řádek `tension` v záznamu pokusů. Hráči se nic neukazuje ani nepouští, zombie ani režiséra neovlivňuje.
- Police doma (greybox): `HomeStash` u domova; předmět položený (G) do `tune_stash_home_radius` (5 m) skončí na prvním volném slotu mřížky (`tune_stash_slots` 24), zvednutí slot uvolní, přebytek jen v počtu (štítek „Police n/24“). Logika `stash_logic.gd`. Trvalost přes BuildingDiff zatím ne.

### Added
- Zvuky proudu v bytě (procedurální, `Synth`): šustění závěsu, dutý náraz a drnčení ve tmě. Slyší je jen hráč, hluk pro zombie se nemění.
- Scénář F6 „Proud padá“ (klávesa 0, desátý): testovací byt v noci, hráč uvnitř, síť zhasne za 60 s (posledních 8 s bliká), závěs v oknech, agregát, skříně k nárazu ve tmě, venku dvě zombie. F4 ho načte znovu. Scéna `building/proud_byt.tscn`, `UtilityDirector.schedule_blackout`, `UtilityState.forced_phase` + test, smoke ho projíždí.
- Záznam pokusů: události `curtain` (zatažení/odhrnutí) a `dark_bump` (náraz ve tmě); souhrn `analyze_runs.py` je počítá.
- Náraz ve tmě (0.0.9b, pravidla 42–45): v interiéru v noci mimo světlo hráč při běhu, nebo při chůzi do věci mimo pohled, narazí do nábytku (hluk 14 m, bez pádu). `tune_dark_*` na hráči, `DarkBump` + testy.

### 0.0.9b Proud a voda

- `UtilityState` (čisté `static func`, 8 testů): proud bliká od `grid_p` 0,75, vypne se po pádu sousední zóny (+60 s) nebo vlastním pádu, voda vyschne dřív ve vyšších patrech (rezerva 240 s, 60 s za patro). Vše se počítá z modelu šíření, nic se neukládá.
- `UtilityDirector` (skupiny `tunable` a `utility_director`, `tune_power_flicker_p`, `tune_power_off_delay_s`, `tune_flicker_interval_s`, `tune_water_reserve_s`, `tune_water_floor_loss_s`, `tune_water_warn_s`, `tune_drip_interval_s`) vysílá `Events.power_phase_changed`, `water_changed`, `utility_cue`; řádky proudu a vody v F3 přes `SpreadDirector`. Uzel je ve scénách `city_spread` a `sireni_plocha`.
- Agregát (`GeneratorLogic` + `UtilityGenerator`, skupina `generator`): v domově greybox kvádr, `E` s kanystrem (držet) tankuje, `E` spouští a vypíná, vrací jen světlo (stropní světlo svítí i bez sítě), hluk startu a pulzy jako hluk hráče. `tune_gen_fuel_s` 240, `tune_gen_refuel_time` 3, `tune_refuel_noise` 3, `tune_gen_start_s` 2, `tune_gen_stop_s` 0,5, `tune_gen_start_noise` 28, `tune_gen_noise` 20, `tune_gen_noise_interval_s` 1,2 (na `UtilityDirector`).
- Závěs na oknech (`CurtainLogic` + `WindowCurtain`): držet `E` 1,5 s zakryje (pohyb ruší), stisk `E` odhrne za 0,2 s; zakryté okno nesvítí ven a blokuje zrak, hluk a vniknutí ne; stav v `BuildingDiff`. `tune_curtain_cover_s` 1,5, `tune_curtain_uncover_s` 0,2, `tune_curtain_noise` 1.
- `UtilityLight` (stropní světlo domova s vypínačem, bliká i ve dne, bez proudu E dá „nejde“) a `UtilityCue` (procedurální zvuky přes `Synth`: cvaknutí, kapka, vyprsknutí, hučení; žádná AI).
- Kohoutek bere vodu z `WaterSupply.is_on(zone, floor, run_time, ctx, forced)` podle patra hráče; syčí v posledních `tune_water_warn_s`, po vyschnutí kape. `tune_tap_off_time` zrušen (preset `default.json` upraven), místo něj `tap_always_on` pro scény bez šíření.
- Okno nesvítí bez proudu (nelíká).
- Simulace (`sim_spread`) vypisuje čas výpadku proudu a vyschnutí vody po patrech domova.

### 0.0.10 Start a finále
- Minimapa v rohu města se šířením (pravidlo 18a): okruh `tune_minimap_radius` (60 m), velikost `tune_minimap_size_px` (180), ulice, obrysy budov, hráč se směrem, sever podle kamery; domov a ohlášená místa jako značka, mimo okruh na okraji ve směru k nim; mimo město ji scéna nevytváří. Mapa M ukazuje polohu a směr hráče a názvy ulic (pravidlo 18); nikdy zombie, zóny, frontu, čas ani civilisty.
- Výdejna CO (pravidla 20–24): zónu s pádem nejblíž `tune_opportunity_close_target_s` (570 s) a budovu do `tune_opportunity_max_dist` (250 m) po trase vybere z předpovědi šíření `Dispensary`, místo jde do rozhlasu a na mapu; po hlášení `vydej` vzniknou 3 greybox pulty `vydej_co` s pevným obsahem (prkna, prkna, kladivo, baterie, voda), po pádu zóny zmizí (až neviděné), rozhlas řekne `vydej_konec`, v okně u budovy nevznikají zombie.
- Eskalace startovní zóny: greybox civilisté (kapsle) chodí po chodnících 30–60 m od startu, v nervozitě zrychlí a jdou od zdroje, v chaosu spustí jednorázovou sirénu (procedurální `Synth.siren_samples`) a běží ke dveřím nejbližší budovy mimo domov, kde zmizí (nebo po 5 s mimo záběr). Nové `tune_civilians_start`, `tune_civilian_walk_speed`, `tune_civilian_flee_speed`, `tune_siren_s` (0.0.10).
- „Ukončit běh“ z pauzy končí výsledkem `STAYED` („Zůstal ve městě") místo `DEAD`; záznam pokusů ho nepočítá jako smrt (0.0.10).
- Kladivo u dveří domova ve městě (město zatím nemá interiéry; prkna v bytě nejsou) (0.0.10).
- Mapa (M) a pauza (Esc): papírová mapa výřezu s domovem, značky míst až po hlášení rozhlasu, hráč při mapě stojí, chycení mapu zavře; pauza s „Pokračovat“ / „Ukončit běh“ (0.0.10).

- Start (A.3): `StartIntro` (titulek „Jdeš z práce domů.“ a nápověda „M – mapa“), `tune_intro_caption_s` 4, `tune_map_hint_s` 6; `FinaleLogic.intro_phase` + test. Akce `map` (M) a `pause_menu` (Esc) v `InputActions`, signály `finale_caption`, `map_toggled`, `place_announced`.
- Rozhlas (C): šablony `cviceni`, `vydej`, `evakuace`, `vydej_konec`, `evakuace_probiha`; `SpreadDirector.announce(kind, at)` a `set_place(key, label, at)` (fronta událostí čeká na mezeru, stavová hlášení při kolizi zahodí), `BroadcastLogic.fill_places` / `needs_places` / `next_event` + testy. Běh šíření se odvozuje z kódu města (`tune_seed` 0).
- Čistá logika finále `game/scripts/finale/finale_logic.gd` + `test_finale.gd` (6 testů): stav evakuace (svítání, `front_done`, pojistka), odjezd, výběr zóny a budovy výdejny, okno výdejny.

### Pilot: šíření ve městě (sireni.md kap. 15, BUG-36)

- Počet zombií podle plochy, ne podle zóny: v kruhu 50 m kolem hráče je v nervozitě 1, v chaosu 3 a v padlé zóně 5
  rezidentů (`tune_circle_*`) × zástavba f 0,5–1,5 z bytů na ha (`tune_ref_dwellings_ha` 20, `tune_density_min/_max`).
  Stejné číslo na zónách 200 m i 60 m. Kvóty kruhu největšími zbytky. F3 ukazuje f a číslo zóny.
- Fronta míří do zóny hráče (nejméně kroků grafu), dokud neprojde kolem něj. Zdroj vypuknutí není zóna startu
  ani domova. `front_at_street` = hlava ≤ `tune_front_pass_dist` (30 m) od hráče, průchod = potom dál než 50 m.
  `sim_spread --home` a milník „Fronta vstoupí do zóny domova“ (okno 12–18 min).
- Fronta chodí po ulicích: mezi zónami přes přechod (osa ulice na sdílené hraně, jinak střed hrany), v zóně
  hráče přes kotvu (bod ulice u dveří domova, jinak u hráče, do 30 m) a `tune_front_overshoot` (40 m) dál po
  téže ulici. Kotva se určí jednou při vstupu do zóny hráče, útěk ji nezmění. Do domova trasa nevede.
  F3 ukazuje kotvu (modrý sloup) a trasu hlavy (žlutá čára). F6 „fronta za 60 s“ dá hráče do domova.
- Měření šíření (pravidlo 58): F3 a záznam pokusů ukazují kotvu, nejbližší hlavu a člena fronty a průměr
  rezidentů v kruhu 50 m podle stavu zóny hráče (`front_anchor`, `front_closest`, `circle_avg`).
  Boti šíření podle kritérií 15.8: B1 se schová v domově nejdál od kotvy, B2 dělá hluk na odvrácené straně
  hlavy, tabulka má průchod (hlava / člen), uzly fronty ve 40 m a průměr v kruhu pro B4.
  B1 se schová jen v zóně domova (obálka diagonálního domova sahá do sousední zóny), B2 na ploše stojí
  opravdu u domova (dřív v bodě 0,0).
- Kolo 2 (rozhodnutí producenta): `tune_front_overshoot` 40 → 60 m a `tune_front_pass_dist` 30 → 20 m
  (průchod nastane v téže etapě, fronta jde blíž domovu). Člen, kterého fronta nechá (pád zóny, odpadnutí,
  konec fronty), zůstane rezidentem jen do kvóty zóny, přebytek jde dál trasou a zmizí, až ho hráč nevidí.
  Čísla fronty zvednou bonus zóny nejvýš na číslo z hustoty. Boti: B2 platí při ≥ 8 členech fronty v dosahu
  hluku v okamžiku hluku. Seedy vybírá `spread_bots.py --seeds distinct` (výchozí) podle různého pořadí pádu
  zón (`SpreadSim.distinct_seeds`); město 2 × 2 má jen 2 různá pořadí, zbytek se doplní střídavě.
  Odcházející přebytek nezabírá kvótu zóny, takže se kruh doplní rezidenty. G5 ve městě ani po kole 2
  splněno není (B1 průchod 2/5, zvuk → průchod 181 s, B2 1 platný z 5, B4 1/5), otevřené v BUG-36.

### 0.0.7 Domov (barikády)

- Sloučení s pilotem (0.0.8 Den / noc): zdroj lákání je jeden, `Zombie.lure_source` s hodnotami `ZombieBrain.Lure`
  (vlastní `LureSource` domova zrušen). INVESTIGATE od světla (baterka, rozsvícené okno) je pro bouchání podnět
  „ano“ `Stimulus.LIGHT` (tabulka 22), do CHASE světlo dál nevede.
- Oprava (a): zombie u otvoru (bouchá nebo čeká na slot), která hráče nevidí, nesleduje jeho polohu stopou
  po navmesh (`Hunt.track_allowed_at_barrier`), řídí ji zvuk. Venku a při zrakovém kontaktu platí honička dál.
- D4 (BUG-39): zombie v otvoru (drží token dveří nebo leze oknem) nechytá výpadem, jen na dosah `tune_opening_grab_reach` (0,6 m, bez přídavku výpadu); venku beze změny (`ZombieBrain.grab_reach/grab_bonus`).
- Oprava (d): E u zatlučených nebo zaseklených dveří přehraje gesto a hlášku „Blokováno“.
- Bot D4: za hráčem leží 3 náhradní latě, se zlomenou latí (7 zásahů) se bot otočí a sebere další (E); D4 5/5.

- Krok 0: simulace výdrže `tools/sim_barricade.py` (cíle botů D1/D2), `tune_bang_damage` 0,5 → 0,35.
- Krok 1: výdrž otvoru (dveře 20, vypáčené × 0,4, sklo 4, prkno 12, nábytek `BarricadeValue.of` z hmotnosti
  a materiálu), údery zombie ji ubírají a otvor povolí: dveře `BROKEN` (průchozí), sklo se rozbije, prkna
  odpadnou, nábytek se odsune, hluk bariéry. Výdrž, prkna, sklo a poloha nábytku jsou v `BuildingDiff`.
  Laditelný uzel `Barricade` (F1). Testy `test_barricade.gd`.
- Krok 2: do otvoru bouchá jen přilákaná zombie (tabulka 22, `BarricadeLogic.should_bang`: vidí nebo slyší
  hráče, hluk bariéry, světlo; hluk zombie ani bloudění ne). Bouchání trvá `tune_door_bang_time` od posledního
  takového podnětu a nový ho obnoví, takže tichý hráč barikádu neztrácí. U dveří bouchají nejvýš 3 zombie, u okna 2,
  ostatní stojí za nimi a cestu nepřepočítávají. Háček `lure_source` pro světlo z 0.0.8. Boti `domov_bots.gd`
  D1 (tichý domov, fronta) a D3 (10 min bloudění).
- Krok 3: zatloukání a odbíjení prken. S prknem v ruce a kladivem v batohu drží hráč E u okna nebo zavřených
  dveří (`tune_board_time`, 4 údery, první hned): prkno zmizí z ruky a přibude na otvor, puštění E, pohyb, útok
  nebo kop úkon zruší. U zatlučených dveří E s kladivem a prázdnou rukou prkno odbije (`tune_unboard_time`) a vrátí
  ho do ruky (jinak k nohám). Údery jsou hlučné (`tune_board_noise`), signál `Events.barricade_hammered`. Bez
  kladiva nebo s plným otvorem gesto „nejde“. Zatlučené okno blokuje zrak oběma směry, hluk ale propouští jako
  celé okno (zombie ho slyší netlumený). Kladivo má tag `hammer`. Kontrola `domov_bots.gd --scenario=DZ`.
- Krok 4: tlačení nábytku. Nový `Pushable` (scéna `scenes/building/pushable.tscn`, greybox skříň 60 kg
  `data/furniture/skrin.tres`) jde tlačit držením E u něj: jede jen ve směru od hráče k jeho boku, hráč nejde rychleji
  než `tune_push_speed × min(1, tune_push_ref_mass / hmotnost)` (nejméně `tune_push_min_speed`), nesprintuje,
  neútočí a nekope, šoupání je hluk hráče (`tune_push_noise` po `tune_push_noise_interval`). Těžší než
  `tune_push_max_mass` = „moc těžké“. Pohyb je kinematický (`move_and_collide`): skříň nikdy neprojde zdí, po zdi
  se sveze, o zombii se zastaví a nepostrčí ji. Blokuje hráče i zombie, poloha jde do `BuildingDiff`. V ulici
  interiérů stojí skříň v `dum1` u vstupní stěny vedle dveří. Smoke `tests/push_smoke.gd` v kouřovém testu,
  kontrola `domov_bots.gd --scenario=DP`; boti D1/D3 používají tuto skříň.
- Krok 5: úzké místo a lezení oknem. Povolené dveře a rozbité okno mají kapacitu 1 (`ChokeToken` v
  `OpeningBarricade`, čistá logika v `scripts/building/choke_token.gd`, testy `test_choke.gd`): zombie, jejíž cesta
  vede otvorem, si token vezme v zóně u něj, ostatní čekají venku a cestu nepřepočítávají (F3 `choke_waiting`).
  Rozbitým oknem v dosahu parapetu zombie leze `tune_window_climb_time` a během lezení nechytá; každý zásah lezení
  přeruší a vrátí ji ven (`Events.window_climb_ended`). Když zombie u úzkého místa chytí hráče, rvačka vtáhne oba
  o `tune_grab_pull` dovnitř a token se uvolní, takže může přijít druhá. Kontroly `domov_bots.gd --scenario=D4`
  (dveře, 5 zombií, bot s latí) a `--scenario=D5` (okno, 4 zombie), `--trace` vypisuje průběh boje.
- Krok 6: čitelnost barikád. Otvor má tři stupně podle výdrže proti výdrži na začátku bouchání
  (`BarricadeLogic.stage`): drží (> 66 %), praská (33–66 %: prkna i blokující nábytek se při úderu cuknou, praskavý
  zvuk), povoluje (< 33 %: dveře se pootevřou o 10° a zaseknou, u zámku světlá škvíra, prkna nakřivo a do červena).
  Zaseknuté dveře nejdou otevřít ani zavřít. Zvuk úderu je ze syntézy podle dílu s největší výdrží (dřevo nebo kov,
  `BarricadeLogic.bang_material`) a slyšet ho přes celý byt. F3 ukazuje nad každým otvorem do 20 m výdrž se stupněm,
  obsazené sloty, držitele tokenu úzkého místa a důvod bouchání (`opening_debug.gd`, jen v debug buildu).
- Krok 7: testovací byt (pravidlo 38, plán `docs/levels/domov_byt.json` + `.html`, čeká na schválení producentem).
  Domov `dum1` v ulici interiérů má hlavní dveře do ulice a zadní dveře do dvora (hráč oknem nelézá), skříň 60 kg,
  stůl (`data/furniture/stul.tres`, náklad v rukou, blokuje otvor), 8 oken v přízemí a v bytě 4 prkna a kladivo.
  `InteriorStreet.main_entry` vybere dveře do ulice. Boti `domov_bots.gd`: D2 Hlučný (švih do vzduchu + hluk boje
  každé 2 s, povolení 38–55 s, 5/5) a D6 Výkon (30 zombií u domova, okenně se zámkem, vsync vypnutý: 318 a 332 FPS,
  AI `z_all` 2,8 a 3,2 ms na fyzikální krok, fronty čekajících až 25). Čítač `Zombie.path_queries` pro D6.

### Pilot: výkon města (BUG-37)

- Honička přepočítá cestu (`map_get_path`) až po posunu cíle o víc než 1 m nebo po 0,1 s
  (`HuntLogic.chase_repath_due`), ne při každém posunu hráče o 1 cm.
- LOD AI zombií: klidná bloudící zombie dál než `tune_ai_lod_radius` (35 m) od hráčů přemýšlí jen každý
  `tune_ai_lod_every`-tý fyzikální krok (3), mezi tím jde dál. 30 vzdálených zombií na městě: AI 2,6 → 1,4 ms za krok.
  Test `test_ai_lod.gd`.
- Měření `spread_perf.gd`: `--vsync=off`, `--walk` (hráč chodí po navmesh), `--ring=R`, délka snímku p99 a max,
  render CPU/GPU, draw calls, nové pipeline a úseky `PerfProbe` (zombie, pole zraku, skripty fyziky).
- 1% low 47 FPS na prázdném městě je artefakt vsync (bez vsync 954 FPS, 1% low 421), viz `docs/bugs.md`.
- Body hledání zombie bez špičky: kandidáti se nepřichytávají zvlášť (platnost dává konec cesty) a cesty k nim
  se rozloží do 0,1 s. Výběr bodů na městě 6,4–8,2 → 0,8 ms na volání, nejhůř ~9 → ≤ 3 ms. Testy v `test_zombie_hunt.gd`.
- `spread_perf.gd`: `--immortal` (rvačka hned skončí vyproštěním, měří se honička se živým hráčem) a `--seed=N`.
  `tools/spread_bots.py` před každým Godotem čeká na < 3 běžící a na zámek výhradního měření.

### Pilot: sloučení interiérů (kroky 0–4)

- E u dveří má přednost před hledáním kontejneru (pořadí E: dveře > bližší předmět > kontejner), dřív držené E u dveří
  zároveň prohledávalo kontejner. Test `test_e_searches_container_only_without_door_or_nearer_item`.
- Kouřový test spouští i testovací ulici interiérů.

### 0.0.8 Den / noc, kroky 1 až 4 (den_noc.md)

- Hodiny dne `DayClock` (čistá logika) a uzel `DayNight`: fáze den, soumrak, noc, svítání z časových hranic, hodiny jdou
  s šířením (`tune_spread_speed`). Ztmavení jen hodnotami světel (slunce, ambient, obloha, mlha), noc je šedomodrá a jas
  nikdy pod `tune_night_min_luma`. Signály `Events.day_phase_changed`, `daylight_changed`, pole `Events.daylight`.
  F6 skoky `soumrak`, `noc`, `svitani` ve šíření a `noc` v aréně. Arény mimo šíření zůstávají den.
- Dohled a skrytost: `view_range_factor`, `conceal`, `effective_sight`. Hráč ve tmě vidí postavy blíž (nový důvod `TMA`
  ve F3), zombie vidí skrytého hráče blíž (zorný úhel, blízký smysl a sluch beze změny). Ve světle plný dosah.
  Noční aktivita: bloudění rychleji a s kratšími pauzami; počty zombií na noci nezávisejí.
- Baterka (klávesa T, akce `light_toggle`): `SpotLight3D` bez stínů z opasku, kužel `tune_flashlight_angle`, dosah,
  baterie s blikáním pod 15 %. V noci světlo láká zombie do INVESTIGATE (`Events.light_emitted`, pole `lure_source`
  `NONE/NOISE/LIGHT` pro barikády 0.0.7), nikdy do CHASE. Greybox: předmět baterky v domově (E), dvě pouliční lampy
  s kalužemi (nelákají), okno s vypínačem E (láká). Ve světle hráč vidí plný dosah, zombie ho vidí na plný dosah.
- Záznam pokusů: `phase_changed`, `light_toggle`, `lure`, u `grab` pole `daylight`, `lit`, `concealment`. Preset
  `den_noc.json`, harnessy `tests/daynight_perf.gd`, `daynight_lure.gd`, `daynight_shot.gd`. Noční snímky v
  `docs/review/screenshots/den_noc_*.png`.
- Sdílená konstanta ztmavení `DayClock.SHADE_TINT` (`#1A1F2E`).

### Pilot: šíření ve městě (sireni.md kap. 10, mesto.md §6)

- Nová scéna `city_spread.tscn` (F6 v aréně „Město se šířením“): výřez Dobříše CZ-7K3QX, zóny šíření jsou zóny
  města 2 × 2, domov hráče je ve skupině `safe_home`, zombie vznikají před dveřmi budov a na POI své zóny. F3 ukáže
  zóny a rozpočet, F6 scénáře šíření (fronta za 60 s, chaos, padlá zóna), F9 jiný seed (šíření začne znovu).
- Město: chycení respektuje rvačku (dřív vždy konec pokusu). Preset `mesto_sireni.json`.
- Kouřový test spouští i město se šířením.
- BUG-37: fronta cest (`tune_paths_per_frame`, 4 dotazy na snímek pro všechny zombie). Úsek bloudění na městě
  dřív stál až 7 ms a víc zombií najednou dělalo špičky 38 ms. Měření výkonu (`spread_perf.gd`) má volbu `--zombies=N`
  a počítá skutečnou délku snímku. Boti šíření mají `--scene city` a limit reálného času s částečným výsledkem.
- Město ignoruje neplatný `--seed=` z příkazové řádky (dřív se výřez nepostavil, boti šíření na městě visely).

### Smysly: čitelnost skrytých postav (smysly.md §12)
- Jemné ztmavení země mimo zorné pole (`tune_view_shade_alpha` 0,35, `tune_view_shade_soft`, barva `tune_view_shade_color`, ne černá) a obrys poslední polohy zmizelé postavy z kuliček, které po jedné mizí (`tune_view_memory_time` 2,5 s, `tune_view_memory_dots` 60). Cit zblízka `tune_view_sense_radius` 0 → 1,5 m.
- Presety `smysly_mirne.json` a `smysly_prisne.json`, nové klíče i ve `default`, `feel_p1`, `feel_p2`. Testy `test_view_shade.gd`, `test_view_memory.gd`.

### Smysly: překážky a slyšené směry (smysly.md §13)
- Ztmavení počítá se zakrytím: za zdmi, auty, sloupy a vysokými zídkami (vrstva zdí zraku) je stejné ztmavení jako mimo pohled, za lícem naroste za `tune_view_shadow_soft` (0,5 m), přepočet nejvýš `tune_view_shadow_rate` (60 Hz) a jen při pohybu. Nízký plot nestíní. Zrak hráče na postavy bere zakrytí ze stejných půdorysů (postava ve stínu je skrytá).
- Obloučky slyšených, neviděných zvuků: kuličky na kružnici `tune_sound_cue_radius` (2,5 m) kolem hráče ve směru kroku, zachrčení nebo řevu výpadu, síla podle druhu, vzdálenosti a zdi, směr rozmazaný o `tune_sound_cue_spread` (± 20°), doznění `tune_sound_cue_time` (0,8 s), síla `tune_sound_cue_alpha` (0,6, 0 = vypnuto), nejvýš 8 naráz.
- Nové klíče v presetech `default`, `feel_p1`, `feel_p2`, `smysly_mirne`, `smysly_prisne`. Testy `test_view_occlusion.gd`, `test_sound_cue.gd`, rozšířený `test_view_shade.gd`.

### Boti loot
- Boti: krok `loot`, scénáře L1 (hamoun), L2 (cílený), L3 (zraněný s kanystrem), výsledky v `docs/playtests/loot_boti_2026-12-17.md`.
- Oprava: typ proměnné v `needs.gd` (neprošlo kompilací).

### Loot a potřeby 0.0.6 (2026-12-17)

- Krok 1: data a logika. 5 nových předmětů (voda, kompot, prkna, bateri, kanystr), třída nesení (`carry.gd`), obsah kontejnerů ze seedu (`loot_rules.gd`), žízeň (`thirst.gd`), zdroj vody, logika batohu a hledání, vstupy `slot_1`..`slot_8` a `use`; testy `test_loot.gd`, `test_thirst.gd`.
- Krok 2: batoh (`Inventory`, osm míst, klávesy 1–8, HUD čtverce), E bere do ruky / batohu / výměnou, náklad (kanystr, prkna) v rukou zpomalí a vyřadí zbraň, přebírání zbraně 0,3 s se zapamatovaným úderem, nové signály v `Events`.
- Krok 3: kontejnery (`LootContainer`, `LootField` uzel „Loot“), hledání držením E s pruhem a hlukem, vysypání obsahu ze seedu, 6 prohledávatelných kontejnerů a prázdná police v aréně, domov (`HomeAnchor`), reset F4 s novým seedem.
- Krok 4: žízeň (`Needs`, tři pásma), pití předmětu nebo z kohoutku (F), kašel vyschlého, vliv na obnovu a strop výdrže, ikona, F3, měření loot pokusu v `RunRecorder`, presety s novými `tune_*`.

### Interiéry 0.0.5a, kroky 0–4 (interiery.md, větev exp/interiery)
- Dveře (`Door`, Tělo a útěk 32–40): otevřít a zavřít přes E, zabouchnutí hlučí, zamčené jde vypáčit držením E (rachot, prasknutí). Zombie dveře neotevírá, za zavřenými dveřmi bouchá (`tune_door_bang_*`) a pak hledá od dveří. Ladění na uzlu `Door` (F1).
- Plán budovy (`BuildingPlan`): z půdorysu a seedu vzniknou místnosti, chodby, hala, schodiště (rampa), vnitřní a vstupní dveře, okna a stabilní id. Test běží na všech budovách 3 výřezů Dobříše a 3 seedů.
- Testovací ulice `scenes/building/interior_street.tscn` se 3 kvádrovými budovami (1, 2 a 3 podlaží). Interiér má zdi, desky, rampu, zábradlí, okna a dveře a navigaci napojenou na ulici. Zombie jde za hráčem dovnitř a po schodech, k cíli za zavřenými dveřmi jde dveřmi a bouchá.
- Průhled: patra nad hráčem a střecha zmizí, zdi mezi kamerou a hráčem se skryjí, místnosti mimo dohled zakrývá tlumená tmavá barva (ne černá). Postavy pod krytem vidí hráč jen jako obrys, a to jen ty, které vidí (`ViewField`). Ladění na uzlu `Interiors` (`tune_floor_switch_height`, `tune_room_cover_*`, `tune_room_peek*`, `tune_silhouette_alpha`, `tune_cutaway_fade` a plánové `tune_*`). A/B `interier_p1.json` a `interier_p2.json`.
- Okna (`WindowPane`): zombie, která hráče vidí oknem a nemá cestu, bouchá do okna, na okno v patře jen vrčí. `BuildingDiff` drží stav dveří, takže znovu postavený interiér (F4) má dveře, jak byly.
- Boti I1, I2, I3, I3z a I4 (`tests/interior_bots.gd`): I1–I3z 20/20, I4 (7 m za rohem) a I4o (12 m volně) po přestavbě 20/20. Výsledky jsou v `docs/playtests/interiery_boti.md`.

### Sloučení boje jako volby, rvačky a smyslů (2026-12-17)

- Jedna sestava: zásah ukončí švih (103) a v rvačce jde bodat, ochrana výpadu smyslů platí vedle rvačky a boje,
  zombie v rvačce je vždy vidět. Presety mají klíče všech tří větví, `feel_p1` a `feel_p2` se liší jen
  v `Melee.tune_hit_ends_swing`.
- Bot scénáře O1zg, O2g, O2eg (O1z, O2, O2e s rvačkou, `grab_mode` 1) a přeměření v
  `docs/playtests/runs/bots/2026-12-17_slouceni/`.

### Smysly 0.0.4a (smysly.md, větev exp/smysly)
- Zvuková scéna hráče (`SoundScape`): poslouchač ve výšce hlavy, kroky zombie podle stavu s dosahem 10/14/26 m, útlum akustickou zdí (dolní propust, kratší dosah), priority a limit 12 hlasů; zachrčení a řev výpadu slyší hráč jen v dosahu (`tune_hear_*`, `tune_audio_*`). Výchozí hodnoty smyslů v `presets/default.json`.
- Zorné pole hráče (`ViewField`): zombie a sousedé mimo pole mizí (fade, hystereze), F3 je ukáže jako duchy s důvodem; výpad nezačne blíž než `tune_burst_min_distance` (1,5 m) a jen když hráč ohlášení slyšel; záznam pokusů má události `view_enter/leave`, `burst_telegraph`, `reaction`, `heard`.
- Krok 1: `scripts/player/view_logic.gd` (čistá logika výhledu, ohlédnutí, slyšitelnosti a ochrany výpadu) + `test_view.gd`. Hráč má `view_yaw` (sleduje kurzor rychlostí `tune_view_turn_speed` 720 °/s) a cena ohlédnutí `look_slow_factor`: odklon pohledu od pohybu do `tune_look_free_angle` (90 °) zadarmo, k 180 ° lineárně na `tune_look_back_factor` (0,7), ve všech režimech pohybu.
- Zrušeno: `tune_backpedal_factor` (0,75 jen v chůzi a plížení) a `Player.backpedal_factor`; nahrazeno `look_slow_factor`. Animace chůze pozpátku zůstává (`Player.moving_backward`), rychlost už nemění. Presety klíč neobsahovaly.

### Rvačka při chycení (0.0.3e+, `docs/design/rvacka_pri_chyceni.md`)
- Chycení už není konec: začne rvačka. Zombie se 1,4 s naklání k hráči (kruh na zemi ukazuje odpočet hlavy a sevření). RMB = vytrhnout se (dech: s plnou výdrží 0,6 s, vyběhaný 1,6 s a nestihne), LMB = rána zblízka tím, co držíš (nůž 2 rány, ostatní předměty 3, prázdné ruce gesto „nejde“). Rána zraní zombii jako zásah do trupu, ale nerozhodí ji. Rvačka hlučí (12 m každých 0,5 s), na oblouku výdrže je vidět cena vytržení.
- Vyproštění: zombie odletí o 1,5 m a vrávorá 1,2 s, hráč se 0,3 s vzpamatovává (jen chůze). První neúspěch = zranění do konce běhu (o 10 % pomalejší, o 30 % hlasitější kroky, tmavě červený kvádr přes rameno, kulhání), žádný ukazatel zdraví. Druhý neúspěch nebo chycení druhou zombií během rvačky = kousnutí, „MRTEV – F4 znovu“.
- Nový uzel `Grapple` u hráče (skupina `tunable`, 19 hodnot `Grapple.tune_*` v F1 a ve všech presetech se stejnou hodnotou). Zombie ztratila `tune_grab_duration` a `tune_post_grab_daze` (zůstaly jako konstanty pro `grab_mode` 2).
- `TurnScenario.grab_mode` (0 = chycení drží do resetu, 1 = rvačka, výchozí; 2 = stará zástupná 2 s) nahradil `grab_ends_attempt`. Výsledky pokusu ESCAPED_GRAB, WOUNDED, DEAD na konci výčtu.
- Záznam pokusu: událost `grapple` (reakce, metoda, předmět, výdrž, délka, výsledek, vzdálenost další zombie). `analyze_runs` má tabulku „Rvačka“. Boti G1, G1k, G1b, G1b7, G1t, G2 (krok `grapple`), regresní H1, O1, O1z, V1z běží s `grab_mode` 0 a jsou beze změny. Výsledky v `docs/playtests/runs/bots/2026-12-17_rvacka/`. G1k není kratší než G1 (obojí 0,6 s), viz log.

### Boj jako volba, krok 2 (pravidla 114–116)
- Kop nezastaví výpad: zombie v nápřahu výpadu nebo ve skoku se kopem nepodrazí ani nezapotácí, jen ztratí zdraví a rozkulhá se (114). Minutý kop stojí navíc `tune_miss_recovery` (115). Test, že kop podrazí i v imunitě zapotácení (116). Boti O1v a O1vk (`react`), metrika přerušení výpadu v `tools/combat_flow_metrics.py`.

### Boj jako volba (pravidla 103–112)
- Zásah ukončí švih (`tune_hit_ends_swing`), odraz `tune_hit_rebound`, rychlý nápřah lehkých zbraní (`tune_windup_light`), rearm (`tune_rearm_light`, `tune_rearm_light_per_inertia`), minutí stojí navíc `tune_miss_recovery`, buffer a dokročení od konce odrazu, únava prodlužuje rearm. Lať zabíjí 4 ranami do trupu. Testy `test_combat_flow.gd` (včetně pilíře 2 pro cestu kop + dobití hlavy), bot O1l, `tools/combat_flow_metrics.py`.

- BUG-35: otočení kamery Q/R už nestáčí směr běhu, když hráč drží stejné klávesy; úhel pohybu se drží, dokud se sada kláves nezmění nebo je hráč nepustí (`Player.next_move_hold`).

### Procedurální město (0.0.4b, `docs/design/mesto.md`)
- Krok 1, test výkonu: `game/tests/city_perf.gd` extruduje data RÚIAN Dobříše do sloučené sítě na dlaždici 100 × 100 m a napeče navmesh výřezu 400 × 400 m (0,6 s). Výřez i celé město přes 1 500 FPS na RTX 4070 SUPER, proces 571 MB (výsledky ve specifikaci, sekce 15).
- Krok 2, příprava dat: `python tools/prepare_city.py [--city dobris]` stáhne z OSM (Overpass) budovy, ulice, bariéry, plochy, vchody a brány, spáruje budovy s RÚIAN (patra, byty, typ), zjednoduší půdorysy na pravé úhly a zapíše `game/data/cities/dobris.city.json.gz` (3 115 budov, 1 024 ulic, 700 platných středů výřezu, 232 kB, 25 s se sítí, 2 s z cache) a `docs/licenses/odbl.md`. Dřívější výstup jen z RÚIAN pro `/level` zůstává jako `prepare_city.py <lat> <lon>`.
- Krok 3, čistá logika města: `CityData` (načtení `.city.json.gz`, dotazy po dlaždicích), `CitySeed` (kód `CZ-XXXXX`, nezávislé proudy náhody), `CityZones` (zóny `z_<sloupec>_<řádek>`, sousednost) a `CityLayout` (výřez, auta, POI) s testy, rozměry greyboxu jen v `CityMetrics`.
- Krok 4, scéna `scenes/level/city.tscn` (scénář F6 „mesto“): výřez 400 × 400 m Dobříše podle seedu, budovy podle RÚIAN (výška z pater, barva podle typu), dveře, ulice, plochy, ploty k přeskočení (i šikmé), zdi a živé ploty, auta na obytných ulicích a parkovištích, okolní město v mlze bez kolize, okraj ze zátarasů. Sloučená síť a kolize na dlaždici 100 m, navmesh jen výřezu (stavba ~0,8 s). POI pro procházení zombie nesou `zone_id`, domov zombie je zóna. HUD vlevo dole ukazuje seed a atribuci OSM / RÚIAN, F4 restart, F9 (debug) jiný seed, `--seed=CZ-XXXXX` z příkazové řádky. F1: `City.tune_car_density` (0,5), `tune_car_gap_min` (1,2 m), `tune_city_zombies` (2). Smoke test spouští i město.
- Krok 5, kontrola seedu: `SeedReport` (`scripts/city/seed_report.gd`) na mřížce 0,5 m najde uzavřené kapsy (dvory nevadí, kapsy za zdí, živým plotem nebo autem plán otevře), vybere start na ulici a domov u dveří obytné budovy 200–300 m po trase v jiné zóně, druhou variantu trasy, úseky bez úkrytu a mapu otevřenosti (těsné / střední / otevřené). Ve městě nové `tune_route_max_gap` 18 m, `tune_route_overlap_max` 0,5, `tune_open_radius` 5 m, `tune_home_min` / `tune_home_max` 200 / 300 m (uzel City). `godot --headless --path game -s res://tests/city_scan.gd -- --city-scan` prověří všechny středy Dobříše do `game/data/cities/dobris.centers.json` (hra bere jen středy OK), `-- --seed=CZ-XXXXX` zapíše `docs/levels/seed_<SEED>.json`. F3 ve městě: hranice a id zón, POI, trasa a varianta, domov, těsné (červené) a otevřené (zelené) buňky. `tools/level_plan.py`: budovy a překážky jako obrysy (`ring`), trasy (`routes`), vrstvy buněk (`overlays`, barvy nebo gradient), vygenerovaný plán nemusí mít první proměnu. Sken Dobříše: OK 563 z 700 středů (80 %, cíl ≥ 70 %).
- Krok 6, heatmapa: `python tools/analyze_runs.py --since <datum> --heatmap CZ-XXXXX` sečte polohy hráče ve městě do buněk 2 m a zapíše je do náhledu seedu i s místy chycení. Řádek `attempt` ve městě nese `city` a `city_seed`. Zátěž G3 (`game/tests/city_g3.gd`, 30 zombie v honičce, okno, výhradně): výřez 735–798 FPS průměr, 1 % low 259–560, přestavba výřezu 1,35–1,55 s, proces 800 MB; celá Dobříš bez AI 1 577 FPS, 579 MB. Všechny cíle G3 splněné, integrovaná grafika neměřena. Kontrola seedu rychlejší (`route_mask` po řádcích).
- Přelézání natočených plotů: `VaultLogic.crossing_yawed` / `can_vault_yawed`, hřiště, aréna a ulice beze změny.

### Změněno (0.0.9a Šíření, G5 kolo 2)
- Cíle bloudění a fronty nevedou do domova hráče (pravidlo 35a); bot B1 přežil 5 z 5. Preset plochy: `tune_active_radius` 50, `tune_front_pull_radius` 30. B2 odlákal max 5 členů (jen 1 z 5 seedů ≥3). FPS neměřeno, odloženo.

### Přidáno (0.0.9a Šíření, krok 5)
- Horda roste hlukem hráče a bariér: rezident v INVESTIGATE blíž než `tune_front_pull_radius` od hlavy se přidá k frontě; hluk zombií ji nikdy nestrhne.
- Boti plochy `python tools/spread_bots.py` (B1 přečkej, B2 hlučný, B3 výkon, B4 osa), výsledky v `docs/playtests/sireni_boti.md`. G5 zatím nesplněno (B1 2 z 5, B2 max 2 odlákaní, FPS neměřeno), viz spec kap. 14.

### Přidáno (0.0.9a Šíření, krok 4)
- Rytmus intenzity ve scéně (náběh, vrchol, doznění, oddech): v oddechu a před frontou se nedoplňují zombie; F3 ukazuje intenzitu a fázi.
- Rozhlas: titulek v dolní části obrazovky podle stavu zóny hráče, hlášení o směru fronty, odstup `tune_broadcast_gap_s`; šablony v `game/data/broadcast_cs.json`, logika `broadcast_logic.gd` s testy. Zvuk je zatím jen signál `Events.broadcast_said`.
- Signály `intensity_phase_changed`, `intensity_sampled`, `broadcast_said`, `front_heard`, `front_at_street`.
- Záznam pokusů: `zone_state`, `front_started`, `front_heard_at`, `front_at_street`, `front_passed`, `intensity` (každou sekundu), `broadcast`.
- `python tools/export_runs.py --intensity` vyrobí HTML graf intenzity s předzvěstí fronty (`tools/intensity_graph.py`).

### Přidáno (0.0.9a Šíření, krok 3)
- Fronta nákazy ve scéně: vyráží po pádu zdroje, hlava jde `tune_front_speed` po trase center → sdílená hrana → center, vstup zónu shodí, členové se stávají uzly jen v aktivní oblasti mimo zorné pole, po zónách nechává `tune_front_drop_share` rezidentů, odpadlí se vracejí (`tune_front_rejoin_dist`).
- Signály `Events.front_started`, `front_entered_zone`, `front_passed_player`, `front_done`.
- F6 na ploše šíření: 1 od začátku, 2 fronta za 60 s, 3 zóna hráče v chaosu, 4 zóna hráče padlá (F4 opakuje). F3 ukazuje hlavu fronty.
- Smoke `sireni_smoke.gd` projede scénář fronty (členové jako uzly, průchod kolem hráče, pád zóny hráče).

### Přidáno (0.0.9a Šíření, krok 2)
- Plán `docs/levels/sireni_plocha.json` (+ HTML `sireni_plocha.html`): greybox plocha 180 × 120 m, 3 × 2 zóny po 60 m, ulice, 9 domů s dveřmi, domov hráče (`safe_home`).
- Scéna `game/scenes/level/sireni_plocha.tscn` (jen kvádry a plochy) a `SpreadDirector`: model zón, pool zombií, kvóty podle plochy v aktivní oblasti, pravidla vzniku (mimo zorné pole, domov, `tune_spawn_min_dist`, dveře a POI zóny), vracení do čísel, rozpočet `tune_max_active`; F3 vybarví zóny podle stavu a vypíše `p`, cíl, kvótu, uzly. Všechna `tune_*` v F1, preset `game/presets/sireni_plocha.json`.
- Zombie: `zone_id` (POI jen z vlastní zóny), `slow_speed` (pomalá je tmavší, nakloněná a bez výpadů), háčky člena fronty.
- Testy `test_sireni_plocha.gd`, smoke `tests/sireni_smoke.gd` a plocha v `tools/smoke_test.py`.

### Přidáno (0.0.9a Šíření, krok 1)
- Čistá logika šíření nákazy v `game/scripts/spread/`: `ZoneGraph` (zóny z polygonu), `SpreadModel` (míra nákazy a stavy s hysterezí), `FrontLogic`, `SpreadSim`, `SpawnBudget`, `IntensityLogic`; testy `test_zone_graph`, `test_spread`, `test_front`, `test_spawn_budget`, `test_intensity`.
- `python tools/sim_spread.py --seeds 1-10` – simulace osy šíření mimo hru, HTML `docs/sim/sireni.html`.

### Po hraní 2026-12-17: boj bez zaseknutí, tělo zombie (pravidla 86, 96, 100, 101, 102)
- BUG-33: metrika návratu k minutému rohu (`wp_return`) nepočítá roh odškrtnutý před odhozem zásahem, sražením, přelézáním nebo změnou stavu zombie. Šest návratů z hraní byla nová cesta po odstrčení (4×), po přechodu do SEARCH (1×) a po přeskoku předpovědi za konec zdi (1×), ne chyba pravidla 93. Chování zombie beze změny.
- Záznam pokusu: událost `press` u každého odloženého, z bufferu provedeného a zahozeného stisku (čas, akce, řádek tabulky 67, zbývající zámek). Dřív nesl záznam jen počty za pokus a u 2 zahozených kopů z hraní nešlo zjistit, kdy přišly.
- Pravidlo 100: úder hráče nezasekne. Výchozí `Melee.tune_swing_move_slow` 0,7 → 0,85 a `tune_aim_move_slow` 0,85 → 0,95 (presety je nepřepisují). Boti O1, O1z a V1z po 20 beze změny (O1 20 C, O1z 10 C / 10 K, V1z 20 C).
- Pravidlo 86 (krok 3): tělo zombie je samostatný automat `Body.State {FREE, STAGGERED, DOWN, RISING, CLIMBING}` vedle mozku (`scripts/zombie/zombie_body.gd`, `body_step`). Odpočty hit-stopu, vstávání, zapotácení, odolnosti, sražení a příznak přelézání se přesunuly z `zombie.gd` do jednoho slovníku časovačů. Jde o refaktor bez změny chování: záznamy botů H1, H7, S8, S9, O1, O1z a V1z po 20 jsou řádek po řádku shodné s během před refaktorem.
- Pravidlo 101: lehký zásah je čitelný. Zásah, který zombii nesrazí, ji zapotácí aspoň na `tune_stagger_floor` (Zombie, 0,25 s, F1 0,15–0,4), dřív nůž jen 0,09 s. Odolnost `tune_stagger_immunity` platí dál. Zapotácení a cuk naklání trup od rány (rána zboku = úklon do strany, zezadu = předklon), hlava modelu ucukne od rány do strany (jen obraz, kužel vidění se nemění). Boti s páčidlem beze změny (zapotácení 0,9 s je nad podlahou); nůž O2 zásahy 81 → 75 %, O2e 100 → 70 % (cíl ≥ 60 %), chycení o 0,3 s později, dál 20/20 CAUGHT.
- Pravidlo 96: každý přechod stavu zombie má jeden tělesný projev v greyboxu (`Body.Cue`, jen obraz): do INVESTIGATE se zarazí (krátký záklon; když běží signál pozornosti 3F, je projevem on), do CHASE se přikrčí k rozběhu, do SEARCH a WANDER otočí hlavou (bez kosti hlavy kapsle kývne), po puštění hráče zakolísá. Zakolísá i po přestřeleném výpadu (výpad skončil bez chycení a honí dál) a při zapotácení. Zásah, skript a reset projev nepřidávají. Boti O1, O1z, V1z, H1, O2, O2e po 20 řádek po řádku shodní s během před projevy.
- Pravidlo 102, dokročení: úder předmětem do trupu kliknutý do `Melee.tune_followup_window` (0,5 s, F1 0–0,8, 0 = vypnuto) po zásahu, který zombii nesrazil ani nezabil, posune hráče během nápřahu k zasažené zombii nejvýš o `tune_followup_step` (0,45 m, F1 0,2–0,7), jen do dosahu zbraně a jen se zombií v kuželu úderu. Klávesy se sčítají, couvání dokročení zruší. Nápřah do hlavy, kop a odstrčení nedokračují. Záznam pokusu: `swing_start.fu` (plánovaná délka) a `hit.fu` (ušlá délka, m). Boti s 102 proti bez 102 (po 20): O1, O1z, V1z a O2 beze změny, O2e zásahy 70 → 67 %, všechno dál 20/20 CAUGHT; nůž se zkráceným chycením zabije za 6 ran místo 9 (2,4 s místo 3,8 s).
- Pravidlo 102, kratší souboj: lehké zbraně (štítek `light_weapon`: nůž, lať, láhev) zabijí vědomou zombii ranami do trupu nejmenším počtem, který drží pilíř 2 (zabití aspoň 2 s): nůž a láhev 6 (dřív 9 a 21), lať 3 (dřív 14). `Melee.tune_light_hits` (3, F1 0–5, 0 = vypnuto). Ostatní předměty beze změny, popisek síly při sebrání se počítá ze skutečné rány (lať „velká“, láhev „střední“).
- A/B naslepo pro pravidlo 102: presety `feel_p1.json` / `feel_p2.json` se liší jen bojem (`Melee.tune_light_hits`, `tune_followup_window`), pohyb hráče je v obou výchozí. Klíč v `docs/playtests/ab_klic.md`, srovnání živý / pevný skončilo. Záznam pokusu nese v `tune` i tyto hodnoty boje.

### Podle kapitol B (pravidla 92–95, 97, 99, 2026-12-17)
- Kop z nápřahu (pravidlo 92, tabulka 67): RMB během drženého nápřahu nápřah zruší a hned kopne (dřív gesto „nejde“). Bot „heavy“ kope i z nápřahu. O1z po 20: 10 C / 10 K (cíl 40–60 % K), V1z 20 C.
- Ohlášení výpadu aspoň 0,3 s (pravidlo 95): `tune_burst_telegraph` výchozí 0,4, rozsah F1 0,3–0,6; nižší hodnotu z presetu nebo `--tune` zombie zvedne na 0,3.
- Buffer přeskoku (pravidlo 94): `Player.tune_vault_buffer` 0,3 s (F1 0–0,5) jen pro mezerník, ostatní akce dál `tune_input_buffer`.
- Minutý roh cesty je splněný (pravidlo 93): bod cesty se odškrtne v okruhu `tune_waypoint_reach` (0,35 m, F1 0,2–1,0) nebo když je roh za zombií; zombie dál než `tune_path_max_distance` (1,0 m, F1 0,5–3) od úseku cestu přepočítá. F3 kreslí cestu, aktuální bod a odškrtnuté rohy. Nová metrika „návrat k odškrtnutému rohu“ (`Events.zombie_waypoint_returned`, záznam `wp_return`, tabulka „Cesta“ v `analyze_runs`) a bot H7 `house_corner` (roh domu, obrat 90°). H1 po 20: 18/20 chycen, medián 6,3 s, návraty 0, kmitání 0.
- A/B naslepo (pravidlo 97): presety `feel_p1.json` / `feel_p2.json`, klíč v `docs/playtests/ab_klic.md`.
- `co_zkusit.md` (pravidlo 99): otázky „Chápal jsi, co zombie ví?“ a „Chovalo se něco jinak, než bys čekal?“.
- Záznam pokusů zapisuje preset (pro `tools/feel_curves.py`, P1 vs P2): hlavička `run` a každý `attempt` mají `preset` a `tune` (hodnoty `Player.tune_*` z presetů), přepnutí presetu za běhu (`TuningPanel.apply_preset`, `Events.tuning_preset_applied`) zapíše událost `preset`. Vzorek hráče má navíc rychlost `vx`, `vz` a směr vstupu `ix`, `iz`.
- Metrika „z klidu na 90 % běhu / sprintu“ (pravidlo 89) počítá jen čistý rozjezd: běh (sprint) zmáčknutý už při prvním kroku z klidu. Dřív u hráče, který jde a Shift zmáčkne později, měřila hlavně okamžik stisku Shiftu.

### Zombie podle knih (0.0.3e, pravidla 79–85, 87, 88, 2026-12-17)
- Bot „heavy“ (O1z, V1z) už nekope z drženého nápřahu (hra takový kop od pravidel 66 a 67 zahodí s gestem „nejde“), o kopu rozhodne před nápřahem.
- Upřesnění pravidel 80 a 83 (H1 sloup): zombie zblízka zatáčí ostře i když hráče vidí, pokud cesta k němu vede kolem rohu překážky; v honičce s hráčem do `tune_close_range` kroužení neobrací. Bot H1 (chůze kolem sloupu): 0/20 → 18/20 chycen.
- Dojití (pravidlo 84): ve WANDER, INVESTIGATE a SEARCH zombie od `tune_arrive_slow_radius` (2 m, F1 0–4) před cílem zpomaluje úměrně vzdálenosti až na `tune_arrive_min_factor` (0,3, F1 0,1–1) rychlosti. Nahrazuje dosavadní zpomalení ve WANDER (poslední metr, 40 %). CHASE nezpomaluje.
- Kroužení (pravidlo 83): zombie v CHASE nebo SEARCH, která se otočí o víc než 360° za `tune_loop_detect_time` (4 s, F1 2–8) a neodejde dál než `tune_loop_radius` (3 m, F1 2–5), obrátí na `tune_loop_reverse_time` (1,5 s, F1 0,5–3) směr obcházení kolem středu kroužení. F3 ukáže „OBRACÍ KROUŽENÍ“.
- Ostré otáčení zblízka (pravidlo 80): zombie v CHASE, která hráče nevidí (zná ho z hluku nebo jen dotekem) a je do `tune_close_range` (2,5 m, F1 0–4) od jeho posledního známého místa, mění rychlost až o `tune_close_accel` (30 m/s², F1 8–40) místo `tune_chase_accel`. Když vidí, přestřelení beze změny.
- Nadbíhání se vypne (pravidlo 81), když paprsek k předpovězenému bodu narazí do překážky (dřív se bod jen zkrátil před zeď) nebo je hráč do `tune_close_range`; zombie pak míří přímo na hráče nebo na slyšené místo.
- Krok zblízka spustí honičku (pravidlo 82): krok hráče (ne plížení) slyšený do `tune_step_chase_range` (2,5 m, F1 0–4) dá CHASE místo INVESTIGATE, i přes hysterezi hledání. Důvod v F3 „krok“.
- Dotek (pravidlo 79): do `tune_touch_range` (1,0 m, F1 0–1,5) zombie hráče cítí bez paprsku, přes sloup i roh, plížícího jen do `tune_close_sense_sneak` (0,8 m). Nad dotekem platí blízký smysl s paprskem jako dosud. Přechod z doteku má v F3 důvod „dotek“.
- Stabilní los pádu (pravidlo 85): pád po přelezení se losuje jednou na jeho začátku z generátoru zombie (`_rng`, dřív globální `randf()` na konci), takže boti se stejným seedem dají stejný výsledek. F3 během přelézání ukáže „přelézá: spadne / nespadne“. Spadne jen zombie, která je na konci přelezení pořád v CHASE (jako dosud).
- Důvod přechodu stavu (pravidlo 88): `Brain.next_state` vrací `reason` (`Brain.Reason`: viděla, dotek, krok, hluk, ztratila, došla, hledání vypršelo, chycení, pustila, vyrušení, zásah, skript, reset), `Events.zombie_state_changed` ho nese jako 4. parametr. F3 ho ukáže za stavem („CHASE 1.2 ← viděla“), záznam pokusů ho píše do `zstate` jako `why`, `analyze_runs` hlásí nový nález „kmitání“ (víc než 2 přechody CHASE ↔ SEARCH jedné zombie za 1 s).
- Hluk má zdroj (pravidlo 87): `Events.noise_emitted(position, radius, source)`, hráč posílá sebe, svět null. Zombie vlastní hluk neslyší, dosah hluku kontroluje před paprskem zdi (vzdálený hluk paprsek nestojí), hluk jiné zombie bere s poloměrem × `tune_zombie_noise_factor` (1,0, F1 0–1) a nikdy z něj nevznikne ani nepokračuje CHASE.

### Ovládání podle knih, hráč (0.0.3e, pravidla 65–78, 89, 90, 2026-12-17)
- Čtyři zrychlení místo jednoho (pravidlo 70, nahrazuje `tune_acceleration`): rozjezd pod chůzí `tune_accel_initial` 60 (chůze za 0,06 s), nad chůzí `tune_accel` 20 (90 % sprintu za 0,18 s), zpomalení i po puštění kláves `tune_decel` 45 (brzdná dráha ze sprintu 0,47 m), zatáčka a obrat `tune_reverse_accel` 70 (obrat o 180° ze sprintu na 90 % za 0,23 s). Náklon těla bere jako plný `tune_reverse_accel`. Čistá logika `scripts/player/player_motion.gd`.
- Přeskok už nezrychlí (pravidlo 71): po dopadu hráč pokračuje rychlostí před skokem, nejvýš ale cílem režimu, který právě drží (sprint pustil → běh nebo chůze; bez směru zůstane stát). Shift a směry se čtou i během přeskoku.
- Sprint bez čekání (pravidlo 68, nahrazuje pravidlo 8): ve variantě A dá stisk Shiftu sprint od prvního snímku; puštění do `tune_sprint_tap_time` (0,2 s) je dál ťuk a přepne běh, pozdější puštění sprint ukončí a vrátí stav přepínače. Varianta B beze změny.
- Každý stisk odpoví (pravidla 65–67): buffer vstupu `tune_input_buffer` 0,15 s (mezerník, LMB, RMB, E jedno místo u hráče, Q/R vlastní místo u kamery, nejvýš 1 otočka ve frontě) a tabulka stav × vstup; stisk, kdy zámek trvá déle, dá gesto „nejde“ (vizuál cukne do strany o `tune_deny_shake` 0,06 m na `tune_deny_time` 0,12 s, tupý zástupný ťuk jen pro hráče). Shift u vyčerpaného hráče dá gesto a pulz oblouku výdrže. Mezerník u hrany, kde přeskok ještě nejde, nechá hranu bliknout a přeskočí, jakmile to jde. Stisky během přeskoku se odloží (dřív propadly), Q/R během rotace taky. Kop během nápřahu dá gesto (dřív nápřah zrušil). Čistá logika `scripts/player/input_buffer.gd`.
- Měření pohybu (pravidlo 89): F2 `[auto]` řádek a záznam pokusu (událost `move`) mají průměrný čas z klidu na 90 % běhu a sprintu, brzdnou dráhu ze sprintu, čas obratu o 180° (ze skutečného pohybu hráče) a počty odložených, z bufferu provedených a zahozených stisků podle akce. Čistá logika `scripts/player/move_metrics.gd`.
- Presety pro A/B naslepo (pravidla 90, 97): `game/presets/feel_p1.json` a `feel_p2.json`, jeden pevný (všechna čtyři zrychlení 65, bez bufferu, bez náklonu), druhý živý (výchozí hodnoty); co je co, je v `docs/playtests/ab_klic.md` a režisér se to dozví až po verdiktu. Přepnutí = `preset_name` ladicího panelu, nebo vložit klíče do `default.json`. Test hlídá, že klíče míří na existující `tune_*` hráče a právě jeden preset má výchozí hodnoty.
- Kroky podle skutečné rychlosti (pravidlo 72): krok (hluk pro zombie) jen při skutečné vodorovné rychlosti aspoň `tune_step_min_speed` 0,5 m/s, proti zdi se „neběží na místě“. Nový signál `Events.player_stepped(player, mode)`.
- Animace bez klouzání (pravidlo 73): běh, sprint a unavený běh hrají pod skutečnou rychlostí `tune_run_clip_min` 3,0 m/s (na `PlayerVisual`) klip chůze.
- Zvuky těla jen pro hráče (pravidla 77, 78, výjimka z K7): zástupný syntetický „ťap“ při každém kroku (ve stejné chvíli jako hluk pro zombie), hlasitost `tune_step_volume_db` −12 dB pro běh, plížení −18, chůze −6, sprint +3 dB proti ní; tupý „dup“ při dopadu po přeskoku `tune_land_volume_db` −8 dB, unavený o 4 dB hlasitější. Nový signál `Events.player_landed(player, tired)`. Přehrávač `scenes/player/player_body_sound.gd`, zombie nic navíc neslyší.
- Prostor, ve kterém jde rychlost vidět (pravidla 74, 75): hřiště má dlaždice 1 × 1 m ve dvou šedých z palety (`beton_svetly`, `beton`, textura 2 × 2 px vytvořená v kódu) a bílé sloupky 0,15 × 1 × 0,15 m po 6 m podél zdí (`scripts/level/floor_pattern.gd`, greybox). Kamera: `distance` je teď `tune_camera_distance`, výchozí 14 m (dosud 18), F1 10–22; zoom kolečkem beze změny.
- Viditelné režimy (pravidlo 69, i mimo debug build): se zapnutým přepínačem běhu (varianta A) leží 0,9 m před postavou bílá čárka ve směru natočení, při přeskoku a po vypnutí zmizí. Unavený běh shrbí postavu dopředu o `tune_tired_hunch` (10°, F1 0–20) navíc k náklonu. Zamčený sprint ukazuje červený oblouk a pulz z pravidla 65. Ztmavení kapsle při plížení zatím ne, nejdřív QA ověří čitelnost přikrčení z 14 m.
- Hřiště pohybu (pravidlo 76): v menu F6 (aréna) scénář 6 „Hřiště pohybu“ přepne na scénu `scenes/level/movement_playground.tscn` bez zombií: čtverec 40 × 40 m s dlaždicemi a sloupky, sloup 1 × 1 a 2 × 2 m, řada tří aut s mezerami 1,6 m, nízký přelezitelný plot, slalom pěti sloupků po 3 m a rovinka 30 m s bílou čarou po metru (rozložení `scripts/level/movement_course.gd`). Tam F4 = hráč na start a nové měření pohybu, F6 = zpět do arény s menu, F7 = hřiště se zombiemi. Dveře přibudou, až budou existovat. Kouřový test projede i tuto scénu.

### Živý pohyb (0.0.3e, pravidla 58–64, 2026-12-17)
- Vyčerpání už neshodí hráče do chůze: do odemčení výdrže běží unaveným během `tune_tired_run_speed` 4,0 m/s (3,5–4,5), bez čerpání i doplňování, kroky jako běh. Nový režim `Stamina.Mode.TIRED_RUN`; F3 ukazuje „UNAVENÝ BĚH“, záznam pokusů `tired_run`, `analyze_runs --by-scenario` má tabulku „Výdrž“ (vyčerpané pokusy, podíl unaveného běhu a sprintu).
- Sprint vydrží déle: `tune_sprint_drain` 25 → 15, `tune_unlock_at` 30 → 15, `tune_regen_delay` 1,0 → 0,5.
- Výdrž je vidět i mimo debug build: oblouk na zemi kolem hráče (greybox, bez stínování), plný se po 1 s schová, pod 30 % oranžový, při vyčerpání červený a pomalu bliká. Čistá logika `scripts/player/stamina_ring_logic.gd`.
- Vyčerpaný hráč oddychuje (zástupný zvuk `Synth.breath_samples`), jen zvuk, žádný hluk pro zombie.
- V běhu, unaveném běhu a sprintu se postava natáčí po směru pohybu, ke kurzoru jen při míření, úderu, nápřahu a kopu (úder ze sprintu jde dál na kurzor); v chůzi, plížení a ve stoje vždy ke kurzoru. Přepínač `tune_face_move_when_running` (1 = zapnuto) v F1.
- Chůze a plížení pozpátku (víc než 110° od natočení) jsou pomalejší `tune_backpedal_factor` 0,75 a animace chůze běží pozpátku; F3 připíše „pozpátku“.
- Procedurální náklon těla podle zrychlení (jen obraz, kolize a natočení beze změny): hráč `tune_lean_max` 8°, `tune_lean_speed` 10; zombie `tune_lean_max` 6°, `tune_lean_speed` 10 (plný náklon při `tune_chase_accel`). Čistá logika `scripts/anim/body_lean.gd`.

### Tělo a útěk, část 1 (0.0.3e, 2026-12-17)
- Běh 4,5 m/s (stejně jako zombie v CHASE): čerpá výdrž 2/s (asi 50 s z plné), během něj se nedoplňuje, krok 12 m po 0,42 s. Na nule běh i sprint přejdou do chůze do 30 výdrže. Zrychlení hráče 18 → 65 m/s² (sprint z klidu do 0,1 s, stejně brzdění a obrat).
- Ovládání sprintu, přepínač `tune_sprint_scheme` v F1: **A** (výchozí) ťuk Shiftu přepne běh, držený Shift = sprint, po puštění zpět běh/chůze podle přepínače, přepínač se vypne po 1 s stání; **B** držený Shift = běh, dvojité ťuknutí směru při Shiftu = sprint, dokud hráč drží směr. Čistá logika `scripts/player/sprint_input.gd`.
- Nové `tune_*` hráče (F1, `Player`): `tune_run_speed` 4,5, `tune_run_drain` 2, `tune_sprint_drain` 25, `tune_stamina_regen` 15, `tune_regen_delay` 1, `tune_unlock_at` 30, `tune_run_step_noise` 12, `tune_run_step_interval` 0,42, `tune_sprint_scheme` 0, `tune_sprint_tap_time` 0,2, `tune_sprint_double_tap` 0,3; `tune_acceleration` 18 → 65.
- Bot umí režim `run`, záznam pokusů zapisuje režim `run`.
- Zombie má setrvačnost: v CHASE se vektor rychlosti mění nejvýš o `tune_chase_accel` (8 m/s², rozmezí 5–14), takže při ostrém uhnutí hráče přestřelí (na rovině při 4,5 m/s asi 1,8 m, při 6 m/s asi 3 m; s předvídáním směru méně). Kulhání se v CHASE započítá do požadované rychlosti.
- Opakovaný ohlášený výpad zombie (K3): v CHASE, když vidí hráče do `tune_burst_trigger_distance` (10 m), se 0,4 s ohlásí (vrčení, předklon, světlá barva, běží dál rychlostí CHASE), pak 2,5 s běží 6 m/s, pak 7 s pauza; dál se opakuje. Nové `tune_burst_telegraph` 0,4 (0,25–0,6) a `tune_burst_trigger_distance` 10 (6–14); `tune_burst_duration` 3,0 → 2,5 (1,5–3,5), `tune_burst_cooldown` 6 → 7 (5–12, nově od konce výpadu), `tune_burst_speed` 6 (5,5–7). Signály `Events.zombie_burst_telegraphed`, `zombie_burst_started`, `zombie_burst_ended(missed)`; záznam pokusů píše `burst` a `burst_end`.
- Přeskok a přelézání: nová akce `vault` = **mezerník**. Přelezitelná překážka je uzel `Vaultable` (`scenes/level/vaultable.gd`, 0,8–1,2 m vysoká, nejvýš 0,5 m silná); na hřišti je jí nízký plot 0,9 m, zídky 2 m a auta ne. Hráč do 1 m od hrany s pohybem k plotu do 45° přeskočí za 0,45 s (bez dost výdrže 0,8 s a výdrž klesne na 0), stojí 10 výdrže, hluk 12 m, během přeskoku neřídí, neútočí ani nesbírá. Do 2 m se hrana zvýrazní žlutým pruhem. Zombie plot nepeče do navmesh, takže přes něj vede cesta: zombie ho za 1 s přeleze (nechytá, neotáčí se) a v CHASE s pravděpodobností 0,3 spadne a leží 1 s (stejné ležení jako sražení, zásahy na hlavu, pak odolnost).
- Nové `tune_*`: hráč `tune_vault_reach` 1,0, `tune_vault_angle` 45, `tune_vault_hint_distance` 2,0, `tune_vault_time` 0,45, `tune_vault_tired_time` 0,8, `tune_vault_stamina` 10, `tune_vault_noise` 12; zombie `tune_climb_time` 1,0, `tune_climb_fall_chance` 0,3, `tune_climb_fall_time` 1,0.
- F2 `[auto]` řádek končí měřením těla (pravidlo 56): `honička X s` (doba, kdy je zombie scénáře v CHASE), `výpady`, `minuté` (výpad skončil bez chycení), `přeskoky`, `přelezení`, `pády`.
- F3: azurový pruh na hranách přelezitelných překážek, u hráče „PŘESKOK“ a počet přeskoků. Záznam pokusů píše `climb` (`fell`) a `vault` (`tired`), signály `Events.zombie_climbed` a `Events.player_vaulted`. Ruční smoke `game/tests/fence_smoke.gd` (zombie přeleze plot a spadne, hráč přeskočí).
- F3 u zombie v CHASE: rychlost (m/s), fáze výpadu s odpočtem, rozběhnuté a poslední přestřelení (m), azurová čára rychlosti a bílá požadované rychlosti.
- Odstraněno: klamný manévr (`tune_feint_chance` 0,4), skriptované přeběhnutí (`tune_chase_overrun` 2,0), hystereze strany objíždění (`tune_side_commit` 0,8) a kroužení (`tune_circle_time` 3,0). Zombie v CHASE vždy bere nejkratší cestu k místu, kam hráč míří. F3 u CHASE už neukazuje přeběhnutí ani fintu.

### Rychlejší smyčka hraní (2026-12-17)
- F8 = panel „Co zkusit“ vpravo nahoře (jen debug build, hřiště a aréna): krátký seznam z `docs/playtests/co_zkusit.md`, co má režisér v téhle verzi vyzkoušet. Ukáže se při startu, F8 ho skryje.
- `python tools/hraj.py` vypíše seznam a spustí hru; `--ready "<kousek>"` pošle notifikaci ve Windows, že je verze připravená ke hraní.
- `/postav` staví po kouscích s hraním mezi nimi a před předáním pouští boty proti cílům specifikace.

### Hřiště (2026-12-16)
- Hlavní scéna (F5 v editoru) je hřiště `scenes/level/playground.tscn`: 3 zombie od startu bloudí, každý pokus stojí na náhodných místech aspoň 12 m od hráče, 4 m od sebe, mimo zdi a kryty a zády k hráči. Bez proměny souseda, předměty obrany leží na zemi.
- Greybox kryty jen na hřišti: 2 zídky 2 m, 2 auta 4,2 × 1,8 × 1,5 m (zakryjí výhled) a nízký plot 0,9 m (výhled nezakryje, překáží v cestě). Navmesh se peče i z nich, body zájmu procházení zůstávají dosažitelné.
- F4 = nové náhodné rozestavení + reset hráče a předmětů, Shift+F4 = stejné rozestavení znovu, F5 = další zombie, F7 = přepnutí hřiště ↔ scénář proměny (`zombie_arena.tscn`, jen debug build; do sloučení s `main` 2026-12-17 to bylo F6, to je teď menu scénářů). Chycení drží jako obrana 12.5 („CHYCEN – F4 / Shift+F4“), F3 ukazuje pokus, rozestavení a živé zombie.
- Nové `tune_*` (F1, uzel `Playground`): `tune_zombie_count` 3, `tune_spawn_min_distance` 12 m. Ostatní zombie přebírají ladění první (`Zombie.*`).
- Záznam pokusů: `attempt` na hřišti nese `mode: "playground"` a `layout_seed`. Scénář proměny a boti beze změny.
- Čistá logika `game/scripts/level/playground_spawn.gd`, 8 testů v `test_playground.gd` + 3 testy krytů v `test_zombie_arena.gd`, headless smoke `game/tests/playground_smoke.gd`.

### Nástroje režiséra a studia
- Sochání postav v Blenderu: šablony `art/templates/sochani_muz.blend` a `sochani_zena.blend` (Human Base Meshes, CC0) s fasetovým náhledem a herní kamerou, generátor `art/blender/setup/sculpt_template.py`, nastavení tabletu `tablet_prefs.py`, tahák `docs/sochani-tahak.md`.
- Blender MCP (oficiální, Blender Lab, v1.0.3, GPL-3.0-or-later): tým vidí do otevřeného Blenderu (souhrny, screenshoty, náhled z herní kamery, spuštění kódu); addon v uživatelském Blenderu, server jako `uv tool`, jen localhost:9876; ADR 0007.
- Tripo MCP (hostovaný server Tripa, HTTP, user scope): tým generuje základní tvary postav z našich konceptů přímo z Claude Code; kredity jen se souhlasem režiséra; dodatek ADR 0002.
- Základy postav z Tripa přes MCP (jen front + back, Smart Mesh Nexus v2, kolem 5k tri, s texturou) v `art/source/tripo/`: stavbař zdravý, babička zdravá i infikovaná, pokladní zdravá i infikovaná, postava zdravá, infikovaný, záchranářka zdravá i infikovaná. Do hry půjdou až po úpravě týmem.
- Pět quad modelů pro ZBrush z Tripa (muž v bundě, čtyři dědové) v `art/source/tripo/zbrush/`: jeden objekt, 1,8 m, Y nahoru, s texturou; postup v `art/source/tripo/README.md`.
- Pravidlo „nejdřív zábava“ (jen greybox do 0.1.0) a milník 0.0.3c Proměna a útěk v roadmapě.
- `tools/level_plan.py` + `/level`: 2D plán úrovně (JSON → HTML) před 3D greyboxem; vzor `docs/levels/zombie_arena.json`.
- `tools/review_board.py` (task „ZDZ: Review board“): náhledy, screenshoty a reference vedle sebe, Schválit / Přepracovat + poznámka → `docs/review/verdicts.json`.
- `docs/godot-prohlidka.md`: prohlídka Godot editoru (12 kroků).
- Devlog: `/devlog`, `docs/devlog/`, ve hře F12 (screenshot) a Shift+F12 (záznam snímků), `tools/capture.py gif`. 6 + 4 testy.
- Specifikace 0.0.3c Proměna a útěk (`docs/design/promena_a_utek.md`): kousnutí, proměna do ~15 s. Plán úrovně umí body scénáře (`markers`).
- CI hlídá i pracovní větve `exp/**` a instaluje Pillow pro test `tools/capture.py` (CI na `main` kvůli němu padalo).
- Agent `gameplay-programmer` si API Godotu ověřuje v běžícím editoru (`mcp__godot-ai__api_manage`), nepíše ho z paměti.
- Scénáře pro hraní (F6, jen debug build): menu s 5 situacemi (od začátku, kousač vybíhá, proměna za 3 s, zombie vstává u hráče, zombie bloudí). Číslo nebo klik spustí nový pokus rovnou v situaci, F4 ji opakuje. `scripts/debug/scenarios.gd`, `NeighbourBrain.path_to`, 7 testů.
- Kouřový test `tools/smoke_test.py`: hlavní scéna bez okna, F6 a výběr klávesou, pak všechny scénáře po 3 s; selže na pádu, chybě v logu nebo nedoběhnutí. Běží v `run_tests.py`, tedy před commitem i v CI. 3 testy čtení logu. Od sloučení s hřištěm (2026-12-17) projede scénáře v aréně (`zombie_arena.tscn`, menu je jen tam) a pak hlavní scénu (hřiště) na 600 snímků přes `--quit-after`; +4 testy vyhodnocení běhu.
- Záznam pokusů (jen debug build): uzel `RunRecorder` v aréně píše každý start hry do `user://runs/<datum_čas>.jsonl` vzorky hráče a zombie (`tune_record_interval` 0,1 s, F1) a události (hluk se zdrojem, údery, zásahy, předměty, chycení, změny stavu zombie a souseda, poznámky F2, výsledek pokusu). `tools/export_runs.py` je zkopíruje do `docs/playtests/runs/`, `tools/analyze_runs.py` z nich udělá souhrn `.md` s automatickými nálezy (kroužení, ztráta zblízka, konec hledání u hráče, zaseklá zombie, víc zombie) a `--html` mapu shora. Nové signály `attempt_started`, `zombie_state_changed`, `playtest_note_added`. 8 + 18 testů, headless smoke `game/tests/run_recorder_smoke.gd`.
- Bot scénáře (jen nástroj, ne hra): `python tools/bot_runs.py [--scenario JMÉNO|ID|all] [--repeat 5] [--out DIR]` pustí headless arénu, bot odehraje scénáře z `game/tests/bot_scenarios.json` (20 scénářů s ID z `docs/playtests/scenare.md`: H1–H4, S1–S4, P1–P3, O1–O5, O7, V1, V2, R1) přes vstupy hráče a záznam `RunRecorder` nese u pokusu `scenario`, `sid`, `seed`, `rep`. Výsledek je `docs/playtests/runs/bots/<datum_čas>/vysledky.md` (tabulka po scénářích, do gitu), surová `.jsonl` vedle (gitignore). `tools/analyze_runs.py --by-scenario` (výsledky C/E/K/U/T, medián do chycení, zásahy/údery, ztráty zblízka, SEARCH, nalezen, chycen, kdy si zombie všimla). Baseline před chytřejší honičkou: `docs/playtests/runs/bots/2026-12-16_15-26/vysledky.md`. `RunRecorder.attempt_tags` a `log_event`, `TurnScenario.save_machine_lines` (bot nepíše do F2 poznámek). 7 + 6 + 5 testů; běh botů není v `run_tests.py`.

### Chytřejší honička a hledání (0.0.3d, čeká na playtest)
- Spec `docs/design/zombie_honicka.md`, P1 + P2. Zombie, které hráč zmizí z dohledu do 5 m po cestě, ho ještě 1,5 s sleduje „stopou“ (kroky, dech; jen po navmesh, nikdy skrz zeď) a míří na místo, kde hráč bude za 0,5 s (bod zkrácený před zeď). Stranu obejití překážky drží aspoň 0,8 s (žádné cukání), v honičce se otáčí rychleji (14 rad/s). Na místě ztráty doběhne ještě 2 m ve směru útěku a rozhlédne se.
- Hledání trvá 18 s (dřív 6 s): 3–4 dosažitelné body do 5 m kolem posledního místa, přednostně ve směru útěku (±60°). U každého bodu se 1,5 s zaposlouchá se sluchem ×1,5 (stojícího hráče neslyší nikdy, plížení za zdí jen do 1,5 m). Pak se 30 s potuluje v okolí do 10 m od středu hledání.
- P2: finta – když zombie 3 s obíhá překážku bez postupu, s pravděpodobností 0,4 zkusí druhou stranu (zrcadlená první zatáčka). Předpověď z kroků – bez zraku a stopy míří podle rychlosti ze dvou posledních slyšených kroků o `v × 0,5 × 0,6` dopředu.
- F3: „STOPA“, „DOBÍHÁ“, „FINTA“ s odpočtem a počet změn strany v honičce; „HLEDÁ n/m · čas“, „POSLOUCHÁ“, body hledání, střed a dohledávání. Řádek „[auto]“ F2 končí „hledání N, nalezen při hledání M, stop K, chycení ve stopě L“ (nový signál `Events.zombie_track_started`).
- Oprava z playtestu 15:55: zasažená zombie přejde do honičky hned (zapotácená dál stojí) a hluk zblízka ji už nepřepíná mezi SEARCH a INVESTIGATE každý snímek (nejkratší doba ve stavu 0,5 s).
- Nové `tune_*` na zombie (F1): `tune_chase_turn_speed` 14, `tune_lead_time` 0,5, `tune_track_time` 1,5, `tune_track_radius` 5, `tune_chase_overrun` 2, `tune_side_commit` 0,8, `tune_search_points` 4, `tune_search_radius` 5, `tune_search_path_max` 8, `tune_search_cone` 60, `tune_listen_time` 1,5, `tune_listen_hearing` 1,5, `tune_linger_time` 30, `tune_linger_radius` 10, `tune_circle_time` 3, `tune_feint_chance` 0,4, `tune_noise_lead_factor` 0,6, `tune_state_min_time` 0,5; změněné `tune_search_time` 6 → 18, `tune_search_extrapolate` 3 → 4.
- Čistá logika `game/scripts/zombie/hunt_logic.gd`, 21 testů v `test_zombie_hunt.gd` (včetně simulace úkrytů nad geometrií arény) a rozšířený test strojového řádku. Měření botů před a po: `docs/playtests/runs/bots/2026-12-16_15-42/vysledky.md` (nové scénáře S8 `gap_escape`, S9 `corner_escape`).

### Obrana (0.0.3d, čeká na playtest)
- Na aréně leží 8 předmětů (židle, kbelík, láhev, lať, pánev, nůž, páčidlo, kladivo), greybox kvádry a válce v barvě materiálu. `E` sebere / vymění (nad předmětem popisek „E: vzít …“), `G` položí k nohám (hluk podle hmotnosti a materiálu), levé tlačítko myši = úder ve směru natočení, s prázdnýma rukama odstrčení.
- Předmět je datový záznam `ItemData` (`game/data/items/*.tres`) se šesti fyzikálními čísly; poškození, dosah, čas do zásahu, cyklus, stamina, zapotácení, odhoz, hluk zásahu, výdrž a hluk upuštění se počítají vzorcem (`weapon_stats.gd`). Páčidlo zabije na 3 rány, kladivo na 5, nůž na 6, ostatní zombii jen zdrží.
- Úder stojí staminu (bez ní je unavený: slabší a pomalejší), během cyklu je hráč pomalejší. Zásah nic netušící zombie má dvojnásobné poškození. Zásah zombii zapotácí a odhodí, pak je 0,8 s odolná a jde rovnou po hráči. Zombie se zdravím 0 si lehne a zešedne. Předmět se opotřebí, na 25 % výdrže zčervená, pak se rozbije (hluk).
- Pokus má nový výsledek `KILLED` a měření boje (bojoval, údery, zásahy, předměty, rozbito, největší hluk, „úder a útěk“); F4 vrací předměty, prázdné ruce a plné zdraví zombie. F3: statistiky drženého předmětu, kužel úderu, pruh zdraví a odpočet zapotácení nad zombií.
- 34 hodnot `tune_*` na uzlu `Player/Melee` a `tune_health`, `tune_stagger_immunity` na zombie (F1). Nové akce `attack` (LMB) a `drop` (G), signály `zombie_hit`, `zombie_killed`, `item_picked`, `item_dropped`, `item_broken`, `melee_swing`. Pilíř 2 hlídají testy (žádný předmět nezabije pod 3 zásahy, jednou ranou ani zezadu, nejrychlejší zabití ≥ 2 s). 31 nových testů.
- P2 (jen debug build): F5 postaví ladicí druhou zombii na pevné místo [8, −11] (převezme ladění první zombie a jde prověřit místo hráče), F4 ji odstraní. Každý dokončený pokus se sám zapíše do F2 poznámek jako řádek „[auto] pokus N: VÝSLEDEK …“ s měřením boje.
- Po QA (kolo 1): zombie v dosahu chycení nejdřív 0,4 s dělá výpad (předklon, F3 „VÝPAD“), chytí jen hráče, který je na jeho konci pořád do 1,3 m, a zásah se zapotácením výpad zruší; okno na úder proti běžící zombii je 0,28–0,45 s místo 1–2 snímků (BUG-17). Plížícího se hráče cítí zombie zblízka jen do 0,8 m, takže nůž, kladivo i pánev zezadu dají × 2 (BUG-16). Upuštěný předmět nespadne do zdi ani za ni a sebrat nejde přes zeď (BUG-18). F3 kužel se ukáže u každého úderu (BUG-19). Tabulka ve specifikaci opravena (BUG-20). Nové `tune_grab_windup` 0,4 s, `tune_grab_lunge_reach` 0,3 m, `tune_close_sense_sneak` 0,8 m na zombie (F1), 5 nových testů.
- Po QA (kolo 2): krok plížení (2 m) už zombii na dálku neotočí, otočení za zvukem spouští jen hluk od 3 m (`tune_glance_min_radius` na zombie, F1), chůze a sprint dál ano. Hráč, který stojí a drží Ctrl, se pro blízký smysl zombie počítá jako plížící (0,8 m). V reálné hře dá plížení zezadu × 2 ve většině pokusů: nůž 98/104, kladivo 95/107, pánev 93/110, páčidlo 79/115, láhev 94/102 (BUG-16). 2 nové testy.
- Boj kolo 2, část A (míření a pocit zásahu, `docs/design/obrana.md` sekce 11): úder míří ke kurzoru v okamžiku kliknutí, tělo se tam hned otočí a směr drží do zásahu (pravidla 35–36). Kužel 120° a tolerance dosahu 0,2 m (37). Na zemi je výseč dosahu drženého předmětu, při zásahu blikne (38). Otáčení těla 25 rad/s, během úderu 0,7 rychlosti (39). Zásah má hit-stop hráče a zasažené zombie (bez `Engine.time_scale`, páčidlo ~0,09 s, nůž ~0,04 s), bílý záblesk zombie, otřes kamery útočníka, greybox třísky (barva předmětu + tmavě červená, 12 při rozbití) a zvuk syntetizovaný v kódu podle materiálu (šum + doznívající tón, bez zvukových souborů) (63–67). F3: výsledek posledního úderu a zásahy/údery hráče v %, poměr i v souhrnu pokusu a v řádku „[auto]“ F2. Zóny zásahu, indikátor výšky a pády jsou část B.
- Nové `tune_*`: `Player.tune_turn_speed`; `Melee.tune_hit_arc`, `tune_swing_move_slow`, `tune_reach_tolerance`, `tune_ring_flash_time`, `tune_hitstop_base/per_joule/max`; `Zombie.tune_hit_flash_time`; `CameraRig.tune_shake_per_joule/max/time`; nový uzel `HitFeel` (`tune_chips_per_joule`, `tune_chips_max`, `tune_hit_volume_min_db/max_db`). `HitInfo` (záznam zásahu) nese `Zombie.take_hit` a `Events.zombie_hit`; `Events.item_broken` má navíc místo rozbití. 10 nových testů (`test_hit_feel.gd`, `test_synth.gd`, míření v `test_melee.gd`, poměr v `test_neighbour.gd`).
- Oprava BUG-22: úder se do „úderů“ počítá už při zahájení (stamina strhnutá), takže úder, který chycení přeruší před zásahem, snižuje poměr zásahů. F3 a řádek „[auto]“ F2 ukazují navíc „přerušeno n“. Nové signály `melee_swing_started` a `melee_swing_interrupted`, 2 nové testy a 2 rozšířené.
- Shift+F4 (`scenario_quick_restart`, jen debug build) = rychlý reset do boje: vše jako F4 (hráči na startu, předměty zpět, F5 zombie pryč, uzavření pokusu), ale soused je rovnou proměněná zombie s plným zdravím, bez kousače a fází proměny, 7 m od startu hráče směrem k domu souseda (`tune_quick_reset_distance` na sousedovi), a hned hráče honí. Pokus má v řádku „[auto]“ příznak „(quick)“ a souhrn F3 ukazuje „rychlý reset N“. `InputActions` umí klávesu s modifikátorem (`KEY_F4 | KEY_MASK_SHIFT`). 4 nové testy.

### Nápřah a kopnutí místo pruhu míření (0.0.3d obrana sekce 14, čeká na playtest)
- Spec `docs/design/obrana.md` sekce 14 (pravidla 106–112). Ukazatel výšky rány (pruh, značka, třes, strach v míření) zrušen i s kódem, testy a `tune_*` (`tune_aim_speed*`, `tune_aim_jitter*`, `tune_fear_*`, `tune_zone_head_size`, `tune_zone_legs_size`, `tune_head_zone_exposed`), kruh strachu z F3 pryč.
- Levé kliknutí = rychlá rána do trupu. Podržet levé = nápřah do hlavy: nabíjí se 0,5 s × (1 + 0,3 × setrvačnost), stav ukazuje výseč dosahu (vnitřní výseč roste, plná zčervená). Puštění po plném nabití = hlava (silná rána srazí), dřív = trup. Plný nápřah jde držet libovolně dlouho, připravený úder 12.3 platí, chycení, E a G nápřah zruší, hráč jde × 0,85.
- Pravé tlačítko = kopnutí do nohou (nová akce `kick`), s předmětem i bez: nápřah 0,25 s, zotavení 1,0 s, dosah 1,1 m, stamina 12, poškození 5, hybnost 18 (podrazí, když zombie nemá odolnost), hluk jako úder; do ležící zombie jen poškození. Greybox noha u hráče.
- Ležící a vstávající zombie dostane každou ranou předmětem zásah do hlavy (strop 0,48 platí). Zombie leží 2,0 s a vstává 0,3 s (dřív 3,0 a 1,0, naladěno botem).
- BUG-31: F3 nad zombií „PODRAŽENA / SRAŽENA, padá / leží x s / vstává“, spodní text hráče přidá „PODRAŽENA“ / „SRAŽENA“ k zásahu, který shodil. BUG-30: parametr `layout_seed`.
- Nové `tune_*` (`Player/Melee`): `tune_heavy_charge_time` 0,5, `tune_heavy_charge_inertia` 0,3, `tune_kick_windup` 0,25, `tune_kick_recovery` 1,0, `tune_kick_range` 1,1, `tune_kick_stamina` 12, `tune_kick_damage` 5, `tune_kick_impulse` 18. Změněné: `Zombie.tune_down_time` 3,0 → 2,0, `tune_get_up_time` 1,0 → 0,3. `tune_aim_click_time` je jen prodleva, než se ukáže nabíjení.
- Bot: taktiky `"aim": "heavy"` (O1z, V1z) a `"kick"` (nový K1), krok `fight` umí `until_down`, `bot_runs.py --tune` přepíše i `tune_*` boje. `analyze_runs` počítá kopnutí a útěk po podražení. Boti 20× (`docs/playtests/runs/bots/2026-12-16_kolo2c`): O1z KILLED 10/20, O1 0/20, V1z CAUGHT 20/20, K1 KILLED 0/20, ale útěk po podražení 0/20 (cíl ≥ 1/4 nesplněn), H1, S8 (ESCAPED 15/20) a P6 beze změny.

### Zóny, míření a sražení (0.0.3d obrana kolo 2B, čeká na playtest)
- Spec `docs/design/obrana.md` 11.3 B–G a sekce 13. S předmětem LMB míří: krátký klik (do 0,15 s) je rychlá rána do trupu, držení ukáže u hráče svislý pruh (nohy dole, trup, hlava nahoře) se značkou, která jede od středu dolů a odráží se; puštění udeří do zóny pod značkou. Těžký předmět značku zpomalí, únava, tíha a strach (vědomé zombie do 5 m) ji roztřesou, strach ji i zrychlí. Ležící nebo nic netušící zombie má hlavu dvakrát větší. Během míření je hráč pomalejší (× 0,85), E / G míření zruší, holé ruce odstrčí hned při stisku.
- Hlava: víc poškození (méně u ostrých věcí), delší zapotácení, menší odhoz; silná rána (p ≥ 15 kg·m/s) zombii srazí. Nohy: menší poškození, bez odhozu, kulhání (pomalejší chůze, nejvýš na 0,6, kymácení); silná rána zombii podrazí. Sražená / podražená zombie spadne, 3 s leží a 1 s vstává, nechodí ani nechytá, zásahy jí ubírají zdraví, ale ležení neprodlouží; po vstání 3 s nejde znovu srazit. Strop jedné rány 0,48 zdraví vědomé (0,95 nic netušící) zombie: žádná rána nezabije sama.
- Poškození do trupu sníženo (`tune_damage_scale` 0,3 → 0,18): páčidlo zabije vědomou zombii 4 ranami do trupu nebo 3 do hlavy; `tune_strong_hit_damage` 24, `tune_weak_hit_damage` 3, slova síly beze změny pořadí.
- F3: nad zombií zóna posledního zásahu, kulhání v %, „LEŽÍ x s“ / „VSTÁVÁ“, odolnost proti sražení; u hráče `v`, `J`, strach `n`, odkrytá hlava, zóna posledního úderu a kruh strachu. Řádek „[auto]“ končí „zóny H T N, podraž., sraž., dorazení, kulhá, útěk po kulhání“; záznam pokusů u `hit` nese `zone`, `down`, `was_down`, `limp`, `analyze_runs` má tabulku zón. Signál `Events.zombie_tripped(zombie, zone)`.
- Nové `tune_*`: `Melee.tune_aim_click_time`, `tune_aim_speed`, `tune_aim_speed_inertia`, `tune_aim_speed_fear`, `tune_aim_jitter_inertia`, `tune_aim_jitter_tired`, `tune_aim_jitter_fear`, `tune_aim_jitter_max`, `tune_fear_radius`, `tune_fear_max_count`, `tune_aim_move_slow`, `tune_zone_head_size`, `tune_zone_legs_size`, `tune_head_zone_exposed`, `tune_head_bonus`, `tune_head_stun`, `tune_head_knockback`, `tune_legs_damage`, `tune_legs_stagger`, `tune_limp_per_hit`, `tune_limp_sharp`, `tune_max_hit_aware`, `tune_max_hit_unaware`; `Zombie.tune_trip_impulse`, `tune_head_knockdown_impulse`, `tune_limp_floor`, `tune_fall_time`, `tune_down_time` (3,0, naladěno botem), `tune_get_up_time` (1,0, naladěno botem), `tune_down_immunity`.
- Bot: krok `fight` umí `"aim": "zones"`, nové scénáře O1z a V1z. Boti 20× (`docs/playtests/runs/bots/2026-12-16_kolo2b`): O1z KILLED 11/20 (55 %, zóny H23 T8 N12, 12 podražení, 22 dorazení), O1 KILLED 0/20, V1z CAUGHT 20/20, V1 CAUGHT 20/20, H1, S8 (ESCAPED 15/20) a P6 se stejnými výsledky jako před kolem 2B.
- Oprava `tools/bot_runs.py`: relativní `--out` se bere od kořene repa (Godot ho dřív zapsal pod `game/` a běh skončil „Žádný záznam“).
- Vynecháno podle 11.8: kostní reakce na zásah (jen kapsle: podlomení nohou a kymácení kulhání).

### Čitelný boj (0.0.3d obrana sekce 12, čeká na playtest)
- Po playtestu 3 (`docs/design/obrana.md` pravidla 74–99, P1 + P2). Každý zásah zombií viditelně cukne (náklon podle síly rány S, i během odolnosti, výpad tím nezruší). Odhoz roste s tvrdostí rány E = KE × H / 110 a klesá s ostrostí (0,3–0,8 m, jen se zapotácením). Záblesk zásahu je šedý a krátký u slabé rány, bílý a delší u silné.
- Připravený úder: klik na zombii těsně mimo dosah hráč podrží (nejvýš 0,4 s, do 1,8 m) a udeří, až se dostane do dosahu; výseč dosahu na zemi má stavy (čeká / v dosahu / úder). E a G čekání zruší.
- Nápis nad hráčem po sebrání: „PÁČIDLO · síla: velká“ (slovo podle podílu poškození do trupu a zdraví zombie) a na druhém řádku nejvýš dvě nápadné vlastnosti (křehké, omráčí, hlučné / tiché, odhodí, dlouhé). Vidět i mimo debug build. Šedý nápis „slabé“ nad zombií u zásahu pod 5 HP.
- V aréně chycení ukončí pokus: zombie drží hráče až do F4 / Shift+F4, uprostřed obrazovky je „CHYCEN – F4 / Shift+F4“, druhá zombie (F5) už znovu nechytí. `TurnScenario.grab_ends_attempt` (export) to umí vypnout.
- Nové `tune_*`: `Melee.tune_knockback_min` 0,3, `tune_knockback_max` 0,8, `tune_knockback_energy_ref` 110, `tune_strong_hit_damage` 40, `tune_ready_range` 1,8, `tune_ready_max` 0,4, `tune_pickup_label_time` 2,0, `tune_strength_strong` 0,2, `tune_strength_medium` 0,1, `tune_strength_weak` 0,03 (`tune_knockback_per_impulse` zrušeno); `Zombie.tune_flinch_min` 0,08, `tune_flinch_max` 0,35, `tune_flinch_time` 0,18; `HitFeel.tune_weak_hit_damage` 5, `tune_weak_label_time` 0,6; `Player.tune_sneak_step_noise` 2,0 (BUG-25). Signály `zombie_lunge_started`, `item_label_shown`. `HitInfo` nese `effect`, `hit_hardness`, `reaction`, `knockback_applied`.
- BUG-23: hledání bez známého směru útěku se aspoň jednou podívá zpět ke středu (`zombie_honicka.md` pravidlo 16a). BUG-24: varování GDScriptu (stínění, ternární operátor s `null`) v 7 skriptech. BUG-25: bot v boji drží plížení i při úderu (dřív pustil Ctrl a zombie ho cítila na 1,5 m), cíle P1 a O7 upravené.
- BUG-26: parametr `ready` v `ReachArc.set_state` přejmenovaný na `swing_waiting` (stínil signál `Node.ready`). BUG-27: chycení zombií z F5 před proměnou souseda pokus ukončí jako CAUGHT (dřív svítilo „CHYCEN“, ale pokus dál „běžel“ a po proměně mohl skončit nepravdivým výsledkem); čisté `NeighbourBrain.grab_counts` a `should_evaluate`, test v `test_neighbour.gd`.
- Boti: klik se náhodně rozptýlí kolem zombie (`click_dist`), varianty O1e, O2e (zásahy proti běžící zombii), O4h (držení v chycení) a S4g (hledání po chycení bez konce pokusu); `analyze_runs.py` má tabulku „Boj (sekce 12.8)“ (reakce, odhoz, KILLED s výpadem, chycení max, posun drženého). Měření před a po: `docs/playtests/runs/bots/2026-12-16_boj-baseline/`, `docs/playtests/runs/bots/2026-12-16_1700_boj-po/`. Nové testy v `test_melee.gd`, `test_items.gd`, `test_hit_feel.gd`, `test_zombie.gd`, `test_zombie_hunt.gd`, `test_footsteps.gd`, `test_run_record.gd` a `tools/tests/test_analyze_runs.py`.

### Periferní vidění a signál pozornosti (0.0.3d, čeká na playtest)
- Spec `docs/design/periferni_videni.md` celá včetně 3F. Kolem středního kužele (±45°, beze změny) je pásmo do ±100°: zombie ve WANDER, INVESTIGATE a SEARCH v něm zahlédne **jen pohybujícího se** hráče (rychlost ≥ 0,5 m/s) do 7 m, plížícího do 3 m, nikdy přes zeď. Měřič se plní 1 s a při zastavení klesá, takže „zmrzni“ chrání. Po zahlédnutí se zombie ohlédne (INVESTIGATE: otočí se k místu a 0,6 s se dívá), CHASE až když hráče uvidí středem. Stojícího ani otáčejícího se hráče periferie nevidí (pilíř 2).
- Signál pozornosti: při přechodu do INVESTIGATE (hluk i zahlédnutí) a při otočení za zvukem ve WANDER se zombie na 0,2 s zarazí, škubne hlavou ke zdroji (kapsle bez hlavy se nakloní o 0,1 rad) a krátce zachrčí (3D zvuk ze `synth.gd`, slyšet do 8 m, pro ostatní zombie to není hluk). Ne v CHASE, ATTACK, při omámení; nejvýš jednou za 2 s. Zaražení se přičítá k ohlédnutí, CHASE nezrychlí.
- Nové `tune_*` na zombie (F1): `tune_peripheral_half_angle` 100, `tune_peripheral_range` 7 (0 = vypnuto), `tune_peripheral_sneak_range` 3, `tune_peripheral_notice_time` 1,0, `tune_peripheral_decay` 1,0, `tune_peripheral_min_speed` 0,5, `tune_peripheral_look_time` 0,6, `tune_alert_freeze` 0,2, `tune_alert_head_speed` 12, `tune_alert_sound_range` 8, `tune_alert_cooldown` 2.
- F3: světlejší výseče periferie, oblouk dosahu na plížení, „ZAHLÉDÁ 0,6/1,0 s“, „OHLÉDNUTÍ“, „POZOR“ a na 1 s čára ke zahlédnutému místu. Záznam pokusů: události `glimpse` (úhel, vzdálenost, rychlost, plížení, paprsek přes zeď) a `alert` (zdroj noise / glimpse / glance), nové signály `Events.zombie_glimpsed` a `Events.zombie_alerted`.
- Bot: scénáře P6a–P6l (`python tools/bot_runs.py --scenario P6`), řidič umí start `hold`, `zombie_yaw`, `zombie_deaf`, `zombie_tune`, krok `stand` se `spin`, `repeat_steps` a přepis `--tune tune_jméno=hodnota` (A/B). `analyze_runs --by-scenario` má tabulku periferie. Měření před a po (20 opakování): `docs/playtests/runs/bots/2026-12-16_periferie/vysledky.md`, všechna kritéria sekce 6 splněná, regrese S3, S8, S9, H1–H4, P1 beze změny.
- Čistá logika `game/scripts/zombie/peripheral_logic.gd`, 16 testů v `test_zombie_peripheral.gd`, test zachrčení v `test_synth.gd`, 2 testy v `test_bot_plan.gd`, 2 + 3 testy Pythonu (`test_bot_runs.py`, `test_analyze_runs.py`).
- BUG-28: reakce středního kužele (0,35 s) během zaražení signálem stojí, signál tak CHASE nezrychlí (pravidlo 27). Od signálu do CHASE 0,55 s místo 0,38–0,40 s (P6d, P6l, 20×), přímý pohled beze změny (P6a 0,35 s). `analyze_runs` v tabulce Periferie nově měří „signál → CHASE“. Test `test_notice_step_holds_during_alert_freeze`. BUG-29: varování stínění `me` v `bot_runner.gd`.
- Zombie z F5 už po objevení nezachrčí (signál pozornosti při spawnu nebyl reakcí na hráče). Bot V1 je zase jako před signálem (chycen 2,5 s, zásahy 20/24). Test `test_enter_investigate_can_skip_alert`.

### Procházení zombie (0.0.3b, čeká na playtest)
- Zombie bez podnětu chodí po aréně mezi 16 body zájmu (průchody, otvory, kouty, volná místa; skupina `wander_poi`), vybírá je váženým losem (průchody ×2, krátkodobá paměť 8 míst, drží se domova do 20 m, občas se vrátí). Trasa nezávisí na poloze hráče. Bez bodů zájmu chodí po náhodných bodech v kruhu jako dřív.
- Každý úsek má jiné tempo (1,0 m/s ±30 %, nejvýš 1,3 < 2,2 šetření), plynulý rozjezd a zastavení, zpomalení před cílem, zaoblené rohy, u ostré zatáčky se nejdřív otočí na místě. Občas zastaví uprostřed cesty.
- U cíle (v 90 % případů) stojí 2,5-4,5 s a rozhlédne se 1-3krát střídavě do stran (u průchodu 2-3krát); hlava (kost `head`) míří na pohled dřív a tělo ji dohání, kužel vidění = tělo + hlava. Zrak má dál přednost.
- Vzdálený hluk (do 1,6× dosahu slyšení) zombie jen vyruší: zastaví, otočí se k němu, 2 s stojí a pak zamíří zhruba tím směrem (bez `INVESTIGATE`).
- Zaseknutí (méně než 0,3 m za 2 s) zahodí úsek a cíl na 30 s zablokuje. Po `SEARCH` jde nejdřív k nejbližšímu bodu zájmu.
- F3: podstav (`WALK`/`BACK`/`PAUSE`/`LOOK`/`GLANCE`), čára k cíli, značky bodů zájmu (tmavší = čerstvě navštívený, červený = zablokovaný), počet zaseknutí, pokryté sektory 3 × 3, nejdelší stání a podíl stání, rozpětí tempa.
- Po QA (kolo 1): na aréně je domov procházení střed arény (`Zombie.fixed_wander_home` + `wander_home`, nastaví aréna), takže zombie z místa proměny (−9, −9) dojde i na východ a jihovýchod (BUG-8); po `SEARCH` platí dál domov = aktuální pozice. Žádný bod zájmu třikrát v 6 úsecích, ani návratem (BUG-12). Pauzy `tune_wander_pause_min/max` 1-3 → 2,5-4,5 s a `tune_pause_chance` 0,75 → 0,9, stání ~20-25 % času (BUG-12). Tvrdý strop pauzy počítá s otočením na místě a rozjezdem, takže stání nepřesáhne `pause_max` + 2 s v celém rozsahu `tune_wander_turn_speed` (BUG-11). Při odchodu z `WANDER` se zahodí čekající vyrušení a zvýhodnění směru k hluku (BUG-9). Simulační test pokrytí startuje z místa proměny s délkami cest kolem zdí arény (mřížka 0,25 m).
- 20 nových `tune_*` na zombie (F1), `tune_wander_radius` 8 → 20 m; `ZombieVisual.tune_anim_min_scale` 0,5 → 0,3, aby bylo tempo vidět na klipu. `wander_logic.gd` + 26 testů (vč. simulace pokrytí a směrů nad body arény), dalších 6 testů na aréně, hlavě a tempu klipu.

### Proměna a útěk (0.0.3c, čeká na playtest)
- Soused (světle modrá kapsle na `t_soused`): když ho hráč vidí do 15 m (nebo po 60 s), přiběhne kousač, kousne ho a soused se za 15 s promění (šok 1,5 + krmení 7,5 + křeče 2,5 + ztuhnutí 2,5 + vstání 1 s): záblesk a ztuhnutí, pád na záda, při krmení leží a cuká sebou, pak křeče, tmavé pulzování a bílý záblesk. Pak se na jeho místě aktivuje zombie z arény a do 12 m rovnou honí (je-li hráč za zdí, jde ho hledat na jeho pozici). Kousnutí se spustí jen se sousedem v záběru kamery (BUG-7).
- Kousač je druhá instance zombie (uzel `Biter`, scéna `zombie.tscn`; `biter.tscn` zrušen). Přiběhne skriptovaně (bez kolize a smyslů), pak je ve stavu `FEEDING`: sklání se nad sousedem, vidí a slyší jen na ×0,4 (`tune_feed_sight_factor`, `tune_feed_hearing_factor`), hráč ho vyruší do 2,5 m (`tune_feed_disturb_distance`), zrakem (→ `CHASE`) nebo hlukem (→ `INVESTIGATE`). Vyrušený je běžná zombie a zůstane do F4; nevyrušený po vstání souseda odběhne na [-14, -14] a zmizí. Signály `biter_feeding_started`, `biter_disturbed`, `biter_left`.
- Pokusy: `CAUGHT` (kteroukoli zombie, i kousačem před proměnou) / `ESCAPED` / `UNNOTICED`, měření (vzdálenost při kousnutí / ztuhnutí / proměně, viděl kousnutí, sledoval proměnu, utíkal předem během krmení a křečí, vyrušil kousače a čím, proplížil se do 5 m nevyrušen). F3 ukazuje stav, zbývající čas fáze a odpočet nad sousedem, stav kousače, u krmící zombie kružnici vyrušení, zmenšený kužel a prstence sluchu (chůze, sprint), kružnici spouštěče, čáru k hráči a souhrn pokusů. F4 (`scenario_restart`, jen debug) = nový pokus a uspí obě zombie. Hráč startuje na [8, 12].
- `tune_*` souseda v F1 (`tune_feed_time`, `tune_sneak_past_distance` nové, `tune_biter_linger` zrušen), 3 nové `tune_feed_*` na zombie, preset `game/presets/default.json`; signály `neighbour_bitten`, `neighbour_state_changed`, `neighbour_turned`, `attempt_finished` v `Events`. `neighbour_brain.gd` (fáze `DOWN`) a `FEEDING` v `zombie_brain.gd`, celkem 147 testů.
- Po QA (kolo 1): ESCAPED a UNNOTICED se vyhodnotí až po vstání zombie ze souseda, chycení během vstávání je CAUGHT (BUG-13). Skriptovaný kousač nekoliduje s ničím, hráč v cestě ho nezastaví při příchodu ani odchodu (BUG-14). Pravidlo 15 upřesněno: zepředu vyruší plížícího se hráče zrak na 2,8 m (BUG-15).

### Postavy (0.0.3a, čeká na playtest)
- Nové modely `postava_hrac` (456 trojúhelníků) a `zombie_zakladni` (652), ručně modelované generátory v Blenderu (ne AI), sdílená kostra 16 kostí, tuhý skinning; reference z `docs/references/` jsou jen podklad.
- Animace smyček: hráč `idle`/`sneak`/`walk`/`run`, zombie `idle`/`shamble`/`run`; klip a tempo se vybírají podle skutečné rychlosti (`scripts/anim/locomotion_anim.gd`, testy). Kapsle zůstávají jako záloha bez modelu.
- Nové laditelné hodnoty `tune_anim_*` a `tune_model_scale` (F1) na `PlayerVisual` / `ZombieVisual`.
- Paleta rozšířena o barvy postav; `Builder` umí kostru, klipy a export animací.

### Infikovaný (0.0.3, čeká na playtest)
- Zombie (`game/scenes/zombie/`, mozek `game/scripts/zombie/zombie_brain.gd` jako čisté `static func`): bloudí, slyší hluk
  (`Events.noise_emitted`, zeď ho tlumí, pozici zná tím hůř, čím je zdroj dál), vidí v kuželu (plížení dosah půlí),
  při spatření sprintuje, hluk ji vede i bez zraku, ticho za rohem ji zmate a hledá o kus dál ve směru útěku.
- Chycení = zástupný stav: `Events.player_grabbed`, hráč se znehybní, čítač chycení v F3 (rvačka a nákaza později).
- Aréna `scenes/level/zombie_arena.tscn` (hlavní scéna, 30×30 m, příčka, místnost, sloupy, auta). F3 ukazuje stav, kužel, `last_known`, prstenec hluku.
- 24 laditelných `tune_*` (F1; panel se rolují). Nový `docs/bugs.md`.
- Nástroje: `python tools/run_tests.py` selže i při `SCRIPT ERROR` v logu Godotu. 65 testů.

### Hráč
- Postava se otáčí k ukazateli myši (jako v Path of Exile), chůze zůstává na W/A/S/D relativně ke kameře.
  Průsečík paprsku z kamery s rovinou země (`Player.ground_point`, `Player.yaw_towards`, 5 testů); `Player.facing_yaw`
  připraveno pro kužel výhledu a světlo. Bez myši (headless) se otáčí ve směru chůze. Rychlost otáčení: `tune_turn_speed` (F1).

## [0.0.2] - 2026-12-15

### Město z reálných dat (příprava 0.0.4)
- `tools/prepare_city.py` stáhne budovy z RÚIAN (ČÚZK, CC BY 4.0) kolem bodu a určí jejich typ;
  čistá logika `tools/city_classify.py` (`classify_building`, `merge_duplicates`, `footprint_metrics`) má 14 testů
  (`tools/tests/`, součást `python tools/run_tests.py`). Na Dobříši ověřeno proti ortofotu: všech 24 paneláků nalezeno,
  jisté (panelová konstrukce) bez chyby, nejisté se ověřují pohledem na střechu.

### Budovy a interiéry (návrh schválen, A1 + A2)
- Návrh `docs/design/budovy-a-interiery.md` schválen: matice přístupnosti (zamčené byty se vypáčí s hlukem),
  dispozice paneláků a domů, nábytek a loot sloty, pořadí a odhad pracnosti. ADR 0004 doplněn (aktualizace),
  GDD upřesněn, rozhodnutí v `docs/decisions/log.md`.
- `Builder.part()`: model se dělí na samostatné objekty (`Floor_0…`, `Roof`); `Builder.convex()`
  (konvexní těleso s automatickou orientací ploch); k modelu vzniká `<asset>.meta.json` (půdorys, výška pater,
  dveře), `validate_meta` ho při buildu ověří. Beze změny pro modely bez částí.
- Nový generátor `rodinny_dum.py` a 6 variant `rodinny_dum_a…f` (sedlová / valbová střecha, podkroví, vikýř,
  přístavek s garáží nebo zimní zahradou, okenice, římsa, zadní vchod); 372–992 trojúhelníků (limit 5 000).
- Kontroly knihovny generátorů `art/blender/tests/check_builder.py` (6 kontrol) jsou součástí `python tools/run_tests.py`
  (bez Blenderu se přeskočí a řekne se to).
- Reference: `docs/references/README.md` má mapování concept souborů (`domy_*`, `sidliste_*`) na assety;
  `asset-reviewer` ho používá.

### Studio (AI tým + režisér)
- Subagenti v `.claude/agents/`: `game-designer`, `gameplay-programmer`, `tech-artist`,
  `qa-tester` (+ existující `asset-reviewer`).
- Příkazy `/status`, `/zadani`, `/postav`, `/verdikt`; `/feature` a `/playtest` nahrazeny,
  `/asset` a `/release` napojeny na nový tok. Deník rozhodnutí `docs/decisions/log.md`.
- Ladicí panel F1: posuvníky pro `@export var tune_*` na uzlech ve skupině `tunable`,
  uložení presetu do `game/presets/default.json` (v exportu `user://`). Hráč a kamera mají
  `tune_*` hodnoty (přejmenováno z `walk_speed` apod.). 5 testů (`Tuning`).
- Poznámky z hraní F2: uloží text s časem, pozicí hráče a verzí do `user://playtest_notes.json`
  (hra se při psaní pozastaví); `tools/export_playtest_notes.py` je převede do `docs/playtests/`. 2 testy.
- F1/F2 jen v debug buildu. Pravidla týmu v `CLAUDE.md`.
- Ověřeno v běžící hře: F1 panel, otevření F2. Zápis poznámky z klávesnice zatím neověřen.

### Look-dev (nová vizuální kotva `docs/references/00_style_anchor.png`)
- `docs/art-style.md`: sekce „Vizuální cíl“ (současnost, zateplené paneláky, moderní auta, tilt-shift);
  GDD pilíř „Známé místo“: skutečné lokace podle OSM / RÚIAN.
- Scéna `game/scenes/lookdev/lookdev.tscn` (kopie greyboxu): teplé nízké slunce, měkké stíny, SSAO,
  bloom, barevná korekce a DOF tilt-shift navázaný na vzdálenost hráče. 18 `tune_*` hodnot v F1,
  preset `game/presets/lookdev.json`. `TuningPanel.preset_name` je export. 5 testů (`LookdevRig`).
- Panelák: čelní balkony (`balcony_front`), barvy sekcí (`section_colors`), druhá strojovna, větší komínky,
  čitelnější vchod, okna na štítech; nové barvy `sokl_tmavy` aj. na konci palety.
- Plán pipeline OSM / RÚIAN → Blender → Godot: `docs/design/osm-pipeline.md` (jen plán).

### Grafika
- art: panelák podle vizuální kotvy: mřížka panelových spár ~3 m, barevné výplně balkonů (`balcony_colors`, rotace po patrech), cihlově oranžové strojovny a komínky na střeše, šikmé stříšky se sloupky nad vchody; 4 nové barvy v paletě (`cihla_oranz`, `pastel_modra`, `okr`, `losos`).
- Náhled assetu (`--preview`) je teď jeden PNG 2×2: zepředu, zezadu, shora, izometricky
  (CPU Cycles, 24 samplů, dlaždice 640×480).
- Kontrola kvality: subagent `.claude/agents/asset-reviewer.md` (jen čtení) vrací verdikt
  OK / PŘEPRACOVAT a max 5 úprav; `/asset` ho volá ve smyčce max 3 kola.
- `docs/references/` s README (pojmenování `<asset nebo kategorie>_<popis>.jpg`, jen interní podklad).

### Přidáno (0.0.2 Hráč)
- Stamina (`scripts/player/stamina.gd`): sprint ubírá 25/s, plížení 3/s, obnova 15/s
  po prodlevě 1 s, zámek po vyčerpání do 30. 5 testů.
- Hluk po krocích (`scripts/player/footsteps.gd`): poloměry 0 / 2 / 8 / 18 m,
  intervaly 0,8 / 0,55 / 0,32 s, hráč vysílá `Events.noise_emitted`. 5 testů.
- Otáčení kamery po 90° na Q / R s plynulým přechodem (`CameraRig.next_yaw`). 2 testy.
- F3 debug overlay: prstenec hluku, pruh staminy a režim pohybu.
- ADR 0003 (procedurální město z OSM) a ADR 0004 (generování interiérů).
- ADR 0006 (co-op ve verzi 0.2.0), GDD: pravidla staminy, hluku, kamery a co-opu,
  roadmapa: kritéria 0.0.2 a milník 0.2.0.
- Plugin Godot AI 3.2.4 v `game/addons/godot_ai/` (MCP pro editor), viz ADR 0005.

### Opraveno
- Testovací runner už nepřeskakuje soubor, který se nepodařilo načíst (parse error
  se dřív tvářil jako zelený výsledek).
- `tools/zdz_paths.py` najde Blender i v `C:\Program Files\Blender Foundation\`
  bez nastavené proměnné `ZDZ_BLENDER`.

### Změněno
- Roadmapa přepsána: zombie (0.0.3) před procedurálním městem (0.0.4) a interiéry
  (0.0.5), ostatní milníky přečíslovány. 0.0.1 je jen kostra.
- GDD: seed a mapa z reálných dat OSM, vstup do všech budov, otáčení kamery,
  výřez zdí, zóny 2 × 2, upravené „Co NEDĚLÁME“.
- `CLAUDE.md`: pluginy povolené po zápisu do ADR.

## [0.0.1] - 2026-12-15

### Přidáno
- Kostra projektu: Godot projekt v `game/`, struktura `art/`, `tools/`, `docs/`.
- Greybox scéna: rovina, pár budov z kvádrů, hráč s izometrickou kamerou (WASD, sprint, zoom).
- Asset pipeline Blender → Godot (`tools/build_assets.py`, `art/assets.toml`).
- Sdílená paleta barev (`art/palette/palette.json` → `palette.png`).
- První generátor modelu: panelák (`art/blender/generators/panelak.py`).
- Mini testovací runner (`game/tests/`), VS Code tasks, CI workflow.
- Dokumentace: GDD, roadmapa, art style, ADR.
- Workflow pro Claude Code (`CLAUDE.md`, `.claude/commands/`).
