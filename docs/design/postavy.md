# Postavy (milník 0.0.3a)

## KONFLIKT – vyřešeno 2026-12-15: schválena varianta A (viz `docs/decisions/log.md`)

Záměr se bije s **roadmapou**, ne s pilíři ani s ADR 0002:

- `roadmap.md`, sekce Pilot: „Všechno greybox (kvádry, kapsle). Žádná finální grafika.“ a „Odložená rozhodnutí: Finální postavy a zombie ... před finálními postavami, ADR 0002 zatím platí.“ Milník 0.0.3a (modely, rig, animace) je přesně to, co pilot odkládá. Také `infikovany.md` sekce 5 řadí „animace, finální model“ mimo 0.0.3.
- Milník 0.0.3a v roadmapě neexistuje. Další na řadě je 0.0.4 (procedurální město), tedy největší riziko pilotu. Týden na postavy ho posune.
- Pilíře: neodporuje (pilíř 2: zombie musí být čitelná a děsivá z výšky). „Co NEDĚLÁME“: nedotýká se. ADR 0002: ručně modelováno v Blenderu = v pořádku. Pozor: turnaroundy jsou podklad (ADR povoluje AI na „návrhy“), do hry nejdou a model se staví ručně od nuly; zapsat to do `log.md`, aby byla stopa pro Steam označení AI.

**Varianta A (doporučená): vložit 0.0.3a jako výslovnou výjimku.** Roadmapa dostane řádek 0.0.3a mezi 0.0.3 a 0.0.4 a větu „postavy jsou stylizované low-poly s jednoduchým rigem, prostředí zůstává greybox“. Zapíše se do `log.md`. Přínos: playtest 0.1.0 pak testuje pocit z pohybu (chůze vs. plížení vs. sprint se čte i očima, ne jen hlukem), zombie je čitelná jako hrozba. Cena: týden navíc před městem; řez rozsahu viz sekce 3.

**Varianta B: nedělat teď.** Kapsle zůstávají do 0.1.0, postavy se zařadí do vertical slice po playtestu. Přínos: pilot se nezdrží, nic se nezahodí, kdyby playtest řekl „zahodit“. Cena: playtesteři hodnotí napětí z kapslí, což může zábavu podcenit (pozice zombie a směr pohledu se čtou hůř).

Zbytek souboru platí pro variantu A. Při variantě B se soubor neschvaluje a přesune se do vertical slice.

## 1. Záměr

Milník 0.0.3a Postavy: low-poly modely hráče (šedá mikina, džíny, tenisky) a základního infikovaného (stejné oblečení, zelená kůže, potrhané) podle turnaroundů v `docs/references/` (`postava_zdrava_turnaround_01.png`, `infikovany_turnaround_01.png`), ručně v Blenderu přes bpy skript, s rigem a jednoduchými animacemi stání / chůze / běh / plížení, do 2000 trojúhelníků na postavu, jedna sdílená paleta. Ve hře nahradí kapsle hráče a zombie; logika AI ani pohybu se nemění.

## 2. Cíl pro hráče

- Hráč na první pohled pozná, kde je jeho postava, kam hledí a co dělá (stojí / plíží se / jde / sprintuje). Plížení vypadá nízko a opatrně, sprint vypadá jako sprint.
- Zombie je z výšky okamžitě čitelná jako nepřítel: zelená kůže, shrbená, couravá. Hráč pozná „zombie bloudí“ (pomalu) a „zombie mě honí“ (běží) podle pohybu, ne jen podle debug barvy.
- Chůze nikdy nekluže: nohy odpovídají skutečné rychlosti. Rychlý sprint zombie (6,0 m/s) vypadá hrozivě oproti couravému bloudění (1,0 m/s).
- Pocit: postavy jsou „moje“ a „jejich“, hra přestává být greybox, ale nic neodvádí pozornost od hlavní smyčky.

### Co se čte z izometrické výšky

Kamera je shora a zdálky (hráč 1,8 m), proto platí:

- Čte se **silueta, barva a pohyb**: hlava s vlasy, kapuce na zádech, hrbení, rozmach rukou a nohou, zelená hlava a ruce zombie proti šedé mikině.
- Nečte se: obličej, prsty, tkaničky, kapesy, švy. Proto **bez detailu tváře** (hráč: hlava s vlasy a nosem jako ukazatelem směru, zombie: zelená hlava, dvě tmavé oční jamky; žádná ústa ani zuby), **ruce bez prstů** (blok / zahnutý klín), tenisky jako jeden kus s bílou podrážkou.
- Rozdíl zombie × hráč nesmí stát jen na barvě kůže: zombie má vždy hrbení vpřed, svěšenou hlavu a ruce před tělem (v klidové pozici modelu), potrhaný lem rukávu a nohavice.

