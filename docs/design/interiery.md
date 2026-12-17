# Specifikace: 0.0.5a Interiéry, budovy a průhled

> Stav: návrh ke schválení producentem (autonomní režim, log 2026-12-17). Greybox, žádná nová grafika.
> Podklady: roadmapa 0.0.5a, `plan-vyvoje.md` (0.0.5a + 0.0.5b, revize 2026-12-16), ADR 0004,
> `budovy-a-interiery.md` (C1, C2, C6), `telo_a_utek.md` (dveře 32–40), `smysly.md`, `mesto.md`, `sireni.md`.
> Číslování pravidel je vlastní („interiéry 12“).

## 1. Záměr

Roadmapa 0.0.5a (režisér 2026-12-16): „Do každé budovy jde vstoupit. Obecná šablona (patra, pokoje, dveře,
schody) generovaná z polygonu v Godotu, interiér vzniká jen v okolí hráče. Výřez zdí kolem hráče a skrytí pater
nad ním. Dveře zamčené / otevřené podle seedu, vypáčení s hlukem. Do místnosti je vidět, až když v ní postava je
(budovy zvenku vždy); hráč dveře zavírá; okna, kterými je vidět ven i dovnitř; zombie jde za hráčem do budovy
i do patra.“

## 2. Cíl pro hráče

Budova je **úkryt, za který se platí**. Hráč vběhne do domu, zabouchne a stojí ve tmě místnosti, kterou zná jen
on. Oknem vidí ulici a zombie, která jde kolem. Ví, že ho tím oknem může vidět i ona. Neví, co je za dalšími
dveřmi. Zamčený byt láká, ale páčení je slyšet přes půl ulice.

- **Lidská hodnota:** bezpečí (úkryt) a znalost (co je za dveřmi, kdo je venku).
- **Emoce:** úleva po zabouchnutí, napětí u okna a před zavřenými dveřmi (princip 2: očekávání je polovina
  strachu), panika, když zombie dupe po schodech za ním.
- **Pocit, který chceme slyšet:** „Zavřel jsem se nahoře a slyšel jsem ji bouchat dole.“ „Viděl jsem ji oknem
  a radši jsem od okna odešel.“
- **Otázka pilotu** („Je zábavné utíkat před rychlou zombií a schovávat se?“), tady: **stane se budova
  místem, kde se hráč rozhoduje (dveře, okno, patro), a ne bezpečnou krabicí?**

## 3. Pravidla

### 3.1 Plán budovy (čistá logika, bez scény)

1. Každá budova má plán `BuildingPlan.make(footprint, floors, door_slots, type, seed, building_id)`.
   Stejné vstupy dají vždy stejný plán (test determinismu, co-op).
2. Půdorys se převede do rámu nejmenšího opsaného obdélníku, rastruje se po 0,5 m a rozloží na nejvýš
   `tune_max_rects` obdélníků se stranou aspoň `tune_min_room_side`. Co zbude, je **plná hmota**
   (shora tmavý kvádr, nevstupuje se).
3. Obdélník menší než `tune_corridor_area` je jedna místnost, nebo se BSP dělí na místnosti s cílovou
   plochou `tune_room_target_area`. Žádná místnost nemá stranu kratší než `tune_min_room_side`.
4. Obdélník větší než `tune_corridor_area` dostane chodbu šířky `tune_corridor_width` podél delší osy
   a místnosti po obou stranách, nebo po jedné, když na dvě nestačí hloubka.
5. Obdélník větší než `tune_hall_area` a budova typu kostel nebo velká jiná je **hala**: jedna místnost.
6. Garáž a budova do `tune_single_room_area` je vždy jedna místnost.
7. Sousední místnosti z jednoho dělení BSP spojují vnitřní dveře 1,0 × 2,1 m (`CityMetrics.DOOR_W/H`),
   nikdy blíž než 0,5 m od rohu. Každá další sousední dvojice dostane dveře s pravděpodobností
   `tune_extra_door_chance` (smyčky na útěk).
8. Z každých vstupních dveří vede cesta do každé místnosti (test souvislosti grafu místností na všech
   budovách 3 seedů města).
9. Vstupní dveře leží na `door_slots` z města. Když slot neleží na hraně obdélníku, posune se na nejbližší
   bod hrany, která je zároveň vnější zdí.
10. Do každé budovy jde vstoupit (test na všech budovách 3 seedů). Výjimka: budova, do které se nevejde
    obdélník 2,0 × 2,0 m (trafostanice, kiosek), je kulisa. Takových smí být nejvýš 1 % budov, jinak se
    snižuje `tune_min_room_side`.
11. Budova s 2 a více podlažími má schodiště: obdélník 2,4 × `tune_stair_length` u vstupní chodby nebo
    místnosti, na stejném místě ve všech patrech. Rampa vede vždy z patra f do f + 1.
