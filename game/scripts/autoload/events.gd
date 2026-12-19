extends Node
## Globální sběrnice signálů. Systémy o sobě nemusí vědět – jeden vyšle,
## ostatní poslouchají. Nové signály přidávej sem s krátkým popisem.

## Něco udělalo hluk (kroky, rozbité okno, výstřel). Zombie poslouchají. `source` = kdo hluk
## udělal (hráč, zombie), null = svět (Tělo a útěk, pravidlo 87).
@warning_ignore("unused_signal")
signal noise_emitted(position: Vector3, radius: float, source: Node)

## Změnil se stav zóny města (klid → nervozita → chaos → padlá).
@warning_ignore("unused_signal")
signal zone_state_changed(zone_id: StringName, new_state: int)

## Zombie chytila hráče (zástupný stav útoku; rvačka a nákaza přijdou později).
@warning_ignore("unused_signal")
signal player_grabbed(player: Node3D, zombie: Node3D)

## Kousač (instance zombie `Biter`) kousl souseda (0.0.3c). Okamžik kousnutí = čas 0 odpočtu proměny.
@warning_ignore("unused_signal")
signal neighbour_bitten(neighbour: Node3D, biter: Node3D)

## Soused změnil stav proměny (NeighbourBrain.State: zdravý → kousnutý → leží (krmení) → křeče → ztuhnutí → proměněný).
@warning_ignore("unused_signal")
signal neighbour_state_changed(neighbour: Node3D, old_state: int, new_state: int)

## Soused se proměnil, na jeho místě se aktivovala `zombie`.
@warning_ignore("unused_signal")
signal neighbour_turned(neighbour: Node3D, zombie: Node3D)

## Pokus scénáře proměny skončil (NeighbourBrain.Outcome: chycen / utekl / nezpozorován).
@warning_ignore("unused_signal")
signal attempt_finished(index: int, outcome: int)

## Kousač začal žrát souseda (0.0.3c, pravidlo 5).
@warning_ignore("unused_signal")
signal biter_feeding_started(biter: Node3D, neighbour: Node3D)

## Žeroucího kousače něco vyrušilo (pravidlo 13): `cause` 0 blízkost, 1 zrak, 2 hluk.
@warning_ignore("unused_signal")
signal biter_disturbed(biter: Node3D, cause: int)

## Nevyrušený kousač po proměně souseda odešel a zmizel (pravidlo 14).
@warning_ignore("unused_signal")
signal biter_left(biter: Node3D)

## Začal pokus scénáře proměny (start scény, F4, Shift+F4 = `quick`). Záznam pokusů (RunRecorder).
@warning_ignore("unused_signal")
signal attempt_started(index: int, quick: bool)

## Zombie přešla do jiného stavu automatu (ZombieBrain.State). Záznam pokusů (RunRecorder).
## `reason` = ZombieBrain.Reason (Tělo a útěk, pravidlo 88).
@warning_ignore("unused_signal")
signal zombie_state_changed(zombie: Node3D, old_state: int, new_state: int, reason: int)

## Zombie vzdává hledání (stojí, otáčí hlavu, vzdychne; zivost_z_knih, bod 1). Háček pro zvuk a záznam.
@warning_ignore("unused_signal")
signal zombie_gave_up(zombie: Node3D)

## Zombie začala sledovat ztraceného hráče krátkou stopou (zombie_honicka 4, strojový řádek 28).
@warning_ignore("unused_signal")
signal zombie_track_started(zombie: Node3D, player: Node3D)

## Hráč uložil poznámku z hraní (F2). Záznam pokusů (RunRecorder) ji vloží mezi vzorky.
@warning_ignore("unused_signal")
signal playtest_note_added(text: String)

# --- Obrana (0.0.3d, docs/design/obrana.md) ---

## Hráč zasáhl zombii úderem nebo odstrčením. `hit` (HitInfo) nese poškození (už s bonusem
## zezadu a únavou), skutečné nové zapotácení `stagger_applied`, energii, materiál a místo zásahu
## (kolo 2: pocit zásahu, otřes kamery jen u `hit.attacker`).
@warning_ignore("unused_signal")
signal zombie_hit(zombie: Node3D, attacker: Node3D, hit: HitInfo)