## 3. Pravidla

### Modely

1. Existují dva modely `postava_hrac` a `zombie_zakladni` (`.glb` v `game/assets/models/`, zapsané v `art/assets.toml`, generované bpy skriptem v `art/blender/generators/`; `.glb` se ručně needituje).
2. Každý model má méně než 2000 trojúhelníků (cíl ~1200); build to vypíše a při překročení selže.
3. Oba modely používají jen paletu `art/palette/palette.png` (žádná textura navíc); nové barvy jsou přidané na konec `palette.json`.
4. Výška hráče je 1,8 m, zombie 1,75 m ve stoje (bez hrbení by byla 1,8); počátek na zemi uprostřed, model hledí do -Z v Godotu (ve zdrojovém Blenderu do +Y).
5. Hráč: šedá mikina s kapucí na zádech, tmavě modré džíny s vyhrnutými nohavicemi, šedé tenisky s bílou podrážkou, tmavé vlasy, kůže `kuze`.
6. Zombie: stejné oblečení a vlasy, kůže zelená (`kuze_zombie`), levý rukáv roztržený (odkrytá zelená předloktí), levá nohavice roztržená pod kolenem (odkrytá zelená holeň), dvě až tři skvrny `krev` (jen několik ploch, ne textura), oční jamky `cerna`.
7. Zombie má zhruba stejnou hmotnost siluety jako hráč (nesmí být tak odlišná, že mění pocit z kolizí; kolizní kapsle zůstává 0,35 / 1,8 pro obě).
8. Model se vizuálně shoduje s turnaroundem v siluetě a barvách, ale ne do detailu (reference jsou podklad, do hry nejdou).

### Rig a animace

9. Oba modely sdílejí stejnou kostru a pojmenování kostí (zhruba 16 kostí: pánev, páteř, hrudník, hlava, 2× paže / předloktí / ruka, 2× stehno / holeň / chodidlo), takže animace jde použít na obou.
10. Skinning je tuhý: každý díl modelu je přiřazen jedné kosti (bez vážení); klouby se kryjí přesahem dílů.
11. Hráč má 4 smyčky: `idle`, `sneak` (1,6 m/s), `walk` (3,5 m/s), `run` (6,5 m/s). `sneak` je nízký (pánev níž o ~0,25 m, trup skloněný, malé kroky).
12. Zombie má 3 smyčky: `idle` (hrbení, houpání, pomalu otáčí hlavou), `shamble` (couravá chůze, referenční rychlost 2,2 m/s), `run` (předklon, natažené ruce, referenční rychlost 6,0 m/s).
13. Animace se vybírá podle **skutečné vodorovné rychlosti** postavy, ne podle stavu automatu: hráč: `< tune_anim_idle_threshold` = `idle`, jinak nejbližší klip podle režimu pohybu hráče (`current_mode`); zombie: `< tune_anim_idle_threshold` = `idle`, `< tune_zombie_run_threshold` = `shamble`, jinak `run`.
14. Rychlost přehrávání = skutečná rychlost / referenční rychlost klipu, omezená na `tune_anim_min_scale` až `tune_anim_max_scale`. Zombie `burst` (6,0) a `chase` (4,5) tak používají tentýž klip `run` v různém tempu, `wander` (1,0) a `investigate` (2,2) klip `shamble`.
15. Přechod mezi klipy trvá `tune_anim_blend` s (prolnutí, žádné skoky).
16. Stavy zombie `SEARCH` a `ATTACK` (zástupné chycení) nemají vlastní klip: `SEARCH` rozhlížení = `idle`, `ATTACK` = `idle` (hráč je v tu chvíli znehybněný). Vlastní útok, rvačka a smrt jsou mimo rozsah.
17. Hráč se otáčí k myši (existující chování): model se otáčí uzlem `Visual`, animace se přehrává nezávisle na směru. Při pohybu bokem nebo pozadu vůči pohledu se animace nepřepíná na couvání (v 0.0.3a jen dopředný klip podle rychlosti).

### Napojení ve hře

