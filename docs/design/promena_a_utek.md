# Proměna a útěk (milník 0.0.3c)

Kontrola: pilíře a ADR: **bez konfliktu** (podporuje pilíř 2: strach z hluku, útěk, skrývání; v malém i pilíř 1). Greybox, žádný nový model, „Co NEDĚLÁME“ se nedotýká. Milník 0.0.3c je schválený (`log.md`, 2026-12-16).

**KONFLIKT (drobný, s `infikovany.md`):** sekce 5 `infikovany.md` vylučuje víc zombií (hordy, koordinace patří do 0.0.9). Žeroucí kousač je druhá zombie na aréně, i když jen na čas a v jedné scénce. Varianty:
- **A) Doporučená: úzká výjimka.** Kousač je druhá instance existující zombie (`zombie.tscn`) s novým stavem `FEEDING`. Neoznamuje nic jiným zombiím, po krmení odejde a zmizí. Druhou zombií na aréně zůstane jen tehdy, když ho hráč při krmení vyruší (vlastní chyba, hráč to cítí jako trest za hluk).
- **B) Kousač zůstane scénka bez smyslů** (jako dosavadní P1: přiběhne, kousne, stojí, zmizí). Žádná druhá zombie, ale také žádné „proplížení kolem žeroucí zombie“, tedy jedna taktika méně.

Úpravy podle režiséra (2026-12-16): proměna je **rychlá, ~15 s od kousnutí** (World War Z jen jako vzor tempa, nic se nekopíruje), spouští ji **kousnutí** a „zombie ale má chvíli jíst toho nebožtíka, než se ten probudí“.

## 1. Záměr

„Proměna a útok“ = milník 0.0.3c: na aréně z 0.0.3 zombie kousne neutrálního souseda, **chvíli ho žere**, soused se za ~15 s od kousnutí promění v zombii a hráč musí utéct nebo se skrýt. Režisér: „Přeměna má být podobná jako je ve World War Z, tedy rychlá asi během 15 sec od kousnutí.“ a „Zombie ale má chvíli jíst toho nebožtíka, než se ten probudí.“ Testuje otázku pilotu: **Je zábavné utíkat před rychlou zombií a vidět souseda, jak se promění?**

## 2. Cíl pro hráče

- Hráč uvidí, jak zombie souseda kousne, srazí a začne žrát. **Od té chvíle ví**, že za ~15 s vstane druhá zombie. Napětí vzniká z odpočtu, ne ze zaskočení.
- Hráč se rozhoduje: dívat se zblízka (riskovat), proplížit se kolem žeroucí zombie, nebo hned zmizet. Kdo se dívá, vidí proměnu, ale má kratší náskok.
- Žeroucí zombie je **rozptýlená**: ticho a odstup ji nechají jíst, hluk nebo příliš velká blízkost ji okamžitě vyruší. Hluk a ticho z 0.0.2 a 0.0.3 tak dostávají novou taktickou roli.
- Po vstání souseda je to honička z 0.0.3: hluk, ticho, příčka s průchodem, místnost s otvorem. Chycení je chyba hráče, ne náhoda.

## 3. Pravidla

### Postavy a barvy

Soused je kapsle neutrální světle modré barvy (jiná než hráč a zombie). **Kousač** je druhá instance existující zombie (`zombie.tscn`, uzel `Biter`), tedy stejný model a stejný mozek (`zombie_brain.gd`), jen s novým stavem `FEEDING` a se „skriptovaným“ režimem (AI vypnutá) při příchodu a odchodu. Soused (kapsle) se jinak jen překlápí, třese a mění barvu. Žádný nový model, žádná nová grafika.

### Kousnutí a příchod kousače