12. Patra nad přízemím mají stejnou dispozici jako první patro (generuje se jednou). Počet pater je z dat
    města, výška patra `CityMetrics.FLOOR_HEIGHT` 3,0 m.
13. Okna jsou na vnějších zdech místností: jedno na každých `tune_window_spacing` m zdi, aspoň jedno na
    místnost s vnější zdí, parapet `tune_window_sill`, výška `tune_window_height`. Okno nikdy nesedí
    na dveřích ani 0,5 m od rohu.
14. Každý obdélník, místnost, dveře a okno mají stabilní id (`building_id:floor:index`). Na id stojí loot,
    barikády i rozdílový stav pozdějších milníků.

### 3.2 Dveře, zámky a vypáčení

15. Stav dveří na začátku je čistá funkce `door_state(seed, building_id, door_id, type)`:
    `OPEN`, `CLOSED`, nebo `LOCKED`. Odemčené dveře jsou zavřené s pravděpodobností `tune_door_closed_share`.
16. Matice přístupnosti (`budovy-a-interiery.md` 2.1, obecná šablona):
    - rodinný dům, garáž, kostel: vstupní dveře nikdy zamčené;
    - panelák a bytový dům: vstup vždy odemčený, dveře z chodby do místnosti („byt“) zamčené
      s pravděpodobností `tune_flat_locked_share`;
    - jiná a velká jiná: vstupní dveře zamčené s pravděpodobností `tune_other_locked_share`, aspoň jedny
      vstupní dveře vždy jdou vypáčit;
    - vnitřní dveře mimo byty nejsou zamčené nikdy.
17. Ovládání dveří platí podle `telo_a_utek.md` 32–40 beze změny (E u dveří, otevření 0,3 s, zabouchnutí
    s hlukem 10 m, selže, když je ve dveřích zombie, tiché zavření podržením). Platí pro vstupní i vnitřní dveře.
18. Ťuknutí E u zamčených dveří do 100 ms zalomcuje klikou: zvuk a cuknutí dveří, hluk `tune_pry_rattle_noise`.
19. Podržení E u zamčených dveří páčí. Páčení začne hned při stisku (lomcování je jeho začátek) a trvá
    `tune_pry_time`. Každou 1 s vydá hluk `tune_pry_noise_radius` se zdrojem hráč.
20. Puštění E, pohyb nebo útok páčení přeruší. Postup zůstane uložený u dveří a při dalším páčení pokračuje.
21. Po dokončení dveře prasknou (`PRIED`, otevřené) s jednorázovým hlukem `tune_pry_break_noise_radius`.
    Vypáčené dveře jde zavřít, ale už ne zamknout.
22. Postup páčení se ukazuje jen tělem a zvukem: dveře se vychylují (0 až 8°), praskání sílí. Žádný HUD.
23. Zavřené, zamčené i vypáčené zavřené dveře blokují pohyb, zrak a hluk jako zeď a navigace je bere
    jako neprůchozí (`telo_a_utek` 36).

### 3.3 Okna (0.0.5a: celá)

24. Celé okno propouští zrak oběma směry (hráč i zombie) a hluk jako otvor. Pohyb nepropouští.
    Fyzika: sklo je jen ve vrstvě 1, zeď kolem oken ve vrstvách 1, 2 a 8.
25. Okno má stav `WindowState`: v 0.0.5a jen `INTACT`. `BROKEN` (rozbití, prolézání v přízemí) je 0.0.5b,
    `BOARDED` je 0.0.7.
26. Zombie, která hráče vidí oknem a nemá k němu cestu, dojde k oknu a bouchá do něj jako do dveří
    (`telo_a_utek` 37–38: `tune_door_bang_time`, hluk po úderech se zdrojem zombie). Okno v 0.0.5a nepovolí.
27. Když je okno výš, než zombie dosáhne (spodní hrana nad 1,5 m od jejích nohou), zombie stojí pod ním,
    vrčí na hráče a po `tune_door_bang_time` přejde do SEARCH.

### 3.4 Zombie v budově

28. Interiér má vlastní navigační síť složenou přímo z obdélníků místností, chodeb a dveřních otvorů
    (bez pečení), zmenšenou o poloměr agenta 0,35 m. Napojuje se na síť ulice odkazem ve vstupních dveřích
    a mezi patry odkazem po rampě schodů.
29. Zombie v CHASE jde za hráčem dovnitř, po schodech i do dalších pater stejným sledováním cesty jako venku
    (`map_get_path`, pravidlo 93). Žádný nový stav mozku.
30. Zombie nikdy neotevírá dveře (`telo_a_utek` 25) a neprohledává úkryty (log, odmítnuto).
    Po ztrátě hráče prohledává jako venku, v interiéru jen po síti budovy.
31. Hluk z jiného patra a zpoza vnějších zdí se tlumí jako přes zeď (stropy a vnější zdi jsou ve vrstvách 2 a 8),
    vnitřní příčky jsou jen ve vrstvách 1 a 2.