18. `player.tscn` a `zombie.tscn`: kapsle (`Body`, `Nose`) se nahradí instancí modelu pod uzlem `Visual`; `CollisionShape3D`, skripty, skupiny a signály zůstávají beze změny.
19. Žádná změna pravidel pohybu, AI, hluku, slyšení, vidění, staminy ani chycení; všechny existující testy projdou beze změny.
20. Čistá logika výběru klipu a tempa (pravidla 13, 14) je `static func` s testem (viz sekce 7).
21. Debug stav zombie (F3) zůstává: text nad hlavou, kužel, `last_known`. Dřívější barva kapsle podle stavu se bez F3 nezobrazuje (model má přirozené barvy); s F3 se může stav ukázat jen textem / prstencem, ne obarvením modelu (technická volba programátora).
22. Hra je po každém kroku spustitelná: dokud model chybí, drží se kapsle (zástupně).

### Rozsah týdne a řez

23. Pořadí práce (a pořadí, v jakém se při nestihnutí ořezává od konce):
    1. Paleta + model hráče + kostra + `idle` / `walk` (dny 1–2, napojení do hry hned).
    2. `sneak` + `run` hráče (den 3).
    3. Model zombie na stejné kostře + `shamble` / `run` / `idle` (dny 3–4).
    4. Ladění, náhledy v `art/previews/`, screenshot ve hře při výchozí kameře (den 5).
24. Když se nestíhá: zombie dočasně použije klipy hráče (`walk` místo `shamble`, `run` místo `run`) a vlastní zombie klipy se odloží; roztržení oblečení se zjednoduší na barevné plochy bez změny geometrie.

## 4. Laditelné hodnoty