## Obrana kolo 2B (pravidla 54 a 100): zásah zombii podrazil (`zone` nohy) nebo srazil (hlava).
@warning_ignore("unused_signal")
signal zombie_tripped(zombie: Node3D, zone: int)

## Zombie umřela (zdraví 0). Tělo leží do resetu F4.
@warning_ignore("unused_signal")
signal zombie_killed(zombie: Node3D, attacker: Node3D)

## Hráč sebral předmět do ruky.
@warning_ignore("unused_signal")
signal item_picked(player: Node3D, item: Node3D)

## Hráč položil předmět k nohám (G nebo výměna E).
@warning_ignore("unused_signal")
signal item_dropped(player: Node3D, item: Node3D)

## Předmět se rozbil (výdrž 0) a zmizel z ruky; `at` = kde byl v ruce (kolo 2: třísky a zvuk).
@warning_ignore("unused_signal")
signal item_broken(item: Node3D, at: Vector3)

## Hráč zahájil úder a zaplatil za něj staminu (BUG-22: měření pokusu ho počítá jako úder,
## i když ho chycení přeruší). `item` = předmět v ruce nebo null (odstrčení).
@warning_ignore("unused_signal")
signal melee_swing_started(player: Node3D, item: Node3D)

## Úder se vyhodnotil v okamžiku zásahu (měření pokusu, pravidlo 29): `target` = zasažená
## zombie nebo null, `aware` = zombie o hráči věděla, `noise` = poloměr hluku zásahu (0 = naprázdno).
@warning_ignore("unused_signal")
signal melee_swing(player: Node3D, item: Node3D, target: Node3D, aware: bool, noise: float)

## Po sebrání se nad hráčem ukázal nápis síly předmětu (sekce 12.4, pravidlo 90), např.
## „PÁČIDLO · síla: velká“. Měření pokusu (bot O1–O3).
@warning_ignore("unused_signal")
signal item_label_shown(player: Node3D, text: String)

## Zombie začala výpad na chycení (BUG-17). Měření pokusu: pojistka pilíře 12.8 (výpad před zabitím).
@warning_ignore("unused_signal")
signal zombie_lunge_started(zombie: Node3D)

## Úder zrušilo chycení dřív, než nastal zásah (BUG-22); `melee_swing` pro něj nepřijde.
@warning_ignore("unused_signal")
signal melee_swing_interrupted(player: Node3D, item: Node3D)

# --- Periferní vidění (docs/design/periferni_videni.md) ---

## Zombie periferií zahlédla pohyb hráče (pravidlo 25): úhel od směru pohledu (stupně), vzdálenost
## (m), vodorovná rychlost hráče (m/s) a zda se plížil. Záznam pokusů, F3.
@warning_ignore("unused_signal")
signal zombie_glimpsed(zombie: Node3D, player: Node3D, angle_deg: float, distance: float, speed: float,
	sneaking: bool)

## Zombie dala najevo, že něco zaslechla nebo zahlédla (signál pozornosti, 3F, pravidlo 30).
## `source` = &"noise" | &"glimpse" | &"glance", `at` = kam se otáčí.
@warning_ignore("unused_signal")
signal zombie_alerted(zombie: Node3D, source: StringName, at: Vector3)

## Tělo a útěk (pravidla 19–21, 56): zombie ohlásila výpad (vrčení, předklon, barva), výpad začal
## a výpad skončil (`missed` = nechytila, výpad minul).
@warning_ignore("unused_signal")
signal zombie_burst_telegraphed(zombie: Node3D)

@warning_ignore("unused_signal")
signal zombie_burst_started(zombie: Node3D)

@warning_ignore("unused_signal")
signal zombie_burst_ended(zombie: Node3D, missed: bool)

## Tělo a útěk (pravidla 23, 24, 56): zombie přelezla přelezitelnou překážku, `fell` = spadla.
@warning_ignore("unused_signal")
signal zombie_climbed(zombie: Node3D, fell: bool)