32. Bouchání do dveří a do okna nese zdroj zombie, tlumí se po generacích (`telo_a_utek` 87) a nikdy nespustí
    CHASE ani nestrhne frontu (`sireni` 33).

### 3.5 Co je vidět (průhled)

33. Zvenku je budova vždy vidět celá, se střechou. Dovnitř se shora nevidí.
34. Když je hráč uvnitř (`is_inside`, bod v půdorysu), střecha a patra nad `player_floor` zmizí
    (dither přechod `tune_cutaway_fade`). Ostatní budovy se nemění.
35. `player_floor = floor_index(...)` se přepne, když nohy hráče překročí `tune_floor_switch_height`
    nad podlahou patra (při cestě dolů stejně, s hysterezí 0,3 m).
36. Zdi aktuální budovy mezi kamerou a hráčem se prořezávají ditherem (ADR 0004). Otočení kamery Q/R
    nic nerozbije (test na všech 4 úhlech).
37. `visible_rooms(player_room, open_doors) -> {room_id: FULL | PEEK | HIDDEN}`:
    - místnost, ve které hráč je: `FULL` (bez krytu);
    - místnost spojená otevřenými dveřmi: v P1 `HIDDEN`, v P2 `PEEK` (kryt s `tune_room_peek_alpha`);
    - ostatní místnosti patra: `HIDDEN` (tmavý kryt ve výšce stropu, barva `tune_room_cover_color`, tlumená
      tmavě šedomodrá, ne černá, krytí `tune_room_cover_alpha`; tvary zdí jde tušit, postavy pod krytem
      se ukazují jen podle `ViewField`, přes kryt nikdy).
38. Kryt se zvedne do `tune_cutaway_fade`, jakmile hráč vstoupí do místnosti, a vrátí se, když ji opustí
    (bez paměti, režisér 2026-12-17, otázka 2).
39. Postavy uvnitř i venku se řídí zorným polem z `smysly.md` beze změny. Postava, kterou hráč vidí, ale kterou
    zakrývá střecha nebo kryt místnosti, se ukáže jako **obrys** (`tune_silhouette_alpha`). Jedno pravidlo
    pro okno zvenku i pro pohled otevřenými dveřmi.

### 3.6 Životní cyklus a stav budovy

40. Interiér vznikne, když je hráč blíž než `tune_interior_spawn_radius` od kterýchkoli vstupních dveří,
    a zanikne dál než `tune_interior_drop_radius` (hystereze, test).
41. Současně existuje nejvýš `tune_interior_max` interiérů. Při přebytku zaniká nejvzdálenější, ve kterém
    není hráč ani žádná bdělá zombie.
42. Stavba interiéru je rozložená do snímků, nejvýš `tune_interior_build_budget_ms` za snímek. Interiér je
    hotový dřív, než hráč dojde ke dveřím (při 25 m a sprintu je to ~3,5 s).
43. Při vzniku se budova ze sloučené sítě dlaždice skryje a nahradí ji skořepina se stejným půdorysem,
    barvou a výškou (stejná extruze jako město), s otvory dveří a oken. Kolize budovy v dlaždici se vypne
    a zapne kolize skořepiny. Při zániku naopak.
44. Interiér nezanikne, dokud je v něm hráč nebo bdělá zombie (uzel). Zombie uvnitř zanikajícího interiéru
    řeší až 0.0.5b (uspání a návrat).
45. Budova ve skupině `safe_home` (domov hráče) nezaniká nikdy a do `tune_interior_max` se nepočítá.
46. Změny proti seedu (stav dveří, postup páčení) drží `BuildingDiff` mimo interiér. Po zániku a novém
    vzniku je stav dveří stejný (test „zahodit, vytvořit, stejný stav“). Ostatní položky (okna, loot,
    barikády) přidají další milníky.

### 3.7 Signály

47. `Events.player_room_changed(player, building_id, floor, room_id)`, `Events.door_state_changed(building_id,
    door_id, state, actor)`, `Events.interior_spawned(building_id)`, `Events.interior_dropped(building_id)`.
    Stávající `player_entered_building` / `player_left_building` zůstávají. Signály nesou hráče (co-op).

## 4. Laditelná čísla

Na uzlu `Interiors` (skupina `tunable`), dveře na `Door`.

