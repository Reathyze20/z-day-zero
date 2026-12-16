# Zombie: samostatné procházení (rozšíření WANDER z 0.0.3)

## KONFLIKT (částečný, psaní nezastavuje, vyžaduje rozhodnutí v sekci 7)

1. **Milník.** Roadmapa nemá pro tuto funkci řádek. 0.0.3 čeká na playtest a 0.0.4 (město) už se jednou posunulo kvůli 0.0.3a. Funkce se do týdenního limitu vejde jen jako samostatný krátký milník. Varianty:
   - **A) Milník 0.0.3b „Procházení“ (4–5 dní) po verdiktu k 0.0.3.** Plný rozsah z této specifikace (priorita P1 + P2). Město se posune o týden.
   - **B) Jen P1 (2–3 dny) jako dokončení 0.0.3.** P2 (vyrušení vzdáleným hlukem, návraty, otáčení hlavy) se spojí s 0.0.4, kde přibudou body zájmu z OSM. Město se neposune.
   Specifikace počítá s oběma: každé pravidlo má prioritu P1 / P2.
2. **Střet s `infikovany.md`.** Tato funkce přepisuje pravidla 2 (WANDER = náhodný bod v kruhu) a 21 (rozhlížení při stání) a doplňuje pravidlo 11 (návrat ze SEARCH). Slyšení, vidění, CHASE, SEARCH, ATTACK zůstávají beze změny. Záměr „zombie vyruší i jiná zombie“ se **nedělá**: `infikovany.md` v „Mimo rozsah“ vylučuje víc zombií a skupinovou koordinaci (patří do 0.0.9). Pilíře ani ADR se funkce nedotýká (podporuje pilíř 2: zombie, která se chová jako živá, dělá skrývání a ticho smysluplné).

## 1. Záměr

„Zaměřme se na chování zombie... musí být co nejrealističtější tedy samostatně chodící po okolí.“ (Tomáš). Zombie bez podnětu nestojí a nebloudí v kruhu, ale působí jako živá: chodí přes větší oblast, mění směr a tempo, zastavuje, rozhlíží se, obchází překážky, drží se průchodů, občas se vrací a může ji vyrušit okolí.

## 2. Cíl pro hráče

- Hráč zombii **pozoruje a učí se ji číst**: vidí, že chodí mezi místy (průchod, roh, otvor místnosti), a odhadne, kam půjde. Může počkat v úkrytu, až projde, nebo využít její pauzu.
- Zombie je **nepředvídatelná v detailu, ale ne v zásadě**: ví, že „tudy chodí“, neví kdy a jak rychle. Žádné pravidelné hlídkování, které jde odkoukat na sekundu.
- Pocit: zombie je v aréně **přítomná**, ne rekvizita uprostřed kruhu. Jsou tam bezpečnější a nebezpečnější chvíle (zády, v pauze, na druhé straně příčky).
- Spravedlnost: zombie neví, kde hráč je (trasa nezávisí na jeho poloze). Že se otočí a stojí, je čitelné varování, ne past.
- Agresivita zůstává tam, kde ji definuje `infikovany.md`: v reakci na hluk a zrak. Procházení jen zajistí, že se hráč s zombií potká přirozeně, ne jen když ji sám vyhledá.

## 3. Pravidla

Priorita: **P1** = základ pro týden na aréně, **P2** = doplněk (jde odložit, viz konflikt).

### Trasa (body zájmu, POI)