# --- Živý svět, tělo (0.0.11, zivy_svet.md pravidla 6, 20, 21, 33) ---
## Zombie spadla o zeď nebo roh (`cause` &"wall") nebo po zakopnutí (&"trip").
## `info`: speed (m/s), turn (°), crowd (zombie do 1,5 m), in_view (vidí ji hráč).
@warning_ignore("unused_signal")
signal zombie_fell(zombie: Node3D, cause: StringName, info: Dictionary)
## Zombie zakopla o ležící `over`; `fell` = spadla (jinak se zapotácela). Podražení ranou je `zombie_tripped`.
@warning_ignore("unused_signal")
signal zombie_body_tripped(zombie: Node3D, over: Node3D, fell: bool)
## Zablokovanou zombii odstrčila rychlejší sousedka `by`.
@warning_ignore("unused_signal")
signal zombie_shoved(zombie: Node3D, by: Node3D)

# --- Živý svět, levné okolí (0.0.11, zivy_svet.md pravidla 23 až 26, 33) ---
## Alarm auta se spustil (pád nebo sražení zombie u auta) na místě `at`.
@warning_ignore("unused_signal")
signal alarm_started(at: Vector3)
## Pes na místě `at` začal sérii štěkání číslo `series` (od 1).
@warning_ignore("unused_signal")
signal dog_barked(at: Vector3, series: int)

## Pravidlo 93 (metrika bota H1, cíl 0): zombie znovu míří na roh cesty `at`, který před chvílí odškrtla.
@warning_ignore("unused_signal")
signal zombie_waypoint_returned(zombie: Node3D, at: Vector3)

## Sluch po průchodech (zivy_svet, pravidlo 39): zombie slyšela hluk průchodem `passage_id`, `graph_len` =
## délka po grafu prostorů, `air` = vzdušná vzdálenost.
@warning_ignore("unused_signal")
signal noise_via_passage(zombie: Node3D, passage_id: String, graph_len: float, air: float)

## Pravidlo 37 (metrika, cíl 0): zombie znovu hledala cestu k cíli `at`, ke kterému před chvílí cesta
## nevedla (stejná síť, do `tune_unreachable_retry_s`).
@warning_ignore("unused_signal")
signal zombie_unreachable_repeated(zombie: Node3D, at: Vector3)

## Ladicí panel (F1) použil preset `preset` (soubor v `game/presets/`); záznam pokusů zapíše jméno a hodnoty.
@warning_ignore("unused_signal")
signal tuning_preset_applied(preset: String)

## Tělo a útěk (pravidla 30, 31, 56): hráč začal přeskok, `tired` = unavený (pomalejší).
@warning_ignore("unused_signal")
signal player_vaulted(player: Node3D, tired: bool)

## Ovládání podle knih (pravidlo 65): stisk hráče `player` nešel provést a propadl, hraje se gesto
## „nejde“. `kind` = `InputBuffer.Action` (VAULT, ATTACK, KICK, INTERACT, CAMERA, SPRINT).
@warning_ignore("unused_signal")
signal action_denied(player: Node3D, kind: int)

## Pravidla 66 a 89: co se stalo se stiskem, který nešel provést hned. `kind` = `InputBuffer.Action`,
## `outcome` = `InputBuffer.Outcome` (DEFERRED odložen, BUFFERED z bufferu proveden, DROPPED zahozen
## s gestem). Počítá záznam pokusu a [auto] řádek.
@warning_ignore("unused_signal")
signal press_resolved(player: Node3D, kind: int, outcome: int)

## Pravidla 72 a 77: hráč udělal krok (ve stejné chvíli jako hluk kroku), `mode` = `Stamina.Mode`.
@warning_ignore("unused_signal")
signal player_stepped(player: Node3D, mode: int)

## Pravidlo 78: hráč po přeskoku dopadl, `tired` = unavený přeskok.
@warning_ignore("unused_signal")
signal player_landed(player: Node3D, tired: bool)

# --- Rvačka při chycení (0.0.3e+, docs/design/rvacka_pri_chyceni.md) ---

## Zombie chytila hráče a začala rvačka (`Player.grab_mode` 1). Po `player_grabbed`.
@warning_ignore("unused_signal")
signal grapple_started(player: Node3D, zombie: Node3D)

## Rvačka skončila. `outcome` = NeighbourBrain.Outcome ESCAPED_GRAB (vyproštění, i zabitím zombie),
## WOUNDED (první neúspěch) nebo DEAD (druhý neúspěch, druhá zombie). `info` = záznam rvačky
## (pravidlo 28): start, reaction, method, item, stamina, duration, hits, near_start, near_end.
@warning_ignore("unused_signal")
signal grapple_ended(player: Node3D, zombie: Node3D, outcome: int, info: Dictionary)