| Název | Výchozí | Jednotka | Rozmezí | Co se stane, když zvětším |
|---|---|---|---|---|
| `tune_interior_spawn_radius` | 25 | m | 15–40 | Interiér vzniká dřív, víc interiérů najednou, vyšší cena. |
| `tune_interior_drop_radius` | 40 | m | 30–60 | Interiéry žijí déle, méně přestaveb, víc paměti. |
| `tune_interior_max` | 8 | ks | 4–12 | Víc budov kolem hráče je průchozích, vyšší cena snímku. |
| `tune_interior_build_budget_ms` | 2.0 | ms/snímek | 1–4 | Interiér je hotový rychleji, ale hrozí zaškobrtnutí snímku. |
| `tune_max_rects` | 3 | ks | 1–5 | Členité půdorysy mají méně plné hmoty, víc dílů a dveří. |
| `tune_min_room_side` | 2.4 | m | 2.0–3.5 | Méně a větší místností, víc prostoru na boj. |
| `tune_room_target_area` | 16 | m² | 10–30 | Méně místností, budova je přehlednější a méně napínavá. |
| `tune_single_room_area` | 30 | m² | 15–50 | Víc malých staveb je jedna místnost (rychlá zastávka). |
| `tune_corridor_area` | 80 | m² | 50–150 | Chodba až ve větších budovách, víc průchozích pokojů. |
| `tune_corridor_width` | 1.8 | m | 1.2–2.4 | Širší chodba, jde zombii obejít; užší je past i místo na kosení. |
| `tune_hall_area` | 300 | m² | 150–600 | Méně hal, víc velkých budov rozdělených na pokoje. |
| `tune_extra_door_chance` | 0.3 | – | 0–0.7 | Víc smyček v budově, snazší útěk, méně slepých pokojů. |
| `tune_stair_length` | 6.0 | m | 4.5–8 | Mírnější schody, delší útěk nahoru, víc místa v půdorysu. |
| `tune_floor_switch_height` | 1.5 | m | 1.0–2.5 | Patro se přepne později (déle vidí spodní patro). |
| `tune_window_spacing` | 3.0 | m | 2–5 | Méně oken, budova je bezpečnější a méně vidí ven. |
| `tune_window_sill` | 0.9 | m | 0.6–1.2 | Vyšší parapet, menší výhled (zrak hráče je ve výšce očí). |
| `tune_window_height` | 1.2 | m | 0.8–1.6 | Větší okno, víc vidí hráč i zombie. |
| `tune_door_closed_share` | 0.5 | – | 0–1 | Víc zavřených dveří, víc pomalých průchodů a nejistoty. |
| `tune_flat_locked_share` | 0.7 | – | 0.4–0.9 | Víc zamčených bytů, víc páčení a hluku. |
| `tune_other_locked_share` | 0.5 | – | 0–0.8 | Víc ostatních budov jen přes páčení. |
| `tune_pry_time` (Door) | 4.0 | s | 2–8 | Páčení je delší a hlučnější volba. |
| `tune_pry_noise_radius` (Door) | 15 | m | 8–25 | Páčení přiláká zombie z větší dálky. |
| `tune_pry_break_noise_radius` (Door) | 22 | m | 12–35 | Prasknutí přiláká víc zombie. |
| `tune_pry_rattle_noise` (Door) | 3 | m | 0–6 | Zkouška kliky je riskantnější. |
| `tune_cutaway_fade` | 0.25 | s | 0–0.5 | Měkčí přechod, ale pomalejší čtení místnosti; 0 = okamžitě. |
| `tune_room_cover_alpha` | 0.75 | – | 0.5–0.95 | Tmavší skryté místnosti, víc nejistoty, horší orientace. |
| `tune_room_cover_color` | (0.16, 0.18, 0.22) | barva | – | Tlumená tmavě šedomodrá, ne černá (režisér 2026-12-17). |
| `tune_room_peek_alpha` | 0.4 | – | 0.2–0.75 | V P2 méně vidět do sousední místnosti (0.75 = jako P1). |
| `tune_silhouette_alpha` | 0.6 | – | 0.3–1.0 | Obrys za střechou a krytem je výraznější. |

Fyzika a navigace (`agent_radius` 0,35, vrstvy) se neladí, jsou z města.

## 5. Mimo rozsah

- Nábytek, hustota pokojů, typy místností (0.0.5b). Pole `Room.type` je zatím `GENERIC`.
- Rozbití okna, prolézání v přízemí, uspání a návrat zombie se zanikajícím interiérem (0.0.5b).
- Typové dispozice paneláku a rodinných domů (C3, C4, vertical slice).
- Loot a kontejnery (0.0.6), výdrž dveří, vyražení, barikády a zatloukání oken (0.0.7), světlo v okně
  a `concealment` (0.0.8), spící zombie v interiérech (háček `interior` v `sireni.md`, 0.0.9a).
- Sklepy, střechy jako místo, výtahy, balkony, žebříky, skok z okna, zamykání dveří hráčem.
- Stavění a úpravy budov (GDD „Co NEDĚLÁME“: žádné stavění od základů). Multiplayer jen jako determinismus
  a signály s hráčem (GDD: žádný multiplayer v pilotu).
- Nová grafika: vše jsou kvádry a barevné plochy z palety (pravidlo „nejdřív zábava“).

**Háčky pro další milníky (jen rozhraní, žádná logika):**