1. Na startu scény stojí jeden soused na pozici `t_soused` z `docs/levels/zombie_arena.json` ([-9, -9]) ve stavu `HEALTHY`. Uzel `Zombie` (zombie z proměny) i uzel `Biter` jsou na startu **neaktivní**: skryté, bez fyziky a smyslů, mimo skupinu `zombie`.
2. `HEALTHY`: soused stojí a když je hráč blíž než `tune_face_player_radius`, pomalu se k němu otáčí. Nechodí, nemluví, nic nedělá. Hráč ho nemůže zranit ani s ním interagovat.
3. Kousnutí se spustí, když platí jedno z: (a) hráč je blíž než `tune_trigger_radius`, mezi hráčem a sousedem není zeď (paprsek ve vrstvě zdí) **a** soused je v záběru kamery s rezervou 8 % od okraje obrazu (BUG-7), (b) od startu pokusu uplynulo `tune_start_delay` s (pojistka, aby test nečekal donekonečna).
4. Spuštěním se na pevném místě [-14, -14] (severozápadní roh severní zóny, ~7 m od souseda; souřadnici zapíše `/level` do plánu) objeví `Biter` ve **skriptovaném režimu** (nevidí, neslyší, hráče ignoruje a nenarazí do něj) a rychlostí `tune_biter_speed` běží po navigaci k sousedovi.
5. Když `Biter` dorazí (≤ 1 m od souseda), soused přejde do `BITTEN` (okamžik kousnutí = čas 0 pro odpočet) a `Biter` přejde do `FEEDING` (vypne se skriptovaný režim, zapnou se smysly se zmenšenými hodnotami, pravidlo 12).
6. Kousnutí se nikdy neděje „mimo obraz“ bez šance ho vidět: v případě (a) je mezi hráčem a sousedem volný výhled a soused je v záběru kamery, v případě (b) ho hráč může minout (do měření se zapíše „neviděl“).

### Proměna souseda (~15 s) a krmení

7. Celý průběh od kousnutí do zombie, která se pohne, je součet pěti fází (výchozí 1,5 + 7,5 + 2,5 + 2,5 + 1,0 = **15,0 s**), každá je `tune_*`:
   - `BITTEN` (šok a pád, `tune_shock_time`): soused ztuhne, červeně zablýskne (0,15 s), kapsle se prohne a **spadne vodorovně na zem** („nebožtík“). `Biter` se nakloní nad něj.
   - `DOWN` (krmení, `tune_feed_time`): soused leží skoro nehybně (jen drobné trhnutí v rytmu krmení), barva žlutá. **Krmení čte hráč z kapsle `Biter`:** nakloněná dopředu přes souseda (~50°), rytmicky se zvedá a sklání (cca 2,5× za sekundu, výchylka ~0,25 m), nehybně stojí na místě a hlavou k oběti.
   - `CONVULSING` (křeče, `tune_convulsion_time`): leží na zemi a prudce se třese (frekvence `tune_convulsion_rate`, výchylka `tune_convulsion_amplitude`), barva plynule do zelenošedé. Je to „probouzení“: čitelné z kamery shora do ~2 s, `Biter` dál žere.
   - `COLLAPSED` (ztuhnutí, `tune_collapse_time`, nejméně 2,0 s): třesení se zastaví, kapsle leží, barva pulzuje tmavě. Poslední, nezaměnitelné varování („teď to přijde“).
   - Vstání (`tune_rise_time`): viz pravidlo 9.
8. Fáze jdou za sebou (`BITTEN` → `DOWN` → `CONVULSING` → `COLLAPSED` → `TURNED`), žádná se nepřeskakuje ani nezkracuje zvenčí. Časovač proměny **nezávisí na kousači**: i když kousače hráč vyruší nebo ho odlákáš, soused se promění ve stejném čase. V okamžiku `TURNED` kapsle bíle zablýskne, soused zmizí a **aktivuje se zombie** (uzel `Zombie`) na jeho místě.

### Zombie po proměně

9. Aktivovaná zombie stojí `tune_rise_time` s (rychle vstává, nehýbe se, nevidí), pak je **hned v plné rychlosti**: je-li hráč blíž než `tune_turn_aware_radius` a mezi ním a zombií není zeď, zombie přejde rovnou do `CHASE` s `burst` (`tune_burst_speed`, 6,0 m/s, 3 s) bez `tune_notice_time`. Je-li hráč v poloměru, ale za zdí, zombie přejde do `INVESTIGATE` na jeho pozici (tuší ho, nevidí; úkryt je férový). Je-li hráč dál, začne ve `WANDER` na místě proměny. Dál platí všechna pravidla a `tune_*` z 0.0.3. Uzel se jmenuje `Zombie`, takže platí preset z F1.
10. Po proměně zombie slyší hluk a vidí hráče jen podle pravidel 0.0.3. Žádná zvláštní „všudypřítomnost“.
11. Soused, kousač ani zombie nezabíjejí hráče: chycení = existující `ATTACK` (znehybnění 2 s, čítač chycení, `Events.player_grabbed`), beze změny. Chycení **kteroukoli** zombií po kousnutí se počítá jako `CAUGHT` (viz pravidlo 17).