# --- Smysly (docs/design/smysly.md) ---

## Postava vstoupila do zorného pole hráče (`seen` true) nebo ho opustila (po hysterezi). `distance` (m)
## a `angle_deg` od směru pohledu v okamžiku změny. Záznam pokusů (`view_enter` / `view_leave`), F3.
@warning_ignore("unused_signal")
signal view_changed(player: Node3D, character: Node3D, seen: bool, distance: float, angle_deg: float)

## Hráč začal nebo přestal slyšet zdroj (zombie): `kind` je `&"step"`, `&"burst"`, `&"alert"`, `&"noise"`,
## `muffled` = za akustickou zdí. Jen při změně slyšitelnosti (záznam `heard`).
@warning_ignore("unused_signal")
signal sound_heard_changed(player: Node3D, source: Node3D, kind: StringName, audible: bool, distance: float,
	muffled: bool)

## Hráč slyšel jednotlivý zvuk zombie (pravidlo 42): `kind` je `&"step"`, `&"growl"`, `&"roar"`, `range_m` = dosah
## toho zvuku, `muffled` = za akustickou zdí. Obloučky slyšených zvuků (`sound_cues.gd`).
@warning_ignore("unused_signal")
signal zombie_sound_heard(player: Node3D, zombie: Node3D, kind: StringName, distance: float, range_m: float,
	muffled: bool)

# --- Šíření nákazy (0.0.9a, docs/design/sireni.md) ---

## Fronta nákazy (0.0.9a): vyrazila z / do zóny, vstoupila do zóny (ta padla), prošla kolem hráče, rozplynula se.
@warning_ignore("unused_signal")
signal front_started(from_zone: StringName, to_zone: StringName)
@warning_ignore("unused_signal")
signal front_entered_zone(zone_id: StringName)
@warning_ignore("unused_signal")
signal front_passed_player()
@warning_ignore("unused_signal")
signal front_done()

## Rytmus intenzity změnil fázi (IntensityLogic.Phase: 0 náběh, 1 vrchol, 2 doznění, 3 oddech).
signal intensity_phase_changed(phase: int)
## Intenzita a fáze, jednou za sekundu (záznam pokusů, graf `export_runs --intensity`).
signal intensity_sampled(intensity: float, phase: int)
## Napětí z vnímajících zombií 0–1 (zivost_z_knih, bod 4): jen pro tým a ambient po sloučení `exp/zvuky`,
## nikdy kamera ani UI. Vyšle se při změně o 0,02.
@warning_ignore("unused_signal")
signal tension_changed(value: float)
## Napětí a počet započtených vnímajících zombií, jednou za sekundu (záznam pokusů).
@warning_ignore("unused_signal")
signal tension_sampled(value: float, aware: int)
## Rozhlas řekl hlášení (titulek; zvuk je zástupný, doplní se později).
signal broadcast_said(text: String)
## Hráč poprvé slyší frontu (je v dosahu `tune_front_audible_dist`).
signal front_heard()
## Hlava fronty se poprvé přiblížila k hráči na `tune_front_pass_dist` (sireni.md pravidlo 57).
signal front_at_street()
## Měření šíření pro záznam pokusů (sireni.md pravidlo 58). Kotva fronty v zóně hráče (určí se jednou).
signal front_anchor_set(anchor: Vector3)
## Při průchodu: nejmenší vzdálenost hlavy a nejbližšího člena-uzlu od hráče v běhu (INF = nebyl).
signal front_closest(head_m: float, member_m: float)
## Průběžně (30 s): průměr rezidentů v kruhu 50 m podle stavu zóny hráče `{stav: průměr}`.
signal circle_residents_sampled(averages: Dictionary)

## Loot a potřeby (0.0.6, docs/design/loot.md).
## Batoh nebo ruka hráče se změnily (HUD, měření).
@warning_ignore("unused_signal")
signal inventory_changed(player: Node3D)

## Stav kontejneru se změnil (`LootState.State`); háček pro stav budov (0.0.5a/b) a záznam pokusu.
@warning_ignore("unused_signal")
signal container_state_changed(container_id: String, state: int)