| Milník | Háček |
|---|---|
| 0.0.5b vybavení | `Room` (rect, floor, doors, windows, `type`), `WindowState.BROKEN`, `BuildingDiff` rozšiřitelný o okna a nábytek. |
| 0.0.6 loot | `Room.loot_anchors` (prázdné pole), `Room.behind_lock` (byt za zamčenými dveřmi = bohatší loot), stabilní id (14). |
| 0.0.7 barikády | `Door.durability` (zatím nekonečno), `Door.barricade` a `WindowState.BOARDED`, signál `door_state_changed` s `actor`. |
| 0.0.9a šíření | Vstupní dveře jako značky ve skupině `zombie_spawn` s meta `building_id` a `interior`; `building_of(pos)` pro `keep_out`; domov nezaniká (45). |

## 6. Jak poznáme, že je to zábavné

### 6.1 Playtest (5 pokusů, testovací ulice a výřez města, F2 poznámky, záznam pokusů)

| # | Kritérium | Měří se |
|---|---|---|
| Z1 | Hráč se aspoň jednou za 5 pokusů schová v budově za zavřenými dveřmi a zombie odejde (CHASE → bouchání → SEARCH → ztráta). | `door_state_changed` + přechody mozku |
| Z2 | Hráč aspoň jednou odejde z výhledu okna do 3 s potom, co zahlédne zombie venku (okno je rozhodnutí). | `view_enter` přes okno + `player_room_changed` / poloha |
| Z3 | Páčení je volba: aspoň jednou páčení přeruší, nebo zamčené dveře nechá být, když je zombie blízko. | `pry_start`, `pry_abort`, vzdálenost nejbližší zombie |
| Z4 | Hráč se neztratí: od pokynu „ven“ najde vstupní dveře do 15 s v aspoň 9 z 10 případů a nikde nestojí zaklíněný o zeď déle než 2 s. | F2 poznámka + čas, záznam kolizí |

A/B naslepo (princip 25): P1 a P2 se liší jen pravidlem 37 (sousední místnost otevřenými dveřmi `HIDDEN`
proti `PEEK`). Klíč v `docs/playtests/ab_klic.md`, pořadí losuje producent. Ponechá se P2, jen když ho hráč
pozná a označí jako lepší; jinak P1 (jednodušší, přísnější podle GDD).

### 6.2 Boti (`bot_scenarios.json`, po 20 semínkách)

| Scénář | Situace | Cíl |
|---|---|---|
| I1 Do patra | Bot vběhne do dvoupatrové budovy a vyjde nahoru, rychlá zombie v CHASE 6 m za ním. | Zombie dojde do patra 20/20, nikde nestojí > 2 s. |
| I2 Zavřít | Bot vběhne a zabouchne vstupní dveře, pak stojí mimo okna. | Nechycen 20/20, zombie bouchá a přejde do SEARCH 20/20, průchod zavřenými dveřmi 0×. |
| I3 Okno, dveře otevřené | Bot stojí u okna v přízemí, zombie venku ho uvidí. | Zombie najde cestu dveřmi a chytí ho ≥ 18/20 (okno neochrání). |
| I3z Okno, dveře zavřené | Totéž se zavřenými dveřmi. | Zombie bouchá do okna 20/20, dovnitř 0×. |
| I4 / I4o Páčení | Bot páčí zamčené dveře, zombie (WANDER) v doslechu: I4 7 m za rohem domu (zeď tlumí), I4o 12 m na volném prostranství. | Zombie u dveří do 6 s po prasknutí (okno = `tune_pry_time` + 6 s) v ≥ 10/20 (páčení je sázka; log 2026-12-17). |
| I5 Průchod | Bot běží 300 m po ulici výřezu kolem budov, 30 zombie v okolí. | Viz kap. 7.2 (výkon), interiérů ≤ `tune_interior_max`, 0 zombie propadlých nebo zaseklých v hmotě. |

### 6.3 Testy čisté logiky

Rozklad půdorysu (pravidla 2–6), souvislost a dveře (7–10, všechny budovy 3 seedů), `door_state`
(determinismus, matice 16), postup páčení (19–21), `floor_index` s hysterezí, `visible_parts`,
`visible_rooms`, `is_inside`, hystereze cyklu (40–41), výběr zanikajícího interiéru (41, 44, 45),
skládání navigační sítě (souvislost přes dveře), `BuildingDiff` (46).

### 6.4 Co zkusit (F8, `co_zkusit.md`, očekávání předem)

1. Vběhni do domu a zabouchni. *Čekám: zombie bouchá 6 s, pak čmuchá kolem a odejde.*
2. Stůj u okna, když jde zombie kolem. *Čekám: uvidí tě, obejde dům ke dveřím, nebo bouchá do okna.*
3. Vyběhni do patra se zombií v patách. *Čekám: dupe po schodech za tebou, nahoře je těsno.*
4. Páči zamčený byt v paneláku. *Čekám: do 4 s přijde aspoň jedna zombie, když nějaká je do 15 m.*
5. Otevři dveře do tmavé místnosti. *Čekám: chvilka nejistoty, kryt zmizí, až vejdeš.*
6. Otáčej kamerou Q/R uvnitř. *Čekám: pořád vidím sebe i místnost.*