### Chování kousače (`Biter`)

12. `FEEDING`: zombie stojí u souseda a nehýbe se. Je rozptýlená, takže má zmenšené smysly: dosah zraku je `tune_feed_sight_factor` × běžný dosah (po vynásobení plížením ×0,5 ještě menší) a poloměr každého slyšeného hluku se násobí `tune_feed_hearing_factor`. Zeď tlumí jako vždy (`tune_wall_muffle`).
13. `FEEDING` → vyrušení, když platí jedno z: (a) hráč je blíž než `tune_feed_disturb_distance` (bez ohledu na zeď i plížení, „přišel jí na talíř“), (b) uvidí hráče (kužel ze zmenšeného dosahu a `tune_notice_time` jako v 0.0.3), (c) uslyší hluk (se zmenšeným poloměrem). Po vyrušení je to **normální zombie z 0.0.3**: při (a) a (b) `CHASE` s `burst`, při (c) `INVESTIGATE` na pozici hluku. Už se ke krmení nevrací a zůstane na aréně do resetu.
14. Nevyrušený kousač **po vstání souseda odejde**: v okamžiku `TURNED` přejde do skriptovaného režimu (smysly vypnuté, hráče ignoruje), rychlostí `tune_biter_speed` doběhne na místo, kde se objevil, a tam zmizí (deaktivuje se). Na aréně zůstane jen zombie z proměny.
15. Plížení kolem žeroucí zombie je záměrná taktika: výchozí hodnoty dovolí projít v plížení (hluk 2 m) ze strany a zezadu ve vzdálenosti ≥ `tune_feed_disturb_distance` (2,5 m); zepředu, v kuželu zraku, vyruší plížícího se hráče zrak už do 2,8 m (14 m × 0,5 × 0,4, pravidlo 12). Ladí se po playtestu přes `tune_feed_sight_factor`. Výchozí hodnoty nechají ji vyrušit chůzí (8 m × 0,4 = 3,2 m) i sprintem (18 m × 0,4 = 7,2 m) z blízka. Kdo běží kolem, probudí ji.

### Pokus (opakování pro playtest)

16. Jedno spuštění scény = série **pokusů**. Pokus začíná startem scény nebo resetem a končí jedním z výsledků:
    - `CAUGHT`: **kterákoli** zombie (kousač po vyrušení, nebo zombie z proměny) chytila hráče po kousnutí,
    - `ESCAPED`: aspoň jedna zombie byla v `CHASE` a pak se všechny aktivní zombie vrátily do `WANDER` (stopa zlomena),
    - `UNNOTICED`: od proměny uplynulo `tune_unnoticed_timeout` s a žádná zombie nebyla ani jednou v `CHASE`.
17. Reset pokusu (klávesa `scenario_restart`, F4, jen debug build, přidat do `InputActions.ACTIONS`; funguje kdykoli, i uprostřed pokusu) vrátí souseda do `HEALTHY` na `t_soused`, deaktivuje `Zombie` i `Biter`, hráče přesune na start [8, 12], doplní mu staminu a ukončí případné chycení. Pokus ukončený resetem uprostřed se do statistiky nepočítá. *(Doplněno 2026-12-16: po výběru scénáře přes F6 vrací F4 do zvoleného scénáře; scénář 1 je tento běžný start. Viz log rozhodnutí.)*
18. Hra pokus **nerestartuje sama**. Po výsledku zůstane scéna běžet a F3 ukáže výsledek, dokud hráč neresetuje.

### Měření (pro verdikt)