## Hledání kontejneru začalo (`began`) nebo skončilo: `done` = dokončeno, jinak zrušeno. `noise` = hluk (m).
@warning_ignore("unused_signal")
signal container_search(player: Node3D, container_id: String, kind: StringName, phase: StringName, noise: float)

## Obsah kontejneru se vysypal: `items` = id záznamů předmětů (prázdné pole = prázdný kontejner).
@warning_ignore("unused_signal")
signal container_spilled(player: Node3D, container_id: String, kind: StringName, items: Array)

## Hráč se napil (`source`: `item` nebo `tap`) a o kolik klesla žízeň.
@warning_ignore("unused_signal")
signal player_drank(player: Node3D, source: StringName, amount: float)

## Žízeň změnila pásmo (`Thirst.Band`).
@warning_ignore("unused_signal")
signal thirst_band_changed(player: Node3D, band: int)

## Vyschlý hráč kašle: ohlášení 0,25 s předem (`telegraphed`) a hluk (`coughed`).
@warning_ignore("unused_signal")
signal player_cough_telegraphed(player: Node3D)
@warning_ignore("unused_signal")
signal player_coughed(player: Node3D, noise: float)
# --- Interiéry a dveře (docs/design/interiery.md, telo_a_utek.md 32–40) ---

## Dveře změnily stav (`DoorLogic.State` OPEN, CLOSED, LOCKED; vypáčení = OPEN s `door.pried`).
## `actor` = kdo změnu způsobil (hráč), nebo null (skript, obnova stavu). Až po změně stavu (pravidlo 47).
@warning_ignore("unused_signal")
signal door_state_changed(building_id: String, door_id: String, state: int, actor: Node3D)

## Hráč začal páčit zamčené dveře (`started` true), nebo páčení skončilo bez prasknutí (false,
## přerušení: puštění, pohyb, útok). `progress` = uložený postup (s). Záznam pokusů `pry_start` / `pry_abort`.
@warning_ignore("unused_signal")
signal door_pry_changed(player: Node3D, door: Node3D, started: bool, progress: float)

## Zombie udeřila do dveří nebo okna (`barrier`), které jí brání v cestě k cíli (pravidla 37 a 26).
@warning_ignore("unused_signal")
signal zombie_banged(zombie: Node3D, barrier: Node3D)

## Hráč přešel do jiné místnosti, patra nebo budovy (`building_id` "" = venku, `room_id` "" = mimo místnost).
@warning_ignore("unused_signal")
signal player_room_changed(player: Node3D, building_id: String, floor: int, room_id: String)

## Interiér budovy vznikl / zanikl (pravidla 40–44).
@warning_ignore("unused_signal")
signal interior_spawned(building_id: String)
@warning_ignore("unused_signal")
signal interior_dropped(building_id: String)

# --- Den / noc (0.0.8, docs/design/den_noc.md) ---

## Poslední známé `daylight` (1 den, 0 noc), ať ho zombie vytvořená později nemusí čekat na signál.
## Zapisuje jen uzel `DayNight`; ostatní systémy čtou signály nebo tuto hodnotu, nikdy čas přímo.
var daylight: float = 1.0

## Změnila se fáze dne (DayClock.Phase: 0 den, 1 soumrak, 2 noc, 3 svítání).
@warning_ignore("unused_signal")
signal day_phase_changed(phase: int)

## Změnilo se `daylight` (nejvýš 10× za sekundu a o ≥ 0,01).
@warning_ignore("unused_signal")
signal daylight_changed(value: float)

## Světlo láká (pravidlo 26): baterka hráče v noci nebo rozsvícené okno. Zombie v dosahu s volným výhledem
## jdou do INVESTIGATE na místo světla, nikdy do CHASE. `source` je hráč nebo okno.
@warning_ignore("unused_signal")
signal light_emitted(position: Vector3, radius: float, source: Node)

## Hráč zapnul nebo vypnul baterku (záznam pokusů); `charge` 0 až 1.
@warning_ignore("unused_signal")
signal flashlight_toggled(player: Node3D, on: bool, charge: float)

## Zombie přešla do INVESTIGATE přilákaná světlem (`lure` = `ZombieBrain.Lure`), `distance` v m (záznam, pravidlo 32).
@warning_ignore("unused_signal")
signal zombie_lured(zombie: Node3D, lure: int, distance: float)