## 7. Kompromisy a nejlevnější test

### 7.1 Co to stojí

- **Vývoj:** nejplnější milník pilotu, odhad 6 dní (kap. 8), na limit týdne zbývá malá rezerva. Proto je
  připravené pořadí řezu.
- **Hráč:** jedna nová akce (páčení podržením E na zamčených dveřích), jinak stávající E u dveří.
  Nové čtení: kryt místnosti a obrys. Žádný HUD.
- **Vazby:** město (sloučená síť, kolize, `door_slots`, navigace), smysly (vrstvy 2 a 8, `ViewField`), zombie
  (sledování cesty, bouchání), šíření (spawn u dveří, domov), budoucí 0.0.5b, 0.0.6, 0.0.7.
- **Emoce, kterou to kupuje:** bezpečí a znalost (lidské hodnoty), úleva a napětí. Bez zombie v budově by
  každý dům byl tři milníky dokonale bezpečný (`plan-vyvoje`), bez oken by úkryt byl slepý a fronta v 0.0.9a
  neviditelná.

### 7.2 Výkon (rozpočet)

| Položka | Cíl (vývojové PC, RTX 4070 SUPER) |
|---|---|
| Stavba interiéru | ≤ `tune_interior_build_budget_ms` 2 ms za snímek, hotovo do 1 s od vzniku |
| AI 30 zombie včetně cest přes interiéry | ≤ 2 ms za snímek |
| Celý snímek při I5 | průměr ≥ 120 FPS, 1 % low ≥ 120 FPS, žádný snímek nad 16,6 ms způsobený vznikem nebo zánikem interiéru |
| Paměť | + nejvýš 100 MB proti G3 (801 MB) při 8 interiérech |
| Volání vykreslení | interiér ≤ 6 (zdi patra sloučené, kryty jen na patře hráče, skořepina, okna) |

Integrovaná grafika a G4 jsou 0.0.5b. Měří se výhradně se zámkem `godot_exclusive.lock`.

### 7.3 Technická rozhodnutí (zapsat do logu při stavbě)

1. **Navigace složená z obdélníků, ne pečená** (plán revize 2026-12-16): deterministická, rychlá, bez
   pečení za běhu. Polygony místností a dveřních pásů sdílejí vrcholy. Zkouší se první den. Když
   napojení selže, záloha je asynchronní pečení jen skořepiny (`bake_from_source_geometry_data_async`).
2. **Schody** jsou fyzická rampa (kolize) a `NavigationLink3D` mezi patry. Navigační síť patra se skládá
   jednou a instancuje s posunem Y.
3. **Skrytí budovy ve sloučené síti dlaždice:** id budovy v UV2 a v shaderu pole skrytých id (velikost
   `tune_interior_max` + domov). Záloha: přestavba sítě dlaždice bez budovy.
4. **Kolize dlaždice:** jeden `CollisionShape3D` na budovu (místo jedné na dlaždici), aby šel vypnout. Změna
   v kódu města, otestovat proti G3.
5. **Skořepina** používá stejnou funkci extruze jako město (žádná vizuální změna kromě otvorů).
6. **Dveře:** stávající `Door` z `telo_a_utek` (32–40). Stav dveří je jen v `BuildingDiff` a ze seedu, uzel
   ho čte při vzniku.
7. **Vrstvy:** vnější zdi a stropy 1 + 2 + 8, vnitřní příčky 1 + 2, sklo jen 1, zavřené dveře 1 + 2
   (+ 8 u vstupních).
8. **Obrys** je druhý průchod materiálu bez hloubkového testu, zapnutý jen u postav, které `ViewField`
   vidí a které zakrývá střecha nebo kryt.

### 7.4 Nejlevnější test

První den bez města: testovací ulice z 0.0.3e se 3 kvádrovými budovami (dům 1 patro, dům 2 patra,
malý bytový se 3 patry), plán z pravidel 1–13, navigace z obdélníků, `Door` a jedna rychlá zombie.
Otázka: **jde zombie za hráčem dveřmi a po schodech a je zavření dveří úleva?** Boti I1 a I2 + 5 minut hraní.
Když tohle nefunguje, nic dalšího nemá smysl stavět.

## 8. Kroky stavby (max 1 týden)

Předpoklad: větev `exp/interiery` má z 0.0.3e `Door` (část 2) a z 0.0.4b město. Dnes `Door` neexistuje
v žádné větvi. Když nebude hotový ani na začátku stavby, postaví ho krok 0 přesně podle `telo_a_utek` 32–40
(+0,5 dne) a předá ho zpět 0.0.3e. Do sloučení města se staví na testovací ulici.