1. (P1) `WANDER` se skládá z **úseků**: zombie vybere cílový bod zájmu (POI), jde k němu po navmesh, po dojití (≤ `tune_arrive_distance`) udělá pauzu (pravidlo 16) nebo hned vybere další úsek.
2. (P1) Kandidátem je jen POI, který leží na navmesh, je dosažitelný, cesta k němu je dlouhá `tune_leg_min` až `tune_leg_max` m a leží nejvýš `tune_wander_radius` m od `home`.
3. (P1) Nevybere se POI, u kterého zombie stojí (≤ `tune_arrive_distance`), ani POI zablokovaný po zaseknutí (pravidlo 25).
4. (P1) POI se vybírá **váženým losem**: váha = typ × novost × domov. Typ: průchod nebo otvor (úzké místo) má váhu `tune_poi_gate_bonus`, ostatní 1.
5. (P1) Novost (krátkodobá paměť): zombie si pamatuje posledních 8 POI s časem návštěvy. Váha POI navštíveného před *t* s se násobí `tune_memory_floor + (1 − tune_memory_floor) × min(t / tune_memory_decay, 1)`. Právě navštívený POI má tedy váhu ≈ `tune_memory_floor`, po `tune_memory_decay` s plnou.
6. (P1) Domov: váha se násobí `lerp(1, 0,3, d / tune_wander_radius)`, kde *d* je vzdálenost POI od `home`. Zombie se tak drží své oblasti, ale občas zajde až k okraji.
7. (P2) Návrat: s pravděpodobností `tune_backtrack_chance` je dalším cílem **předchozí POI** (odkud přišla), novost se u něj ignoruje. Dvakrát po sobě se nevrací.
8. (P1) Trasa **nezávisí na poloze hráče**. Jediný vnější vliv je vyrušení hlukem (pravidlo 23).
9. (P1) Když scéna nemá žádné POI (nebo žádný kandidát), použije se původní `pick_wander_target` v kruhu `tune_wander_radius` s minimální délkou úseku `tune_leg_min`. Hra se tak nikdy nezasekne bez bodů zájmu.
10. (P1) Po návratu ze `SEARCH` do `WANDER` platí pravidlo 11 z 0.0.3 (`home` = aktuální pozice) a první úsek vede k nejbližšímu POI na navmesh, ne k náhodně vzdálenému. *(0.0.3d, `zombie_honicka.md` pravidlo 21: `home` = střed hledání a prvních `tune_linger_time` s má domácí oblast poloměr `tune_linger_radius`.)*

### Tempo a pohyb

11. (P1) Rychlost úseku = `tune_wander_speed` × (1 + náhodné číslo z intervalu ±`tune_pace_variation`), losuje se na začátku úseku.
12. (P1) Nejvyšší možná rychlost procházení (`tune_wander_speed` × (1 + `tune_pace_variation`)) musí být menší než `tune_investigate_speed`; pořadí rychlostí z 0.0.3 se nemění a hlídá ho test.
13. (P1) Rychlost se mění plynule o nejvýš `tune_wander_accel` m/s²; v posledním metru před cílem zpomalí. Zombie nikdy neskočí z nuly na plnou rychlost.
14. (P1) Tělo se při procházení otáčí nejvýš rychlostí `tune_wander_turn_speed`; když je úhel ke směru cesty > 60°, zombie stojí a otočí se, teprve potom jde. Rohy cesty se zaoblují (žádné ostré lámání po bodech cesty).
15. (P2) Zastavení za chůze: s pravděpodobností `tune_midleg_stop_chance` se zombie během úseku jednou zastaví na 0,5 až 1,5 s a jednou se rozhlédne.

### Pauzy a rozhlížení

16. (P1) Po dojití do POI zombie s pravděpodobností `tune_pause_chance` stojí `tune_wander_pause_min` až `tune_wander_pause_max` s (rovnoměrně), jinak jde bez zastavení dál.
17. (P1) Během pauzy se zombie rozhlédne 1–3krát (u průchodu a otvoru 2–3krát): každý pohled je náhodný úhel 20° až `tune_look_angle` od aktuálního směru, strany se střídají, na pohled se čeká 0,4 až 1,0 s. Žádné souvislé otáčení jedním směrem, jako dnes.
18. (P2) Směr pohledu (kužel vidění, debug kužel) je směr těla plus natočení hlavy v rozsahu ±`tune_head_turn_max`. Hlava míří na pohled dřív, tělo ji dohání. Bez kosti hlavy v modelu je hodnota efektivně 0 a otáčí se jen tělo.
19. (P1) Souvislé stání ve `WANDER` (bez vyrušení a bez reakční doby) nikdy nepřesáhne `tune_wander_pause_max` + 2 s.

### Vyrušení