## Živý svět (zivy_svet.md, pravidla 9–14 a 33): úroveň podráždění zombie stoupla na `level` (1 ostražitá,
## 2 podrážděná). `source_kind` = &"player" | &"zombie" | &"world" | &"other" | &"light" | &"pulled".
@warning_ignore("unused_signal")
signal zombie_irritated(zombie: Node3D, level: int, source_kind: StringName)
## Běžící zombie `by` strhla sousedku `zombie` ze vzdálenosti `distance` m (pravidla 18 a 33). Vysílá se
## v okamžiku rozhodnutí; strhnutá reaguje po zpoždění (`zombie_irritated` se zdrojem &"pulled").
@warning_ignore("unused_signal")
signal zombie_pulled(zombie: Node3D, by: Node3D, distance: float)

# --- Proud a voda (0.0.9b) ---

## Fáze proudu zóny se změnila (`UtilityState.Phase`: 0 ON, 1 FLICKER, 2 OFF). Jen přechody, nikdy zpět z OFF.
@warning_ignore("unused_signal")
signal power_phase_changed(zone_id: StringName, phase: int)

## Voda v patře zóny začala nebo přestala téct (`on` false = vyschla; nikdy se nevrátí).
@warning_ignore("unused_signal")
signal water_changed(zone_id: StringName, floor_index: int, on: bool)

## Zvukový háček proudu a vody: `kind` = &"blink" (cvaknutí světla), &"sputter" (vyprsknutí trubek), &"drip" (kapka),
## &"power_off" (zhasnutí a konec hučení). `position` je místo zdroje. Zvuk přehrává `UtilityCue`.
@warning_ignore("unused_signal")
signal utility_cue(kind: StringName, position: Vector3)

## Závěs okna zakryt nebo odhrnut (0.0.9b, pravidla 31–38). `opening_id` je id okna, prázdné = bez ukládání.
@warning_ignore("unused_signal")
signal curtain_changed(opening_id: String, covered: bool)

## Hráč narazil ve tmě do věci (0.0.9b, pravidlo 44). `angle` = úhel věci od pohledu (°). Zapisuje ho `RunRecorder`.
@warning_ignore("unused_signal")
signal dark_bumped(player: Node3D, prop: Node3D, angle: float)

## Barikáda otvoru (0.0.7 Domov) se změnila: poškození, prkna, sklo okna. `opening_id` = id dveří nebo okna
## (stejné jako v `BuildingDiff`). Zapisuje se do rozdílu budov (pravidlo 4).
@warning_ignore("unused_signal")
signal barricade_changed(opening: Node3D, opening_id: String, damage: float, boards: int, glass: bool)
## Otvor povolil (pravidlo 5): dveře BROKEN nebo rozbité okno, prkna odpadla, nábytek odsunutý.
@warning_ignore("unused_signal")
signal opening_broken(opening: Node3D)
## Úder kladiva při zatloukání nebo odbíjení prkna (0.0.7, pravidla 8 a 11): zvuk, boti.
@warning_ignore("unused_signal")
signal barricade_hammered(opening: Node3D, actor: Node3D)
## Nábytek se posunul (tlačení, povolení otvoru; pravidlo 20). Zapisuje se do rozdílu budov.
@warning_ignore("unused_signal")
signal furniture_moved(furniture: Node3D, furniture_id: String, pos: Vector3, yaw: float)
## Zombie dolezla rozbitým oknem dovnitř (`inside`), nebo ji zásah vyhodil ven (Domov 28).
@warning_ignore("unused_signal")
signal window_climb_ended(zombie: Node3D, window: Node3D, inside: bool)

# --- Start a finále (0.0.10) ---
## Mapa se otevřela / zavřela (hráč při otevřené mapě stojí).
@warning_ignore("unused_signal")
signal map_toggled(open: bool)
## Rozhlas poprvé ohlásil místo (`kind` = "vydejna" | "evakuace"); mapa k němu přidá značku s popiskem.
@warning_ignore("unused_signal")
signal place_announced(kind: String, label: String, pos: Vector2)
## Konečná obrazovka shrnula běh (pravidlo 32, výsledek nese řádek `outcome`): `city_seed`, `run_s`, `dispensary`, `front_home`.
@warning_ignore("unused_signal")
signal run_summary(data: Dictionary)
