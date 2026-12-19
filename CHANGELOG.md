# Changelog

Formát podle [Keep a Changelog](https://keepachangelog.com/cs/1.1.0/),
verzování podle [SemVer](https://semver.org/lang/cs/).

## [Unreleased]

### Grafika (postavy souběžně s hrou)
- Animace stavbaře z Mixama (`stavbar_zombie_mx`, sada `zombie_mixamo`): chůze, klus, výpad, držení, krmení, zásah, křik, dvě smrti, nástupy. `zdz_retarget` čte FBX, zdroje a model zůstávají mimo git (licence), build bez nich asset přeskočí. Commitovaný stavbař beze změny.
- Klipy Tripa na sebe navazují: výpad (v3, 2,97 s) a naražení začínají i končí průchozí pózou `run_tripo` (`seam`, plynulý přechod 0,25–0,3 s), nový přechod `grab_in_tripo` (průchod běhu do držení v2), smyčky `look_around` a `feed` začínají nejblíž stání `idle_tripo` (`start_like`), `look_around` má výraznější otočení hlavy (65 stupňů) a trupu (28 stupňů), `attack_tripo` vyřazen. Kontrola `check_motion_seams`, videa navázání `art/previews/stavbar_tripo_navazani_{vypad,chyceni}_{34,shora}.mp4`.
- Zombie stavbař z Tripa (ADR 0002, změna 2026-12-18): nový generátor `stavbar_zombie.py` (asset `stavbar_zombie`, 3 990 trojúhelníků, fasety, flat shading). Tvar je přední figura z Tripa (`stavbar_zombie_base.npz`, 40 000 trojúhelníků), barvy textura z Tripo Multiview (`stavbar_zombie_mv.npz`). Barvy jdou po oblastech těla: odstín textury → látka → barva palety podle zóny, rozlití po síti (čisté plochy místo flíčků), krev jen kde jí je dost. Chrániče kolen, jejich popruhy a chránič lokte určuje poloha, reflexní pruhy vesty i popruhy kolen jsou geometrické řezy. Oči jsou rozsvícené plochy v očních důlcích (žádná přidaná tělesa). Build je deterministický.
- Stavbař zombie má kostru a klipy idle / shamble / run (16 kostí, stejná jména jako `zdz_rig`). Klidové pozice kostí jsou podle jeho tvaru (širší postava, ruce dál od těla, předsunutá hlava), váhy jsou automatické (heat) s max 4 kostmi na vrchol, klipy mají vlastní předklon (0,40 / 0,12) a vlastní pózu paží: v šourání míří pravá ruka natažená dopředu a levá visí, ať póza nečte jako „rváč v gardě“ a je čitelná shora (přepisy `idle` / `shamble` v `add_zombie_clips`, nový `arm_fwd_l` v `GaitSpec`). Rig se staví při každém buildu, takže ruční přemalba ho nerozbije. Náhled je v póze shamble. `zdz_rig.make_armature(positions=…)` bere vlastní klidové pozice, klipy zombie jsou sdílené (`add_zombie_clips`), `Builder.auto_skin` naváže celé tělo automatickými vahami. `zombie_zakladni.glb` vychází bajtově stejně. Testy: klipy, shodná jména kostí a natočení hlavy přes `ZombieVisual` se stavbařem.
- Zeleně zářící oči zombie: `Builder.glowing()` v `zdz_common` dává plochám svítící variantu palety `ZDZ_Glow` (emise ×4, v glTF `KHR_materials_emissive_strength`), ve hře je zvýrazní glow prostředí. Materiál dostanou jen modely, které svítí; ostatní assety se nemění.
- Animace zombie, nesmyčkové klipy (P1a podle `docs/design/animace.md`) pro `zombie_zakladni` i `stavbar_zombie`: `fall_back` (pád na záda) a `fall_fwd` (pád dopředu přes kolena na břicho), 0,6 s, dopad ve snímku 18 z 36; `getup_back` (sed, opora o dlaně, dřep) a `getup_belly` (vzepření, klek), 0,9 s, 2/3 příprava na zemi, rychlé zvednutí od snímku 36 z 54 a konec v první póze `idle`; `stagger_back` a `stagger_fwd`, 0,7 s, dva vrávoravé kroky s mácháním rukou, začátek i konec v póze šourání. Klipy stojí na klíčových pózách s IK nohou i paží a podlahovou pojistkou (žádný kloub pod zem). `idle` / `shamble` / `run` se nezměnily (porovnáno s předchozím buildem). Kontrola `check_characters.py` čte klipy z glb a hlídá styčné pózy (tolerance 0,05 rad na kost, 0,02 m pánev): bezešvé smyčky, konec pádu = začátek vstávání, konec vstávání = `idle`, zapotácení navazuje na šourání. Videa řetězů pád → vstávání → idle a šourání → zapotácení (pohled shora a ze 3/4) v `art/previews/`.
- Animace zombie bez opakování (pravidla 38–40 a 47 z `docs/design/animace.md`): pohybové smyčky jsou dlouhé cykly ze 4–7 různých dvojkroků (každý jinak švihá pažemi, jinak natáčí trup a hlavu, jinak zvedá a časuje nohu, občas táhne nohu po zemi, cukne hlavou nebo máchne rukou; variace je deterministická podle jména klipu, délka kroku a doba opory se nemění, takže nohy neklouzou a rychlost zůstává). Nový klip `walk` (1,0 m/s) a varianty `idle_b`, `walk_b`, `shamble_b`, `run_b` (jiná délka smyčky, stejná póza v u = 0, přepnutí varianty na hranici smyčky nesekne). Délky: `idle` 6,8 s / `idle_b` 7,4 s, `shamble` aspoň 3 s, `walk` aspoň 3 s, `run` aspoň 2 s. Stavbař má vlastní povahu pohybu: tuhá pravá noha (kratší opora, zvednutý bok v přenosu, propad pánve), táhne pravou špičku, pravá paže natažená a levá visí, trup se skoro netočí, krátký těžký krok, běh nahrbený s pravou paží napřed; základní zombie je volná a rozklimbaná a táhne levou. Fáze kroku je ve všech pohybových klipech stejná: levá noha dopadá v 0 %, pravá v 50 % dvojkroku (i hráč, jeho klipy jsou o půl kroku posunuté). Animované glb nesou v extras kostry `zdz_step_phase`, `zdz_cycles_<klip>` (počet dvojkroků) a `zdz_len_<klip>`. Opraveno: pánev v dopadu už nezvedá nohu nad zem (zjemnění výšky kyčlí je omezené dosahem opěrné nohy). `check_characters.py` navíc hlídá minimální délky smyček, shodu variant v u = 0, metadata kroku, že se dvojkroky liší a styčné pózy i pro varianty b. Videa obou zombie s variantami vedle sebe (`zombie_pohyb_<klip>_{34,shora}.mp4`, podlaha jede rychlostí klipu) a kontaktní listy `zombie_pohyb_{34,shora}.png` v `art/previews/`.
- Animace zombie, kolo 2 (pravidla 52–58 z `docs/design/animace.md` a recenze): zapotácení začíná i končí v průchozí póze nad levou nohou a doběhne přímo do `shamble` (fáze je v extras kostry `zdz_pass_phase_<klip>`, stejně tak `zdz_speed_<klip>`, `zdz_idle_exit_<klip>` = fáze, ve které idle nejlépe navazuje na pohyb, a `zdz_interrupt_stagger_*` = kdy jde zapotácení přerušit). Z dlouhých cyklů zmizelo cuknutí hlavy a ostré prvky (chodidlo se při odrazu plynule odvalí, švihová noha má měkký dosah, takže se koleno nedorovná v jednom snímku). `idle` je asymetrický a `idle_b` znatelně jiný. Pád dosedá po částech (pánev, hrudník, hlava, ruce poslední) a vstávání stejně končí v `idle`. Na břiše leží zombie roztaženější (shora není jen čárka), vzepření zvedá hrudník s levým kolenem u boku, `stagger_fwd` má předklon a ruce do stran. Stavbař kulhá viditelně shora (propad, zvednutí boku a vytočení pravé nohy, v běhu napůl). Opraveno: přetočení loktů a dlaní v IK paže (`getup_back` skok 2,4–2,8 rad za snímek → pod 0,7), protočení chodidla přes 2π, cuk na prvním snímku vstávání (klíče s rukama jsou přesně to, co vyřeší IK). Skluz chodidla v opoře je ve všech pohybových klipech pod 0,06 m na krok. `check_characters.py` nově hlídá skok úhlové rychlosti na švech (smyčky proti nejostřejšímu místu uvnitř klipu, vstávání → idle a zapotácení → šourání strop 0,2 rad za snímek), přetočení kostí uvnitř nesmyčkových klipů, klouzání chodidla (≤ 0,15 m na krok) a metadata přechodů. Pohled „shora“ ve videích je kamera hry na nejvzdálenějším zoomu (40 m, fov 40°) v nativních pixelech 1080p. Popisky zepředu/zezadu v náhledech postav s kostrou už nejsou prohozené. Nová videa `<zombie>_vstavani_{zada,bricho}_*.mp4`.
- Animace zombie, kolo 3 (recenze kola 2): zapotácení a pád dozadu ohýbají hlavně hrudník a pravá paže ucukne do strany a dolů místo před obličej, takže hlava s paží už nečte jako vytažený krk; vstávání ze zad má mezi-klíče (opora na dlaních, přehoupnutí přes chodidla), zvednutí se rozloží do dvou osmin (podíl největší osminy 36 % → 28 %, největší pohyb za snímek 4,0 → 3,1 m); varianty `*_b` jsou shora poznat (trvale natočený hrudník a hlava, levá paže odtažená do strany, větší natočení trupu). Varianta „a“ a kulhání stavbaře se nemění.
- Postavy přes ZBrush (rozhodnutí 2026-12-19, návod `art/source/zbrush/README.md`): `python -I tools/zbrush_prep.py <postava>` udělá z Tripo `.glb` vstupní OBJ pro ZBrush (Y nahoru, výška 1,8 m, díly oblečení jako skupiny podle barev textury, polypaint v barvách palety, náhled `art/previews/zbrush_<postava>_vstup.png`); pro stavbaře je hotový `art/source/zbrush/stavbar_vstup.obj` (1 119 vrcholů, 2 168 trojúhelníků, 10 dílů). Nový generátor `zbrush_postava.py` postaví člověka nebo zombie z dvojice exportů `<postava>_clovek.obj` a `<postava>_zombie.obj`: ověří stejnou síť, polygroupy převede na barvy palety (`colors`, u zombie navíc `zombie_colors`), trianguluje bez Decimate, hlídá rozpočet 4 000 trojúhelníků, napojí kostru `zdz_rig` se stejnými vahami pro obě varianty a zombie rozsvítí oči. `--groups` navrhne mapování skupin exportu podle polohy. Skutečné assety zatím nejsou v `assets.toml` (čeká na pilot v ZBrushi). `Builder.skin` = vlastní napojení vah. Testy: 23 testů čisté logiky (`tools/tests/test_zbrush.py`), kontrola generátoru na testovací dvojici (`check_zbrush_postava.py`).
- Převod cizích pohybů na `zdz_rig` (pokus, větev `exp/retarget-mixamo`): `zdz_motion.py` (čistá logika, testy v `tools/tests/test_motion.py`) a `zdz_retarget.py` převedou klip s kostrou Mixamo přes rozdíl klidových póz, nohy přes IK se zámkem chodidla v opoře, kořen na místě s rychlostí `zdz_speed_<klip>`, čistá smyčka s uzavřeným švem. Zapíná se `motion_clips = [...]` v `assets.toml`. Stavbař má navíc klipy `walk_tripo` (0,85 m/s) a `run_tripo` (1,60 m/s) z Tripo text-to-motion, stávající klipy beze změny, do hry zatím nenapojené. Kontrola `check_motion_clips` (šev, metadata, klouzání). Build spouští Blender s `--disable-autoexec`.
- Surové pohyby zombie z Tripo text-to-motion v `art/source/tripo/motion/zombie_*.glb` (rozhlížení, slídění, naražení, výpad, útok, držení, žraní, stání). Obecné pro všechny zombie, bez kulhání. Kostra Tripa, převod na `zdz_rig` a napojení do hry teprve přijdou. Seznam je v `art/source/tripo/README.md`.
- Převod kostry Tripa a jednorázové klipy (`zdz_retarget.py`, `zdz_motion.py`): `sample_source` pozná zdroj podle jmen (Mixamo / Tripo `Hips`, `*Leg`, `*Shin`, `Chest`); u Tripa (uzly bez armatury) čte klid z JSON chunku glb a pózy z uzlů, Jaw, oči a koncové kosti se zahodí. Klip v `motion_clips` má `loop` (výchozí true): smyčka, která se nikam neposouvá (rychlost kořene pod 0,15 m/s), je smyčka na místě s rychlostí 0 (nejčistší smyčka v aspoň 80 % klipu, bez zámku chodidla); `loop = false` je jednorázový klip (ořez nehybného začátku a konce, bez hledání smyčky), jeho posun kořene jde do extras `zdz_root_delta_<klip>` (x, y v osách modelu, m) a lineárně se z animace odečte. Země z výšky kotníku zdroje (konstanta 0,07 m), podlahová pojistka přes všechny konce kostí pro klipy bez opory (klek). Extras navíc `zdz_kind_<klip>`. Sdílený seznam `[motion_set.zombie_tripo]` v `assets.toml` (8 klipů: `idle_tripo`, `look_around_tripo`, `grab_tripo`, `feed_tripo`, `sniff_tripo`, `bump_tripo`, `lunge_tripo`, `attack_tripo`), asset si ho vezme `motion_sets = ["zombie_tripo"]`, `build_assets.py` ho rozbalí. Stavbař je má, `walk_tripo` a `run_tripo` beze změny (porovnáno klíč po klíči). `check_motion_clips` hlídá i jednorázové klipy a smyčky s rychlostí 0 (kloub pod zemí, přetočení, metadata). Videa `art/previews/stavbar_tripo_<klip>_{shora,34}.mp4` (`art/blender/setup/render_motion_clips.py`), do hry zatím nenapojené (hra bere jen klipy s rychlostí > 0).
- Paleta: 10 nových barev stavbaře na konci (`kuze_stavbar`, `kuze_stavbar_tmava`, `vesta_oranz`, `reflex_seda`, `bunda_modra`, `tricko_bezove`, `kalhoty_seda`, `chranic_okr`, `boty_hnede`, `oci_zare`).

### Hra
- Scénář F6 → 6 „Pozorování“: k zombie ze souseda přibude 6 bloudících zombie (3 stavbaři, 3 základní) s vlastními domovy, bez proměny. Na sledování chůze a reakcí na hráče; F4 scénář zopakuje, jiný scénář zombie navíc odklidí.
- Spuštění rovnou do scénáře: `python tools/run_godot.py --scenario pozorovani` (bez F6).
- Rychlost honičky podle typu zombie (rozhodnutí 2026-12-19): kulhající stavbař honí 3,0 m/s s výpadem 4,0 m/s, základní zombie dál 4,5 / 6,0. Zombie má v inspektoru `zombie_type` (`zakladni`, `stavbar`), výchozí rychlosti jsou v `scripts/zombie/zombie_types.gd`. V panelu F1 se ladí pod `Type_<typ>` (`tune_chase_speed`, `tune_burst_speed`) společně pro všechny zombie stejného typu; `Zombie.tune_chase_speed` a `Zombie.tune_burst_speed` zmizely. Ladicí zombie F5 je základní a převezme naladěné hodnoty svého typu. Animace: Tripo klipy mají vlastní strop tempa `ZombieVisual.tune_tripo_max_scale` (2,2) a strop Tripa `tune_tripo_max_speed` je 3,5 m/s (dřív 2,5), takže honička stavbaře hraje klus `run_tripo` tempem ~1,9 a výpad procedurální `run` tempem ~0,67. Testy: profily typů, sdílení ladění podle typu, výběr typu v inspektoru, aréna, klipy a tempo stavbaře v honičce a výpadu.
- Tripo klipy stavbaře ve hře (větev `exp/retarget-mixamo`): zombie `Zombie` v aréně má model stavbaře a při chůzi hraje `walk_tripo`, při klusu (1,5–2,5 m/s, např. prohledávání 2,2 m/s) `run_tripo`, nad 2,5 m/s procedurální `run`. Rychlost přehrávání = skutečná rychlost / rychlost klipu z metadat glb (`zdz_speed_<klip>`), takže nohy neklouzou; platí ořez `tune_anim_min_scale` / `tune_anim_max_scale`. Přepínač `ZombieVisual.tune_anim_source` v panelu F1 (0 = procedurální, 1 = Tripo, výchozí 1), prahy `tune_tripo_run_threshold` (1,5) a `tune_tripo_max_speed` (2,5). Model bez Tripo klipů (`zombie_zakladni`, kousač) hraje tiše procedurální. Panel F1 teď nastaví hodnotu všem stejně pojmenovaným uzlům (dřív jen poslední zombie). Testy: výběr klipu podle zdroje a dostupnosti, rychlost z metadat, tempo, stavbař a základní zombie přes `ZombieVisual`, vazby panelu.

### Nástroje režiséra a studia
- Ruční přemalba barev postav z Tripa: `python tools/paint_asset.py <asset>` otevře Blender ve Vertex Paint (paleta jen z barev postavy, panel ZDZ s barvami podle jména). Maluje se rovnou štětcem a Ctrl+S zapíše přemalované plochy do `art/source/tripo/<asset>_paint.npz`, na pozadí postaví model pro hru a dole ukáže nový náhled. Maluje se klíč barvy na plochách zdroje, ne bitmapa, takže přemalba přežije změnu rozpočtu.
- Přemalba: výběr dílů jako polygroupy v ZBrushi. Ctrl+Shift+klik (nebo tlačítko „Vybírat díly klikáním“) označí souvislou oblast stejné barvy (bunda, kalhoty, bota…), další klik přidá díl, klik na označený díl ho odebere. Volitelně se díl dělí i na ostrém zlomu povrchu. „Jen označené“ schová zbytek. Dál maska (malovat jen označené), označení celé barvy, Shift+X nabere barvu, ovládání pohledu jako v ZBrushi a drátěný model. Opraven pád Blenderu po Ctrl+Z.
- Sochání postav v Blenderu: šablony `art/templates/sochani_muz.blend` a `sochani_zena.blend` (Human Base Meshes, CC0) s fasetovým náhledem a herní kamerou, generátor `art/blender/setup/sculpt_template.py`, nastavení tabletu `tablet_prefs.py`, tahák `docs/sochani-tahak.md`.
- Blender MCP (oficiální, Blender Lab, v1.0.3, GPL-3.0-or-later): tým vidí do otevřeného Blenderu (souhrny, screenshoty, náhled z herní kamery, spuštění kódu); addon v uživatelském Blenderu, server jako `uv tool`, jen localhost:9876; ADR 0007.
- Tripo MCP (hostovaný server Tripa, HTTP, user scope): tým generuje základní tvary postav z našich konceptů přímo z Claude Code; kredity jen se souhlasem režiséra; dodatek ADR 0002.
- Základy postav z Tripa přes MCP (jen front + back, Smart Mesh Nexus v2, kolem 5k tri, s texturou) v `art/source/tripo/`: stavbař zdravý, babička zdravá i infikovaná, pokladní zdravá i infikovaná, postava zdravá, infikovaný, záchranářka zdravá i infikovaná. Do hry půjdou až po úpravě týmem.
- Pravidlo „nejdřív zábava“ (jen greybox do 0.1.0) a milník 0.0.3c Proměna a útěk v roadmapě.
- `tools/level_plan.py` + `/level`: 2D plán úrovně (JSON → HTML) před 3D greyboxem; vzor `docs/levels/zombie_arena.json`.
- `tools/review_board.py` (task „ZDZ: Review board“): náhledy, screenshoty a reference vedle sebe, Schválit / Přepracovat + poznámka → `docs/review/verdicts.json`.
- `docs/godot-prohlidka.md`: prohlídka Godot editoru (12 kroků).
- Devlog: `/devlog`, `docs/devlog/`, ve hře F12 (screenshot) a Shift+F12 (záznam snímků), `tools/capture.py gif`. 6 + 4 testy.
- Specifikace 0.0.3c Proměna a útěk (`docs/design/promena_a_utek.md`): kousnutí, proměna do ~15 s. Plán úrovně umí body scénáře (`markers`).
- CI hlídá i pracovní větve `exp/**` a instaluje Pillow pro test `tools/capture.py` (CI na `main` kvůli němu padalo).
- Agent `gameplay-programmer` si API Godotu ověřuje v běžícím editoru (`mcp__godot-ai__api_manage`), nepíše ho z paměti.
- Scénáře pro hraní (F6, jen debug build): menu s 5 situacemi (od začátku, kousač vybíhá, proměna za 3 s, zombie vstává u hráče, zombie bloudí). Číslo nebo klik spustí nový pokus rovnou v situaci, F4 ji opakuje. `scripts/debug/scenarios.gd`, `NeighbourBrain.path_to`, 7 testů.
- Kouřový test `tools/smoke_test.py`: hlavní scéna bez okna, F6 a výběr klávesou, pak všechny scénáře po 3 s; selže na pádu, chybě v logu nebo nedoběhnutí. Běží v `run_tests.py`, tedy před commitem i v CI. 3 testy čtení logu.
- Záznam pokusů (jen debug build): uzel `RunRecorder` v aréně píše každý start hry do `user://runs/<datum_čas>.jsonl` vzorky hráče a zombie (`tune_record_interval` 0,1 s, F1) a události (hluk se zdrojem, údery, zásahy, předměty, chycení, změny stavu zombie a souseda, poznámky F2, výsledek pokusu). `tools/export_runs.py` je zkopíruje do `docs/playtests/runs/`, `tools/analyze_runs.py` z nich udělá souhrn `.md` s automatickými nálezy (kroužení, ztráta zblízka, konec hledání u hráče, zaseklá zombie, víc zombie) a `--html` mapu shora. Nové signály `attempt_started`, `zombie_state_changed`, `playtest_note_added`. 8 + 18 testů, headless smoke `game/tests/run_recorder_smoke.gd`.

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