`@export var tune_*` na uzlu postavy ve skupině `tunable` (panel F1). Rozměry a počty trojúhelníků jsou parametry generátoru v `assets.toml`, ne `tune_*`.

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_anim_idle_threshold` | 0,2 | m/s | 0,05–0,5 | Postava se déle tváří „stojí“, i když se pomalu hýbe (riziko klouzání). |
| `tune_zombie_run_threshold` | 3,0 | m/s | 2,3–4,4 | Zombie déle couravě chodí, `run` se zapne až při rychlém pronásledování. |
| `tune_anim_min_scale` | 0,5 | × | 0,3–1 | Pomalé pohyby se přehrávají rychleji než odpovídá rychlosti. |
| `tune_anim_max_scale` | 1,6 | × | 1–2 | Nohy se mohou točit rychleji, hrozí „kolotoč“. |
| `tune_anim_blend` | 0,15 | s | 0–0,4 | Změna chůze na běh je plynulejší, ale vypadá líně. |
| `tune_model_scale` | 1,0 | × | 0,8–1,2 | Postava je větší, hůř se vejde do průchodů vizuálně (kolize se nemění). |

Referenční rychlosti klipů (3,5 / 6,5 / 1,6 hráč, 2,2 / 6,0 zombie) jsou vlastnost klipu, ne ladění; musí odpovídat rychlostem z `player.gd` a `infikovany.md`.

## 5. Mimo rozsah

- Obličejová mimika, prsty, tkaničky, kapesy, textury (art-style: žádné malované textury).
- Více zombie typů, ženské / dětské / další postavy z `docs/references/` (jiné turnaroundy se řeší v dalším milníku; nový typ = nový generátor / varianta, kostra se sdílí).
- Animace útoku, chycení, rvačky, smrti, zranění, krčení za krytím, otevírání dveří, kopání do barikád, couvání a pohybu bokem.
- Změna oblečení, výběr postavy, vybavení v ruce (zbraň, baterka).
- Zvuky kroků a vokalizace (hluk po krocích zůstává stávající `Events.noise_emitted`).
- Ragdoll, IK nohou na schodech, fyzika oblečení.
- Změna kolizí, pohybu nebo AI (viz 0.0.3, `infikovany.md`).
- Nic z „Co NEDĚLÁME“ (vozidla, multiplayer, obří svět, stavění) se nedotýká; co-op friendly: model nemá globální stav.

## 6. Jak poznáme, že je to zábavné

Otázka pilotu: „Je zábavné utíkat před rychlou zombií a schovávat se?“ Postavy tu pomáhají čitelnosti.

1. Playtester při první zombii ve scéně řekne „to je zombie / infikovaný“ do 2 s, bez nápovědy a bez F3.
2. Hráč aspoň jednou reaguje na pohyb zombie očima (např. přestane sprintovat, protože zombie jen couravě bloudí, nebo se schová, když vidí, že zombie „zrychlila“), a řekne, co ho k tomu vedlo.
3. Nikdo nenapíše „postava klouže po zemi“ nebo „nepoznám, jestli se plížím“. Plížení je na první pohled odlišitelné od chůze.
4. Screenshot ve výchozí kameře a v nejvzdálenějším zoomu: hráč a zombie se od sebe a od okolí dají rozlišit na vzdálenost 14 m (dosah vidění zombie).
5. Snímky za sekundu a pocit z ovládání se oproti kapsli nezhorší (žádné zpoždění otáčení, žádné klouzání).

## 7. Testovatelná čistá logika

Nový soubor `game/scripts/anim/locomotion_anim.gd` (`extends RefCounted`, jen `static func`) a `game/tests/test_locomotion_anim.gd`:

- `clip_for_player(speed, mode, idle_threshold) -> String`: 0 = `idle`, sneak / walk / sprint odpovídají klipům, pod prahem vždy `idle`.
- `clip_for_zombie(speed, idle_threshold, run_threshold) -> String`: 0 = `idle`, 1,0 a 2,2 = `shamble`, 4,5 a 6,0 = `run`.
- `play_scale(speed, ref_speed, min_scale, max_scale) -> float`: poměr se ořízne; ref_speed ≤ 0 nepadá.
- Kontrolní test, že referenční rychlosti klipů souhlasí s výchozími rychlostmi hráče a zombie (aby se klipy nerozešly s `tune_*`).

Build modelů: kontrola počtu trojúhelníků (< 2000) a že oba modely mají stejné jména kostí a obsahují očekávané klipy; vizuální kontrola náhledu v `art/previews/` a screenshot ve hře přes MCP.

## 8. Poznámky pro programátora a tech-artista (technické, nerozhodují se s režisérem)

- `Builder` v `zdz_common.py` neumí kostru ani animace. Doporučení: `part(name)` mapovat na kost (tuhé přiřazení do vertex group), kostru a keyframe animace vytvořit v bpy skriptu generátoru, `export_glb` rozšířit o animace a ověřit, že `export_apply=True` neničí kostru. Generátory obou postav sdílí společnou funkci kostry (např. `zdz_rig.py`).
- Orientace: Blender +Y dopředu, export Y-up dává v Godotu -Z dopředu, což odpovídá `yaw 0 = -Z` v `player.gd`.
- Godot: `AnimationPlayer` (nebo `AnimationTree`) pod instancí modelu, přepínání klipů v `_process` podle rychlosti z `velocity`; hráč používá `current_mode`, zombie jen rychlost. Zombie přebarvení kapsle (`_material.albedo_color` v `zombie.gd`) se po výměně modelu musí odstranit nebo přesunout na debug.
- Model se instancuje pod `Visual`, aby zůstalo stávající otáčení hráče. `Nose` mizí (směr dává hlava / nos modelu).
- Nové barvy na konec `palette.json` (pracovní názvy): `mikina_seda`, `mikina_seda_tmava`, `dziny_modre`, `dziny_obrub`, `tenisky_seda`, `kuze_zombie`, `kuze_zombie_tmava`. Existující `kuze`, `bila`, `cerna`, `krev` se využijí.
- Zápis do `docs/decisions/log.md`: výjimka z greyboxu (varianta A), AI podklad jen jako reference.

## 9. Otevřené otázky pro režiséra

1. **Konflikt s roadmapou:** varianta A (vložit 0.0.3a před město) nebo B (kapsle do 0.1.0)?
2. **Rozlišení hráč × zombie:** oba mají stejnou mikinu a džíny. Stačí zelená kůže, hrbení a potrhání, nebo má mít zombie navíc výraznější signál (tmavší a špinavější mikina, krev)? Důležité hlavně pro co-op, kde bude víc hráčů ve stejné mikině.
3. **Vzhled hráče:** zůstat u tmavých vlasů, bez obličeje (z výšky nečitelné), nebo chceš aspoň zjednodušený obličej kvůli budoucím záběrům / menu?
4. **Priorita:** je pro playtest důležitější mít hotovou zombie (hrozba se čte), nebo hráče? (Při nestihnutí se ořezává zombie klipy, viz pravidlo 24.)