19. Za každý pokus se zapíše: výsledek, vzdálenost hráče od souseda v okamžiku kousnutí, na začátku `COLLAPSED` a v okamžiku proměny, zda hráč **viděl kousnutí** (vzdálenost ≤ `tune_watch_radius`, bez zdi mezi nimi a soused v záběru kamery), zda **sledoval proměnu** (totéž v okamžiku `TURNED`), zda se během `DOWN` a `CONVULSING` vzdálil o ≥ 3 m (= „utíkal předem“), **zda vyrušil kousače** (a čím: blízkost / zrak / hluk), **zda se proplížil** (během krmení byl blíž než `tune_sneak_past_distance` a kousače nevyrušil) a čas od proměny do prvního chycení / ztráty stopy.
20. F3 ukazuje: stav souseda (text nad ním, barva podle stavu), **odpočet od kousnutí** (uplynulý čas / celkem, např. „7,3 / 15,0 s“, název fáze a čas do konce fáze), stav `Biter` (text `FEEDING` nebo jeho běžný stav), u krmícího se kousače **kružnici `tune_feed_disturb_distance`**, zmenšený kužel zraku a prstenec zmenšeného sluchu, kružnici `tune_trigger_radius` kolem souseda (jen v `HEALTHY`), čáru k hráči (zeleně = bez zdi, červeně = za zdí) a souhrn pokusů (`CAUGHT / ESCAPED / UNNOTICED`, počty „viděl kousnutí“, „sledoval proměnu“, „utíkal předem“, „vyrušil kousače“, „proplížil se“).

### Čistá logika a komunikace

21. Rozhodování souseda je v `static func` (`game/scripts/neighbour/neighbour_brain.gd`), rozhodování kousače (stav `FEEDING` a vyrušení) v `zombie_brain.gd` (rozšíření existujícího automatu), scéna jen čte svět a volá je.
22. Nové signály v `Events`: `neighbour_bitten(neighbour: Node3D, biter: Node3D)` (existuje, biterem je teď instance zombie), `neighbour_state_changed(neighbour: Node3D, old_state: int, new_state: int)`, `neighbour_turned(neighbour: Node3D, zombie: Node3D)`, `attempt_finished(index: int, outcome: int)` a nové `biter_feeding_started(biter: Node3D, neighbour: Node3D)`, `biter_disturbed(biter: Node3D, cause: int)` (0 blízkost, 1 zrak, 2 hluk) a `biter_left(biter: Node3D)`. Soused i kousač o hráči ví jen přes skupinu `player` (co-op friendly).

## 4. Laditelné hodnoty