| # | Krok | Odhad | Hotovo, když |
|---|---|---|---|
| 1 | Plán budovy (3.1) a `door_state` (15–16), čistá logika a testy na všech budovách 3 seedů. | 1 den | 8, 10 a determinismus zelené |
| 2 | Stavba geometrie a navigace z plánu na testovací ulici, zombie do patra (28–29), I1, I2. Nejlevnější test (7.4). | 1,5 dne | I1, I2 splněné |
| 3 | Průhled: `floor_index`, `visible_parts`, `visible_rooms`, kryty, dither, obrys (33–39). | 1 den | testy + Q/R na 4 úhlech |
| 4 | Okna a bouchání do okna (24–27), páčení (18–22), `BuildingDiff` (46), I3, I3z, I4. | 1 den | boti splnění |
| 5 | Město: životní cyklus (40–45), skrytí v dlaždici, kolize po budovách, domov, výkon I5. | 1 den | kap. 7.2 |
| 6 | QA, A/B P1/P2, `co_zkusit.md`, hraní režiséra, `/verdikt`. | 0,5 dne | verdikt |

**Pořadí řezu, když se nestíhá** (podle `plan-vyvoje.md`, doplněné): (a) dither přechod → okamžité skrytí
(`tune_cutaway_fade` 0); (b) schody jen z přízemí do 1. patra (vyšší patra jsou nepřístupná, jejich okna
zůstanou); (c) vypáčení do 0.0.5b (pak jsou všechny vstupní dveře odemčené, aby platilo „do každé budovy
jde vstoupit“); (d) varianta P2 a A/B (zůstane P1). Nikdy se neřeže zombie v budově, dveře, okna pro zrak
ani domov: na nich stojí 0.0.9a.

## 9. Rizika

| Riziko | Dopad | Opatření |
|---|---|---|
| Napojení složené navigace na síť ulice a mezi patry | zombie nejde dovnitř, celý smysl milníku | krok 2 první, záloha pečení (7.3.1), bot I1 |
| Synchronizace navigační mapy při přidání regionu trhne snímkem | zaškobrtnutí u každého vzniku | asynchronní iterace mapy, měřit v kroku 2 |
| Zombie se zasekávají ve dveřích 1,0 m a na rampě | komika místo strachu | separace a pravidlo 93 beze změny, bot I1 „nestojí > 2 s“, záznam |
| Nepravoúhlé půdorysy dají hodně plné hmoty | divné tmavé plochy uvnitř | `tune_max_rects`, report podílu plné hmoty na 3 seedech |
| Okna se objeví až s interiérem (25 m), zvenku „naskočí“ | rušivé v greyboxu | přijato pro greybox; v 0.0.5b nebo s grafikou okna i ve sloučené síti |
| Kolize po budovách zhorší fyziku proti G3 (4,8–7,0 ms) | nižší FPS | změřit v kroku 5, záloha: přestavba kolize dlaždice jen pro aktivní budovu |
| Kryt místnosti zhorší orientaci | hráč se ztratí (Z4) | `tune_room_cover_alpha`, A/B P1/P2, otázka 2 |
| Bouchání do okna řetězí hordu | horda roste sama | zdroj zombie, tlumení po generacích (32) |
| `Door` z 0.0.3e ještě nehotové | prodloužení o 0,5 dne | krok 0 podle stejné specifikace |

**Dotazník chování zombie v budově:**

| Otázka | Odpověď |
|---|---|
| Co zná | Hráče jen zrakem (zdi a zavřené dveře blokují, okna a otevřené dveře ne) a sluchem (zdi a stropy tlumí). |
| Co dělá | CHASE po síti budovy dveřmi a po schodech; bez cesty bouchá do dveří nebo okna. |
| Kdy se vzdá | Po bouchání (`tune_door_bang_time`) přejde do SEARCH a pak bloudí jako venku. |
| Jak je to vidět | Údery, otřesy dveří a okna; v krytu nebo pod střechou obrys, když ji hráč vidí. |
| Jak to zjistí hráč | Slyší bouchání a tlumené kroky ze schodů nebo zpoza zdi, vidí ji oknem. |
| Co mu hrozí | Chodba a schody nedovolí uhnout bokem, pokoj s jedněmi dveřmi je past. |

**Efekty a očekávání:**

| Událost | Hráč vidí | Hráč slyší | Hráč čeká |
|---|---|---|---|
| Vstup do budovy | střecha a vyšší patra se rozplynou, odkryje se místnost | ulice ztichne přes zdi | venku mě vidí jen okny a dveřmi |
| Vstup do místnosti | kryt zmizí | – | co tu je |
| Ťuk E u zamčených dveří | cuknutí dveří | lomcování klikou | zamčeno, páčit? |
| Páčení | dveře se vychylují | praskání sílí | za 4 s budu uvnitř, ale někdo to slyší |
| Prasknutí | dveře se rozletí | hlasitý praskot | přijdou |
| Zombie u okna | zombie (nebo obrys) za oknem, otřesy | údery do skla | odejít od okna, přijdou další |
| Zombie na schodech | obrys, když ji vidím | tlumené dupání | jde za mnou nahoru |