20. (P2) **Vzdálený hluk:** hluk vyslaný ve `WANDER`, který zombie *neslyší* podle pravidel 14–15 z 0.0.3, ale jehož vodorovná vzdálenost je ≤ efektivní poloměr (po tlumení zdí) × `tune_distant_noise_factor`, zombii vyruší. Hodnota 1,0 funkci vypne. *(0.0.3d, BUG-16: vyruší jen hluk s poloměrem ≥ `tune_glance_min_radius` 3,0 m, krok plížení 2 m ne.)*
21. (P2) Reakce na vyrušení: zombie plynule zastaví, otočí hlavu i tělo ke zdroji (s odchylkou podle `tune_hearing_error`), stojí `tune_glance_time` s a pak pokračuje. **Nepřejde do `INVESTIGATE`**; slyšený hluk se řídí beze změny pravidly 3 a 14–17 z 0.0.3.
22. (P2) Další vyrušení je možné nejdřív po `tune_glance_cooldown` s od předchozího.
23. (P2) Po vyrušení mají POI ve směru ±45° od zdroje hluku po dobu `tune_noise_bias_time` s váhu × `tune_noise_bias`. Zombie tak „zamíří tím směrem“, ale ne přímo ke zdroji.
24. (P1) Zrak má vždy přednost: když zombie během pauzy, vyrušení nebo chůze hráče uvidí podle pravidel 18–20 z 0.0.3, platí reakční doba a `CHASE` beze změny. Procházení nesmí reakci zdržet.

### Zaseknutí

25. (P1) Když zombie při chůzi urazí za `tune_stuck_time` s méně než `tune_stuck_min_move` m, úsek zahodí, POI zablokuje na 30 s a vybere jiný. Incident se započítá do ladicí statistiky.
26. (P1) Když k vybranému POI neexistuje cesta, vybere se jiný hned, bez čekání a bez stání.
27. (P1) Od zaseknutí do nové trasy uplyne nejvýš 1 s.

### Zbytek automatu a ladění

28. (P1) `INVESTIGATE`, `CHASE`, `SEARCH`, `ATTACK` a rychlosti mimo `WANDER` se nemění. *(0.0.3d: `CHASE` a `SEARCH` mění `zombie_honicka.md`.)* Přerušený úsek se zahodí, paměť navštívených POI zůstává.
29. (P1) F3 u zombie navíc ukáže: podstav (`WALK`, `PAUSE`, `LOOK`, `GLANCE`, `BACK`), čáru k cílovému POI, značky POI s věkem v paměti (čím čerstvější, tím tmavší), počet zaseknutí, počet pokrytých sektorů arény 3 × 3 a nejdelší souvislé stání (pro playtest).
30. (P1) Funkce používá jen skupinu `player` (jen pro zrak jako dosud) a `Events.noise_emitted`. Žádné `get_node("../...")`.

## 4. Laditelné hodnoty