`tune_*` fází a kousnutí jsou na uzlu souseda, `tune_feed_*` smyslů na uzlu `Biter` (skupina `tunable`, panel F1, klíč presetu `Biter.tune_feed_*`). Preset do `game/presets/`. Zombie z proměny si ponechává vlastní `tune_*` z 0.0.3.

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_trigger_radius` | 15 | m | 8–25 | Kousnutí nastane, i když je hráč dál; hráč je při proměně typicky dál a má víc času. |
| `tune_start_delay` | 60 | s | 20–180 | Pojistka čeká déle, než kousač přijde sám. |
| `tune_biter_speed` | 6,0 | m/s | 2–8 | Kousač doběhne dřív a po krmení dřív zmizí. |
| `tune_shock_time` | 1,5 | s | 1–3 | Delší šok a pád, krmení začne později. |
| `tune_feed_time` | 7,5 | s | 3–12 | Kousač žere déle, hráč má víc času proplížit se nebo se dívat. |
| `tune_convulsion_time` | 2,5 | s | 1–8 | Delší křeče před ztuhnutím, hráč má delší jasné varování. |
| `tune_collapse_time` | 2,5 | s | 2–6 | Delší ztuhnutí, hráč má jistotu, co přijde, a čas odejít. |
| `tune_rise_time` | 1,0 | s | 0,3–3 | Zombie vstává déle, bližší hráč má víc šancí. |
| `tune_convulsion_rate` | 10 | Hz | 4–16 | Křeče jsou rychlejší a divočejší. |
| `tune_convulsion_amplitude` | 0,25 | m | 0,05–0,6 | Soused se při křečích víc třese do stran. |
| `tune_feed_sight_factor` | 0,4 | × | 0–1 | Žeroucí kousač vidí dál, hůř se kolem něj chodí. |
| `tune_feed_hearing_factor` | 0,4 | × | 0–1 | Žeroucí kousač slyší hluk z větší dálky, plížení i chůze rychleji vyruší. |
| `tune_feed_disturb_distance` | 2,5 | m | 1–5 | Kousač se vyruší i z větší blízkosti, proplížení je užší. |
| `tune_sneak_past_distance` | 5 | m | 2–8 | Do měření „proplížil se“ se počítá i hráč z větší dálky (jen statistika). |
| `tune_face_player_radius` | 8 | m | 0–15 | Soused „sleduje“ hráče z větší dálky. |
| `tune_turn_aware_radius` | 12 | m | 0–20 | Zombie po vstání jde rovnou za hráčem (za zdí šetřit) z větší dálky, těžší únik. |
| `tune_unnoticed_timeout` | 45 | s | 15–120 | Pokus „nezpozorován“ končí později. |
| `tune_watch_radius` | 18 | m | 8–30 | Do měření „viděl / sledoval“ se počítá i hráč z větší dálky (jen statistika). |

Odstraněno oproti předchozí verzi: `tune_biter_linger` (kousač teď nestojí „chvíli“, ale žere do vstání souseda).

Kontrola: `tune_shock_time + tune_feed_time + tune_convulsion_time + tune_collapse_time + tune_rise_time` = **15 s** (rozumně 12–18 s), `tune_collapse_time ≥ 2 s` a součet varování (šok + krmení + křeče + ztuhnutí) ≥ 4 s. Hlídá test (sekce 7).

## 5. Mimo rozsah

- **Nákaza a kousnutí hráče** (zdraví, smrt, vlastní proměna hráče): mimo 0.0.3c, chycení zůstává zástupný stav z 0.0.3 (`infikovany.md`, sekce 5). **Rychlá proměna do ~15 s je ale od teď pravidlo světa**: až bude nákaza hráče, řídí se stejným tempem a strukturou fází (šok, pád, křeče, ztuhnutí, vstání). Po schválení se zapíše do `log.md`.
- Víc sousedů, davy, koordinace zombií (kousač a zombie z proměny se nevolají), šíření mezi zónami (0.0.9), spawn podle zón (0.0.4). Jedna proměna, jedna aréna, nejvýš dvě zombie a to jen po vyrušení kousače.
- Kousač, který zůstane na aréně jako stálá druhá zombie po nevyrušeném krmení: ne (pravidlo 14).
- Interiéry, loot, hlad a žízeň, barikády, dveře (0.0.5 až 0.0.7). Žádné město.
- Nový model, animace, zvuk, částice, krev, finální grafika (pravidlo „nejdřív zábava“). Krmení je jen nakloněná kapsle, pohyb a barva. Zombie po proměně a `Biter` používají model z 0.0.3a, ten se jen používá, neupravuje.
- Dialogy, žádost o pomoc, záchrana souseda, léčba, boj, zabití souseda nebo kousače, zbraně, odvedení kousače od mrtvoly cíleným hlukem (hluk ho jen vyruší, ne odláká).
- Křik souseda jako zdroj hluku (`noise_emitted`): odloženo (P2).
- Procházení zombie mezi body zájmu (`zombie_prochazeni.md`, milník 0.0.3b, až po tomto).
- Náhodné časy: 0.0.3c má pevné časy, aby šlo porovnat pokusy (jitter je P2).

## 6. Jak poznáme, že je to zábavné

Playtest: 5 pokusů za sebou, Tomáš (a ideálně 1–2 další lidé), F4 mezi pokusy. Otázka pilotu: „Je zábavné utíkat před rychlou zombií a vidět souseda, jak se promění?“

1. **Hráč se dívá.** Z 5 pokusů hráč kousnutí viděl aspoň ve 4 a proměnu „sledoval“ aspoň ve 3 a při krmení nebo křečích se aspoň jednou zastaví, couvne nebo se začne plížit, místo aby hned utekl.
2. **Krmení je taktika, ne kulisa.** Aspoň v jednom pokusu se hráč kousači **proplíží** (bližší než 5 m bez vyrušení) a aspoň v jednom ho **vyruší** a řekne, co udělal špatně („sprintoval jsem“, „šel jsem moc blízko“). Kdyby ho nevyrušil nikdy nikdo, je kousač moc slepý, kdyby ho vyruší vždy každý, moc ostražitý.
3. **Napětí, ne frustrace.** Z 5 pokusů končí `CAUGHT` aspoň 1 a nejvýše 3 (0 = příliš snadné, 4–5 = příliš tvrdé), aspoň jeden končí `ESCAPED` díky úkrytu nebo tichu, ne jen sprintem.
4. **Je to spravedlivé a chce to znovu.** Po chycení hráč řekne „to byla moje chyba“, ne „nestihl jsem to vidět“, a po prvním pokusu sám stiskne F4 a zkusí jinou taktiku.

Verdikt režiséra: zábavné / upravit / zahodit (roadmapa). Co ladit při špatném výsledku: příliš často `CAUGHT` = zvětšit `tune_trigger_radius`, `tune_collapse_time` nebo `tune_rise_time`; kousač se vyrušuje příliš snadno = zmenšit `tune_feed_hearing_factor` nebo `tune_feed_disturb_distance`; příliš často `UNNOTICED` = zvětšit `tune_turn_aware_radius`.

## 7. Testy

Soubory `game/tests/test_neighbour.gd` (logika v `neighbour_brain.gd`, `extends RefCounted`, jen `static func`) a rozšíření `game/tests/test_zombie.gd` (stav `FEEDING`):

- `next_state(state, inputs) -> Dictionary` (souseda): každý přechod `HEALTHY` → `BITTEN` → `DOWN` → `CONVULSING` → `COLLAPSED` → `TURNED`, žádné přeskočení stavu, `TURNED` je koncový, `HEALTHY` zůstane do kousnutí.
- `should_trigger_bite(player_dist, wall_between, in_view, elapsed, radius, delay) -> bool`: uvnitř poloměru bez zdi a v záběru = ano, za zdí = ne, mimo záběr = ne, mimo poloměr = ne, po `delay` = ano vždy.
- `in_view(screen_pos, behind, viewport_size, margin) -> bool`: bod ve viewportu zmenšeném o rezervu, bod za kamerou nikdy.
- `bite_landed(biter_dist, reach) -> bool`: kousnutí až při doběhnutí kousače do dosahu.
- `phase_for_time(t, shock, feed, convulsion, collapse) -> int` a `time_to_turn(...)`: fáze podle času od kousnutí, odpočet pro F3 (po `TURNED` 0).
- `total_time(shock, feed, convulsion, collapse, rise) -> float`: výchozí hodnoty dávají 15,0 s, test hlídá rozmezí 12–18 s.
- `warning_is_fair(shock, feed, convulsion, collapse) -> bool`: `collapse ≥ 2 s` a součet ≥ 4 s; test hlídá výchozí hodnoty.
- `convulsion_offset(t, amplitude, rate) -> Vector2` (omezená amplitudou, nulová při nulové amplitudě nebo frekvenci) a `feed_bob(t, amplitude, rate) -> float` (omezené, periodické).
- `rise_reaction(player_dist, wall_between, aware_radius) -> RiseReaction`: uvnitř poloměru (hranice včetně) bez zdi = `CHASE`, za zdí = `INVESTIGATE`, jinak `WANDER`.
- Zombie brain, nový stav `FEEDING`: `feeding_sight_range(base, sneaking, sneak_factor, feed_factor)`, `feeding_hear_radius(radius, hearing_factor, feed_factor)`, `feeding_disturbed(player_dist, disturb_distance, sees, heard) -> int` (0 nic / 1 blízkost / 2 zrak / 3 hluk, priorita blízkost > zrak > hluk) a `next_state` pro `FEEDING`: zůstává při nule vjemů, při blízkosti `CHASE`, při zraku `CHASE`, při hluku `INVESTIGATE`, a z `FEEDING` se nikdy nevrací do `WANDER` samo (odchod řídí scéna).
- `evaluate_attempt(caught, any_chase_seen, all_calm_after_chase, time_since_turn, timeout) -> int`: `CAUGHT` (kterákoli zombie) má přednost, `ESCAPED` jen po `CHASE`, `UNNOTICED` až po timeoutu bez `CHASE`, jinak „běží“.
- `watched(player_dist, wall_between, in_view, watch_radius) -> bool`, `fled_early(dist_at_bite, dist_at_collapse, threshold) -> bool` a `sneaked_past(min_dist, disturbed, distance) -> bool`.
- `summarize(attempts) -> Dictionary`: počty výsledků a „viděl kousnutí“ / „sledoval proměnu“ / „utíkal předem“ / „vyrušil kousače“ / „proplížil se“ pro F3.

Scéna (běh kousače, krmení, třesení, překlopení kapsle, záblesky, vyrušení, odchod kousače, aktivace zombie, reset, F3) se ověřuje ručně a screenshotem přes MCP. Ruční kontrola: z `t_soused` je vidět do 15 m bez zdi; průchod příčkou (x≈3) je od souseda ~13 m, ve spouštěcím poloměru, ale při výchozí kameře je soused ~80 px nad horním okrajem obrazu, takže se spustí až blíž (z měření ~6–9 m, BUG-7); kousač z [-14, -14] k sousedovi doběhne za ~1,2 s.

## 8. Rozsah a priority (zbývá ~3–4 dny)

P1 je z části naimplementované na větvi `exp/promena-a-utek` (soused, fáze, spouštěč v záběru, zombie z proměny, pokusy, F3, F4). Tato změna přepisuje jen fáze a kousače, odhad **2,5–3 dny**:

**P1 (nutné):**
- `neighbour_brain.gd`: nová fáze `DOWN`, nové časy a funkce (`phase_for_time`, `total_time`, `warning_is_fair` se 4 argumenty), úprava testů.
- `zombie_brain.gd` a `zombie.gd`: stav `FEEDING` (zmenšené smysly, vyrušení, `scripted` režim pro příchod a odchod), testy.
- Kousač: **skriptovaná kapsle se nahradí instancí `zombie.tscn` (`Biter`)**; příchod, krmení (nakloněná kapsle, rytmický pohyb), odchod a zmizení.
- Soused: pád vodorovně hned po kousnutí, trhnutí v rytmu krmení, křeče až po krmení.
- F3 (stav a kružnice krmení), měření (vyrušil / proplížil se), signály, `tune_*`, preset, `CHANGELOG.md`.

**P2 (jen když zbyde čas):**
- Soused při kousnutí vykřikne: `noise_emitted` ~10 m.
- Jitter časů fází (±15 %), strojový řádek s výsledkem pokusu do F2 poznámek.

**Co vynechat, když se nestíhá (v tomto pořadí):** celé P2; `tune_face_player_radius`; kategorii `UNNOTICED`; a nakonec **vyrušení kousače** (kousač pak žere „slepě a hluše“ a odejde, tedy varianta B z úvodu). Bez toho milník stále ověří otázku pilotu, jen bez taktiky proplížení.

## 9. Otevřené otázky pro režiséra

Jen záměr a pocit (nejvýš 3). Technické volby (struktura, názvy, signály, reset, souřadnice spawnu, instance `Biter`) jsem rozhodl sám a zapíšu je do `log.md`. Dříve položené otázky na křik (odloženo, P2), text s výsledkem (jen F3) a „hned honí do 12 m“ (platí) jsem uzavřel doporučením, dej vědět, jestli s něčím nesouhlasíš.

1. **Co dělá kousač, když se soused probudí?** Odejde a zmizí (na aréně zůstane jen jedna zombie), nebo zůstane jako druhá zombie? **Doporučuji odejít**: na aréně 30 × 30 m jsou dvě rychlé zombie sebevražda (pilíř 2) a pilot se ptá na útěk před jednou zombií.
2. **Má se dát žeroucí zombie vyrušit?** Doporučuji ano: hluk nebo moc malý odstup ji vyruší a ona honí, ticho a plížení ji nechají jíst. Vytváří to taktiku „proplížit se kolem“ a trest za hluk, ale riziko, že hráč zbytečně potká dvě zombie, je jeho volba. Nebo má jíst slepě a hluše (bezpečnější, nudnější)?
3. **Tempo:** 1,5 s šok, 7,5 s krmení, 2,5 s křeče, 2,5 s ztuhnutí, 1 s vstání = 15 s. Křeče a ztuhnutí jsou až **po krmení**, takže hráč nejdřív vidí hostinu a teprve potom „probouzení“. **Doporučuji začít takto a ladit v F1**; kdyby krmení nudilo, zkrátit na 5 s a přidat k křečím.

## 10. Po schválení

Zapíše se do `docs/decisions/log.md`: specifikace schválena + úpravy Tomáše, **pravidlo světa „proměna po kousnutí trvá ~15 s“** (platí i pro budoucí nákazu hráče) a výjimka z `infikovany.md` pro kousače (varianta A). Do plánu `docs/levels/zombie_arena.json` přibude místo `biter_spawn` [-14, -14] (přes `/level`). Dál `/postav promena_a_utek` (přepis podle sekce 8).