**Reakční doby:** zombie reaguje na hráče v okně se stejnou reakční dobou jako venku (`smysly.md`), kryt se
zvedne do 0,25 s, ťuk E má odezvu do 100 ms.

## 10. Otázky pro režiséra (rozhodnuto 2026-12-17)

1. **Okno je oboustranné.** Zombie, která tě vidí oknem a nemůže k tobě, buší do okna. **Rozhodnuto: ano, buší.**
2. **Paměť místností.** **Rozhodnuto: prošlá místnost se po odchodu znovu zakryje** (každý roh nejistý).
3. **Tma skrytých místností.** **Rozhodnuto: tmavé tak, aby se v nich špatně četlo, ale ne černé** („to je moc
   intenzivní barva na takovou hru“). Kryt má tlumenou tmavou barvu `tune_room_cover_color` (tmavě šedomodrá,
   ne #000), výchozí `tune_room_cover_alpha` 0,75, tvary zdí jde tušit. Postavy v zakryté místnosti se přes kryt
   nikdy neukážou, jejich viditelnost je jen z `ViewField`.

## 11. Soulad s knihami

| Princip / plán z knih | Jak to specifikace dělá |
|---|---|
| 1 Emoce, ne funkce | Kap. 2 začíná zážitkem (bezpečí, znalost; úleva, napětí). |
| 2 Očekávání je polovina strachu | Kryt místností (37–38), zvuk zpoza zdí a stropů (31), okno oběma směry (24). |
| 4 Odezva do 100 ms | Ťuk E u zamčených dveří hned lomcuje (18). |
| 5 Žádné skryté módy | Ťuk a držení E: páčení začne hned při stisku, význam se upřesní puštěním (19). |
| 8 Osud každého vstupu | Páčení: puštění, pohyb i útok ho přeruší, postup zůstane (20). |
| 9 Strukturovaná nepředvídatelnost | Dispozice, zámky a otevřené dveře ze seedu v mezích matice (1, 15–16). |
| 10 Podvádění ve prospěch očekávání | Zabouchnutí selže jen se zombie ve dveřích (`telo_a_utek` 35), interiér je hotový před příchodem (42). |
| 12 Nejjednodušší technika | Žádný nový stav mozku, CHASE a SEARCH jako venku (29–30). |
| 13 Čitelné změny chování | Bouchání do okna a dveří, obrys (26, 39), dotazník chování v kap. 9. |
| 14 Signály | Nové signály v `Events` až po změně stavu, nesou hráče (47). |
| 15 Handler hluku nevysílá hluk | Bouchání nese zdroj zombie, tlumí se (32). |
| 16 Střídej intenzitu | Zavřený pokoj je oddech, páčení a okno ho volitelně ruší. |
| 17 Příběh ze systémů | „Bouchala dole, já byl nahoře“ vzniká z dveří, schodů a zvuku. |
| 19 a 20 Jádro, otázka na kousek | Nejlevnější test 7.4 ověřuje úkryt dřív než průhled a město. |
| 22 Očekávání předem | `co_zkusit.md` s očekáváním (6.4). |
| 24 Kontrola jen zvolenou akcí | Páčení je zvolené, má známou délku a jde kdykoli přerušit; nic nebere kontrolu. |
| 25 A/B naslepo | P1/P2 jen u pravidla 37, ponechá se, jen když ho hráč pozná. |
| `plan-z-knih`: hystereze stavů budovy | Hystereze vzniku a zániku (40) a stav dveří v `BuildingDiff` (46). |
| `plan-z-knih`: dveře jako `NavigationLink3D` s cenou | Vstupní dveře a schody jako odkazy (28); vnitřní dveře jako pásy sítě. |
| `plan-z-knih`: navmesh na budovu | **Odchylka:** síť se skládá z obdélníků, nepeče se. Důvod: rychlost a determinismus (co-op), revize 2026-12-16; záloha je pečení (7.3.1). |
| `plan-z-knih`: zombie neprohledává úkryty (odmítnuto) | Dodrženo (30). |
| `plan-z-knih`: `concealment` 0–1 až 0.0.8 | Dodrženo; úkryt v 0.0.5a dělají zdi, zavřené dveře a kryt místností. |
| `plan-z-knih`: Rizika, efekty, dotazník, reakční doby, rozpočet AI | Kap. 9 a 7.2. |
| `plan-z-knih`: rozpor 2 (hluk zombií neřetězí hordu) | Pravidlo 32. |
| Millington kap. 10: graf smyslů s místnostmi (`smysly.md` mimo rozsah „až s interiéry“) | **Odchylka:** graf místností se pro smysly nestaví, zrak a sluch dál jdou paprskem na vrstvy (31, 39). Důvod: nejjednodušší technika, která projev unese (princip 12); graf se zváží, až hraní ukáže, že tlumení přes zdi nestačí. |