Všechny `@export var tune_*` na zombie (skupina `tunable`, panel F1). Existující hodnoty se nepřejmenovávají.

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_wander_speed` (existuje) | 1,0 | m/s | 0,5–1,5 | Zombie chodí svižněji, ale (1 + `tune_pace_variation`) × hodnota musí zůstat pod `tune_investigate_speed`. |
| `tune_wander_radius` (existuje, nově dosah domácí oblasti) | **20** (dřív 8) | m | 5–40 | Zombie chodí dál od domova, pokrývá víc plochy. Pozor: uložený preset s 8 ji zúží. |
| `tune_wander_pause_min` / `_max` (existují) | 1,0 / 3,0 | s | 0–6 | Zombie stojí déle, víc příležitostí k proklouznutí. |
| `tune_pace_variation` | 0,3 | podíl | 0–0,5 | Tempo úseků se víc liší, chůze působí živěji, hůř se odhaduje příchod. |
| `tune_wander_accel` | 2,0 | m/s² | 0,5–6 | Rozjezd a zastavení jsou prudší, chůze strojovější. |
| `tune_wander_turn_speed` | 2,5 | rad/s | 1–6 | Zombie se při chůzi otáčí rychleji, zatáčky jsou ostřejší. |
| `tune_leg_min` | 5 | m | 2–15 | Zombie chodí jen na delší vzdálenosti, žádné drobné přesuny. |
| `tune_leg_max` | 25 | m | 10–50 | Možné jsou delší přechody přes celou arénu. |
| `tune_poi_gate_bonus` | 2,0 | × | 1–4 | Zombie víc chodí průchody a otvory, ty jsou nebezpečnější. |
| `tune_memory_decay` | 120 | s | 20–300 | Zombie se déle nevrací na stejná místa, hůř se zabydluje. |
| `tune_memory_floor` | 0,1 | podíl | 0–1 | Čerstvě navštívené místo se opakuje snáz, víc se vrací. |
| `tune_pause_chance` | 0,75 | podíl | 0–1 | Zombie se u cíle zastavuje častěji. |
| `tune_midleg_stop_chance` | 0,15 | podíl | 0–0,5 | Zombie častěji zastaví uprostřed cesty. |
| `tune_look_angle` | 70 | stupně | 30–120 | Rozhlíží se do širšího rozsahu, víc směrů s kuželem vidění. |
| `tune_head_turn_max` | 50 | stupně | 0–80 | Hlava jde víc stranou, kužel se vychyluje od směru chůze. |
| `tune_backtrack_chance` | 0,12 | podíl | 0–0,4 | Zombie se častěji vrací, trasa je rozcuchanější. |
| `tune_distant_noise_factor` | 1,6 | × | 1–3 | Zombie reaguje na hluk z větší dálky (1 = vypnuto). |
| `tune_glance_time` | 2,0 | s | 0,5–5 | Zombie po vyrušení stojí déle. |
| `tune_glance_cooldown` | 4,0 | s | 1–15 | Další vyrušení přijde později. |
| `tune_noise_bias` | 3,0 | × | 1–6 | Po vyrušení míří silněji směrem k hluku. |
| `tune_noise_bias_time` | 20 | s | 5–60 | Vliv vyrušení trvá déle. |
| `tune_stuck_time` | 2,0 | s | 1–5 | Zaseknutí se pozná později. |
| `tune_stuck_min_move` | 0,3 | m | 0,1–1 | Zaseknutí se pozná dřív (i při pomalé chůzi). |

Kontrola vztahů: `tune_wander_speed` × (1 + `tune_pace_variation`) = 1,3 < 2,2 < 3,5 < 4,5 < 6,0 < 6,5. `tune_wander_pause_min` ≤ `_max`, `tune_leg_min` < `tune_leg_max`.

Dopad na vyváženost: procházení celé arény zvýší šanci náhodného setkání. Hodnoty `tune_wander_radius`, `tune_leg_max` a `tune_pause_chance` jsou první, co se ladí, když počet chycení (kritérium 5 z `infikovany.md`) vyjede nad ~6 za 5 minut.

## 5. Mimo rozsah

**Až do 0.0.4 (město):**
- POI z OSM (křižovatky, vstupy do budov, středy ulic, chodníky), domácí oblast podle ulice nebo zóny 2 × 2, chůze po chodnících. V 0.0.3b jsou POI ručně rozmístěné uzly v aréně; rozhraní (skupina `wander_poi` + typ) je stejné, takže město jen dodá jiný zdroj bodů.
- Generované výřezy, kde POI chybí nebo jsou nedosažitelné (řeší fallback z pravidla 9, ladění per seed až s městem).

**Až do 0.0.5 (interiéry):** chození do budov, dveře (zombie je ignoruje, `infikovany.md`).

**Až do 0.0.8 (den / noc):** jiné tempo a aktivita v noci. Parametry (`tune_wander_speed`, `tune_pause_chance`) jsou připravené, žádná logika.

**Až do 0.0.9 (šíření / spawn):** více zombií, vzájemné vyhýbání a zácpy, vyrušení jinou zombií, davy a hordy (v `infikovany.md` vyloučeno), počet a rozmístění zombií podle zóny.

**Nikdy v této funkci:** zombie nesleduje hráče skrytě (žádné šmírování polohy), žádný nový stav automatu `next_state` (podstavy jsou jen uvnitř `WANDER`), žádná nová animace (využijí se `idle` a `shamble`; rozhlížení = natočení těla a hlavy), žádné zvuky. „Co NEDĚLÁME“ v GDD se funkce nedotýká.

## 6. Jak poznáme, že je to zábavné

Otázka pilotu: „Je zábavné utíkat před rychlou zombií a schovávat se?“ Zde: dává živá zombie schovávání a ticho smysl?

Měřitelné (z F3 statistik a záznamu bez hráče; arénu dělíme na 9 sektorů 10 × 10 m):
1. **Pokrytí:** zombie bez podnětu navštíví za 2 minuty alespoň 4 z 9 sektorů a za 5 minut alespoň 7 z 9, včetně místnosti a průchodu v příčce.
2. **Stání:** nejdelší souvislé stání ≤ `tune_wander_pause_max` + 2 s (8 s); podíl času ve stoje za 5 minut je 15–40 %.
3. **Zaseknutí:** 0 zaseknutí delších než 5 s za 5 minut; automatická detekce (pravidlo 25) smí zasáhnout nejvýš 1krát.
4. **Rozmanitost směrů:** z úseků za 5 minut se použije alespoň 6 z 8 směrů (oktantů) a žádný není víc než 35 %; stejný POI nikdy dvakrát po sobě a ≤ 2 návštěvy téhož POI v 6 po sobě jdoucích úsecích.
5. **Rozmanitost tempa:** rychlosti úseků mají rozpětí aspoň ±15 % kolem `tune_wander_speed`.

Pozorovatelné na playtestu:
6. Hráč aspoň jednou **počká v úkrytu nebo za rohem, až zombie projde**, místo útěku, a řekne, že „věděl, kudy půjde“ (nebo „že tudy chodí“).
7. Hráč o zombii mluví jako o někom, kdo něco dělá („hlídá průchod“, „zase se vrací“), ne jako o „motající se věci uprostřed“.
8. Počet chycení za 5 minut zůstane v 1–6 (kritérium 5 z `infikovany.md`); setkání jsou ze 2/3 čitelná („viděl jsem ji první“).

## 7. Otevřené otázky pro režiséra

1. **Priorita a čas:** varianta A (milník 0.0.3b po verdiktu k 0.0.3, město o týden později) nebo B (jen P1 hned, vzdálený hluk, návraty a hlava až s městem)? Doporučení: A, protože P2 je to, co dělá zombii „živou“.
2. **Pocit z potkávání:** má zombie, když teď prochází celou arénu, hráče **častěji nacházet** (hlídkuje, kdo se neschová, je chycen), nebo má zůstat spíš pasivní a hráč ji hledá sám? Ovlivní to výchozí `tune_wander_radius`.
3. **Čitelnost rozhlížení:** má být otáčení hlavy a těla **výrazné a přehnané** (hráč ho vidí z dálky a může reagovat), nebo **nenápadné** (těžší, ale „realističtější“)? Ovlivní `tune_head_turn_max` a `tune_look_angle`.
4. **Vzdálený hluk:** vadí, že se zombie na hluk, který ještě nestačí na vyšetřování, otočí a chvíli ho sleduje (hráč má varování, ale kužel vidění se tím může obrátit k němu)? Nebo má zůstat při starém „neslyším = nic se neděje“ a vyrušení vypadne (P2)?

## 8. Technické poznámky pro programátora (netýkají se režiséra)

- **POI v aréně:** `zombie_arena.gd` (kód staví geometrii) vytvoří uzly `Marker3D` ve skupině `wander_poi` s metadatem `poi_type` (`gate`, `corner`, `open`). Orientační návrh (před použitím ověřit proti navmesh a přichytit na ni): průchod v příčce (3, −5,5), (3, −2,5), otvor místnosti venku (−4, 6) a uvnitř (−9, 5,5), kouty místnosti, roh arény (±12, ±12), sloup (−2, −9) → (−2, −7), sloup (6, 4) → (4,5, 4), konec auta (9, 8) → (6,5, 8), auto (−1, 10,5) → (−1, 8), střed (0, 0), sever za příčkou (−10, −10), (0, −12), (10, −10). Cílem je 12–16 bodů, aby 8prvková paměť dávala smysl. Do 0.0.4 stejné rozhraní naplní generátor města.
- **Čistá logika** do `ZombieBrain` jako `static func` plus testy v `test_zombie.gd` (rng předávaný parametrem, seed → deterministické):
  - `poi_weight(poi_type, age_since_visit, dist_from_home, params) -> float` (novost, domov, gate bonus, bias),
  - `pick_poi(candidates, weights, rng) -> int` (vážený los, -1 když nic),
  - `filter_candidates(...)` (délka úseku, dosah od home, zablokované, stojí-li zde),
  - `leg_speed(base, variation, rng) -> float`, rozšířit `speeds_are_ordered` o maximum,
  - `look_sequence(rng, count, max_angle) -> Array[float]`,
  - `is_stuck(window_displacement, stuck_min_move) -> bool`,
  - `distant_noise(distance, effective_radius, factor) -> bool` (jen pásmo mezi „slyší“ a „tuší“),
  - `octant(dir) -> int` a `sector(pos, arena_half) -> int` pro statistiku,
  - testy: váha po návštěvě klesá a po `tune_memory_decay` se vrátí, POI mimo radius se nevybere, `tune_leg_min` se dodržuje, backtrack dvakrát po sobě nenastane, `pick_wander_target` fallback.
- **Simulační test bez fyziky:** projít `pick_poi` 1 000krát nad grafem POI z arény s pevným seedem a změřit rozložení sektorů, oktantů a opakování (kritéria 1, 4). Test běží v `tools/run_tests.py`.
- **Test na scéně (ručně / MCP):** zombie bez hráče 5 minut při zrychleném čase, výpis F3 statistik (sektory, nejdelší stání, zaseknutí, rozpětí rychlosti). Zrychlení dělat změnou `Engine.time_scale`, ne změnou `tune_*`.
- **Úpravy `zombie.gd`:** `_move` ve `WANDER` rozdělit na podstavy (`WALK`, `PAUSE`, `LOOK`, `GLANCE`); dnešní konstantní `LOOK_AROUND_FACTOR` pro pauzu nahradit sekvencí pohledů; `_on_noise` dnes vrací před výpočtem, když `can_hear` selže, takže pásmo „tuší“ musí vyhodnotit před tímto návratem a nesmí ovlivnit `_pending_noise`. `Events` zůstane beze změny.
- **Plynulost chůze:** rychlost přes `move_toward` s `tune_wander_accel`; zaoblení rohů pomocí předhledu na další bod cesty, ne přepínáním při 0,35 m; kontrola zaseknutí z posunu za okno (kruhový buffer pozic), ne z rychlosti (kolize se stěnou drží rychlost nenulovou).
- **Hlava:** `ZombieVisual` / `CharacterVisual` musí umět natočit kost `head` vůči tělu. Pokud to rig neumožní bez zásahu do generátoru, P2 pravidlo 18 se v 0.0.3b nedělá (zapsat do logu rozhodnutí) a otáčí se jen tělo. Rychlost chůze animace (`locomotion_anim.gd`) čte skutečnou rychlost, takže proměnné tempo a pomalé rozjezdy se projeví samo; zkontrolovat, že klipy při 0,7 m/s nevypadají klouzavě.
- **Preset:** `tune_wander_radius` mění výchozí hodnotu z 8 na 20; zkontrolovat `game/presets/` a případně preset přepsat.
- **Do `docs/decisions/log.md`** po schválení zapsat: zvolenou variantu A/B, rozhodnutí k pravidlu 18 a změnu výchozího `tune_wander_radius`.

## Změny při implementaci (po QA, 2026-12-16)

Laděné hodnoty a jedna úprava pro arénu, záměr spec se nemění:
- `tune_wander_pause_min` / `_max` 1,0 / 3,0 → **2,5 / 4,5** s a `tune_pause_chance` 0,75 → **0,9**. Důvod: podíl stání byl 13–17 %, pod kritériem 15–40 %; nově 20–26 %.
- Strop stání z pravidla 19 platí pro celý rozsah `tune_wander_turn_speed` (otáčení a rozjezd se započítají do pauzy).
- Na aréně je domov procházení **střed arény**, ne místo aktivace (zombie vzniká proměnou souseda v rohu a jinak by východ arény nikdy neprošla; BUG-8). Po `SEARCH` platí dál pravidlo 10. Ve městě (0.0.4) bude domovem zóna.
- Žádný POI nesmí být 3× v 6 po sobě jdoucích úsecích (tvrdé pravidlo, i pro návraty).
