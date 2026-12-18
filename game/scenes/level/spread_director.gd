class_name SpreadDirector
extends Node3D
## Ředitel šíření (0.0.9a, docs/design/sireni.md): drží model zón (`SpreadModel`, `SpreadSim`), vyrábí a
## vrací zombie podle rozpočtu (`SpawnBudget`) a kreslí F3 vrstvu zón. Zombie jsou předvytvořené v poolu
## (`tune_max_active` uzlů), aktivní oblast kolem hráče určuje, které z čísel zóny jsou uzly.
## Hodnoty `tune_*` jsou laditelné v F1 (uzel „SpreadDirector“ ve skupině `tunable`); preset
## `game/presets/sireni_plocha.json`. Čistá pravidla jsou v `game/scripts/spread/`.
## Úroveň dává zóny buď `level_plan()` (plocha, `docs/levels/*.json`), nebo `spread_zones()` (město,
## `CityZones`, mesto.md §6); město se staví odloženě, ředitel čeká na jeho signál `built` a po každé nové
## stavbě výřezu (F9, změna parametrů) si graf, plochy F3 a běh šíření postaví znovu.

const SafeAreas := preload("res://scripts/level/safe_areas.gd")
const ZoneGraph := preload("res://scripts/spread/zone_graph.gd")
const Model := preload("res://scripts/spread/spread_model.gd")
const Sim := preload("res://scripts/spread/spread_sim.gd")
const Budget := preload("res://scripts/spread/spawn_budget.gd")
const Front := preload("res://scripts/spread/front_logic.gd")
const Intensity := preload("res://scripts/spread/intensity_logic.gd")
const Tension := preload("res://scripts/spread/tension_logic.gd")
const Broadcast := preload("res://scripts/spread/broadcast_logic.gd")
const Stats := preload("res://scripts/spread/spread_stats.gd")
const BROADCAST_FILE: String = "res://data/broadcast_cs.json"
const CAPTION_SECONDS: float = 8.0
const INTENSITY_NEAR_DIST: float = 10.0
const INTENSITY_HUNT_DIST: float = 30.0
const CitySeed := preload("res://scripts/city/city_seed.gd")
const Brain := preload("res://scripts/zombie/zombie_brain.gd")
const ZombieScene := preload("res://scenes/zombie/zombie.tscn")
const ZombieScript := preload("res://scenes/zombie/zombie.gd")

## Jak často se vyhodnocuje aktivní oblast (s).
const MANAGE_INTERVAL: float = 0.25
## Jak často jde průměr rezidentů v kruhu do záznamu pokusů (s).
const STATS_EMIT_S: float = 30.0
## Zorné pole pro pravidlo 22 (výseč kamery při pohledu shora), stupně.
const VIEW_FOV_DEG: float = 120.0
const EYE_HEIGHT: float = 1.0
const WALL_MASK: int = 2
## Nejvýš takhle daleko od bodu smí ležet nejbližší bod navmesh, m.
const NAV_SNAP: float = 1.5
## Nejmenší odstup nové zombie od jiné, m.
const SPAWN_SPACING: float = 3.0
const STATE_COLORS: Array = [Color(0.3, 0.8, 0.3, 0.22), Color(0.95, 0.85, 0.2, 0.28),
	Color(0.95, 0.5, 0.1, 0.32), Color(0.8, 0.1, 0.1, 0.38)]
const STATE_NAMES: Array = ["klid", "nervozita", "chaos", "padlá"]
## Stavy, ve kterých je zombie „lovící“: nevrací se do čísel (pravidlo 24).
const HUNTING_STATES: Array = [Brain.State.CHASE, Brain.State.INVESTIGATE, Brain.State.SEARCH, Brain.State.ATTACK]

## Uzel úrovně s metodou `level_plan()` (zóny jako v plánu JSON) nebo `spread_zones()` (město).
@export var level_path: NodePath
# Napětí z vnímajících zombií (zivost_z_knih, bod 4): jen pro tým (F3, záznam), hráči se nic neukazuje.
@export_range(8.0, 30.0, 0.5) var tune_aware_range: float = 16.0
@export_range(1, 6, 1) var tune_aware_max_count: int = 3
@export_range(0.5, 5.0, 0.1) var tune_tension_attack: float = 2.0
@export_range(2.0, 15.0, 0.5) var tune_tension_release: float = 6.0
## Seed šíření (0 = náhodný při každém startu). Zdroj vypuknutí i pořadí zón se řídí jím.
@export var tune_seed: int = 0
## Šíření: násobek rychlosti celé osy (hlavní knoflík obtížnosti).
@export_range(0.5, 3.0, 0.05) var tune_spread_speed: float = 1.0
## Zdroj roste o tolik p za minutu.
@export_range(0.02, 0.15, 0.005) var tune_spread_rate: float = 0.05
## Ostatní zóny rostou o tolik p za minutu na p sousedů.
@export_range(0.05, 0.5, 0.01) var tune_spread_neighbour: float = 0.2
## Počáteční p zdroje.
@export_range(0.1, 0.6, 0.01) var tune_seed_start: float = 0.35
## Strop p zóny, která není zdroj (padne vstupem fronty).
@export_range(0.6, 0.79, 0.01) var tune_spread_cap: float = 0.75
## Pojistka: zóna na stropu padne tolik sekund po vyražení fronty.
@export_range(60.0, 600.0, 10.0) var tune_fall_timeout_s: float = 360.0
## Práh p pro nervozitu.
@export_range(0.02, 0.2, 0.01) var tune_th_nervous: float = 0.05
## Práh p pro chaos.
@export_range(0.2, 0.5, 0.01) var tune_th_chaos: float = 0.3
## Práh p pro padlou zónu.
@export_range(0.7, 0.95, 0.01) var tune_th_fallen: float = 0.8
## Pásmo hystereze stavů.
@export_range(0.0, 0.05, 0.005) var tune_state_band: float = 0.02
## Nejmenší odstup dvou změn stavu zóny.
@export_range(10.0, 60.0, 1.0) var tune_signal_min_s: float = 20.0
## Krok modelu šíření.
@export_range(0.5, 5.0, 0.5) var tune_spread_tick_s: float = 1.0
## Rezidentů v kruhu 50 m v nervozitě při referenční zástavbě (pravidlo 47; dočasně 1, otázka záměru 2).
@export_range(0.0, 2.0, 0.5) var tune_circle_nervous: float = 1.0
## Rezidentů v kruhu 50 m v chaosu.
@export_range(1.0, 5.0, 0.5) var tune_circle_chaos: float = 3.0
## Rezidentů v kruhu 50 m v padlé zóně (dočasně 5, otázka záměru 1).
@export_range(3.0, 8.0, 0.5) var tune_circle_fallen: float = 5.0
## Referenční zástavba, bytů na ha (f = 1). 20 = medián zón Dobříše (spec 40, log 2026-12-17); preset plochy ~360.
@export_range(15.0, 500.0, 5.0) var tune_ref_dwellings_ha: float = 20.0
## Dolní mez zástavby f (řídká zástavba, zóna bez bytů).
@export_range(0.25, 1.0, 0.05) var tune_density_min: float = 0.5
## Horní mez zástavby f (sídliště, centrum).
@export_range(1.0, 2.0, 0.05) var tune_density_max: float = 1.5
## Hlava blíž než tolik od hráče = fronta je v jeho ulici (`front_at_street`), m (pravidlo 57).
@export_range(15.0, 50.0, 1.0) var tune_front_pass_dist: float = 20.0
## Jak daleko jde fronta za kotvou dál po téže ulici, m (pravidlo 55).
@export_range(20.0, 80.0, 1.0) var tune_front_overshoot: float = 60.0
## Poloměr aktivní oblasti kolem hráče, m.
@export_range(30.0, 90.0, 1.0) var tune_active_radius: float = 50.0
## Hystereze mizení na okraji aktivní oblasti, m.
@export_range(5.0, 25.0, 1.0) var tune_active_hysteresis: float = 10.0
## Nejmenší vzdálenost vzniku od hráče, m.
@export_range(12.0, 40.0, 1.0) var tune_spawn_min_dist: float = 20.0
## Podíl pomalých zombií.
@export_range(0.0, 0.5, 0.01) var tune_slow_share: float = 0.2
## Rychlost honičky pomalé zombie, m/s.
@export_range(1.5, 3.4, 0.1) var tune_slow_chase_speed: float = 2.5
## Sběr fronty po pádu zdroje, s.
@export_range(0.0, 180.0, 5.0) var tune_front_gather_s: float = 90.0
## Velikost fronty.
@export_range(6.0, 24.0, 1.0) var tune_front_size: float = 14.0
## Tempo hlavy fronty, m/s.
@export_range(0.7, 1.6, 0.05) var tune_front_speed: float = 1.0
## Šířka fronty, m.
@export_range(4.0, 16.0, 0.5) var tune_front_width: float = 8.0
## Dosah, v němž hluk přivede rezidenta k frontě, m (0 = pevná).
@export_range(0.0, 30.0, 1.0) var tune_front_pull_radius: float = 15.0
## Do jaké vzdálenosti od hlavy se odpadlý vrací, m.
@export_range(10.0, 50.0, 1.0) var tune_front_rejoin_dist: float = 25.0
## Podíl členů, které fronta nechá v zóně.
@export_range(0.0, 0.6, 0.01) var tune_front_drop_share: float = 0.3
## Dosah zástupného zvuku fronty, m.
@export_range(60.0, 200.0, 5.0) var tune_front_audio_radius: float = 120.0
## Blíž než tohle se zastaví běžné doplňování, m.
@export_range(40.0, 150.0, 5.0) var tune_front_warn_dist: float = 80.0
## Intenzita, od které začíná vrchol.
@export_range(0.5, 0.9, 0.01) var tune_peak_threshold: float = 0.7
## Intenzita, pod kterou končí doznění.
@export_range(0.1, 0.4, 0.01) var tune_calm_threshold: float = 0.25
## Délka oddechu po vrcholu, s.
@export_range(30.0, 45.0, 1.0) var tune_relax_s: float = 35.0
## Délka oddechu po průchodu fronty, s.
@export_range(30.0, 120.0, 5.0) var tune_relax_after_front_s: float = 60.0
## Nejmenší odstup rozhlasových hlášení, s.
@export_range(20.0, 120.0, 5.0) var tune_broadcast_gap_s: float = 45.0
## Poloměr podrobného rozhodování zombií, m.
@export_range(15.0, 40.0, 1.0) var tune_detail_radius: float = 25.0
## Interval rozhodování vzdálených zombií, s.
@export_range(0.2, 0.5, 0.05) var tune_far_think_interval: float = 0.3
## Nejvíc uzlů zombie najednou.
@export_range(15, 40, 1) var tune_max_active: int = 30
## Nejvíc civilistů v aktivní oblasti.
@export_range(0, 4, 1) var tune_civilians_max: int = 2
## Kolik cest se přepočítá za snímek: nové cíle členů fronty a dotazy `map_get_path` všech zombií (fronta cest, BUG-37).
@export_range(2, 8, 1) var tune_paths_per_frame: int = 4

var graph: Dictionary = {}
var model: Dictionary = {}
var seed_value: int = 0
var start_zone: StringName = &""
## Zombie zabité v zóně (snižují cílový počet, pravidlo 18).
var killed: Dictionary = {}
var pool: Array[Zombie] = []
## Pro F3 a testy: číslo zóny (zombie celkem), zástavba f, kvóta a počet uzlů zóny.
var targets: Dictionary = {}
var zone_fs: Dictionary = {}
var quotas: Dictionary = {}
var node_counts: Dictionary = {}

var _level: Node
var _p: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _tick_acc: float = 0.0
var _manage_acc: float = 0.0
var _clock: float = 0.0
var _layer: CanvasLayer
var _label: Label
var _zone_planes: Dictionary = {}
var _planes_root: Node3D
var _overlay_on: bool = false
var _source_override: StringName = &""
## Fronta (kap. 3.4): členů celkem (virtuálních i uzlů), zda už vyrazila, zombie navíc v zónách (po průchodu).
var front_n: int = 0
var front_live: bool = false
var bonus: Dictionary = {}
var _front_cursor: int = 0
## Měření pravidla 58 (`SpreadStats`): nejbližší hlava a člen, průměr rezidentů v kruhu podle stavu zóny hráče.
var stats: Dictionary = Stats.new_stats()
var _anchor_sent: bool = false
var _stats_emit_at: float = 0.0
## Zóna domova (pravidla 52–53), &"" bez `safe_home`.
var home_zone: StringName = &""
var _head_marker: MeshInstance3D
var _anchor_marker: MeshInstance3D
var _route_line: MeshInstance3D
var intensity: Dictionary = Intensity.new_state()
var _intensity_sec: float = 0.0
## Vyhlazené napětí 0–1, počet započtených vnímajících zombií a čas do dalšího vzorku.
var tension: float = 0.0
var tension_aware: int = 0
var _tension_sec: float = 0.0
var _tension_sent: float = 0.0
var _front_heard_sent: bool = false
var _broadcast: Dictionary = {}
var _last_said: float = -1.0
var _said_fallen: bool = false
var _pending: Array = []
var _places: Dictionary = {}
var _place_pos: Dictionary = {}
## Budovy (id z plánu), u kterých nevzniká zombie (otevřená výdejna CO, start_a_finale.md pravidlo 23).
var blocked_spawn_buildings: Dictionary = {}
var _pick: int = 0
var _caption: Label
var _caption_left: float = 0.0
var _silent: bool = false
## Po odjezdu evakuace rozhlas do konce běhu mlčí (start_a_finale.md 15, 31); nový běh ho zapne.
var muted: bool = false
var _player_noise_clock: float = -100.0
var pulled_total: int = 0


func _exit_tree() -> void:
	ZombieScript.path_budget = 0  # scény bez šíření hledají cesty bez fronty


func _ready() -> void:
	add_to_group("tunable")
	add_to_group("spread_director")  # podráždění zombie čte stav zóny (zivy_svet.md, pravidlo 16)
	_level = get_node_or_null(level_path)
	_build_overlay()
	_load_broadcast()
	Events.zombie_killed.connect(_on_zombie_killed)
	Events.noise_emitted.connect(_on_noise)
	# Pool hned, ať první zombie („Zombie“, F1) dostane preset panelu (ten se použije odloženě).
	_ensure_pool()
	if _level != null and _level.has_signal("built"):
		_level.connect("built", _on_level_built)
		if bool(_level.call("is_built")):
			_on_level_built()
		return
	_set_graph(ZoneGraph.from_level(_level.call("level_plan")))
	restart(tune_seed)


## Město postavilo (nový) výřez: nový graf zón a nový běh šíření. Vlastní pokus města začne hned po
## signálu (`restart` města), takže start hráče se tu ještě nezná; zóna startu se bere ze startu plánu.
func _on_level_built() -> void:
	_set_graph(ZoneGraph.from_zones(_level.call("spread_zones")))
	# Kód města určuje běh šíření (start_a_finale.md, rozhodnutí 2); `tune_seed` != 0 ho přebije (ladění).
	var run_seed: int = tune_seed
	if run_seed == 0 and "code" in _level:
		run_seed = CitySeed.to_int(String(_level.get("code")))
	restart(run_seed)


func _set_graph(new_graph: Dictionary) -> void:
	graph = new_graph
	# Osy ulic pro přechody a kotvu fronty (pravidla 54–56); domov se doplní při `restart`.
	graph["streets"] = _level.call("spread_streets") if _level != null and _level.has_method("spread_streets") else []
	graph["homes"] = []
	_build_zone_planes()


## Má úroveň zónu `id`?
func has_zone(id: StringName) -> bool:
	return not graph.is_empty() and (graph["zones"] as Dictionary).has(id)


## Veřejná zóna bodu (x, z) pro ostatní systémy (proud a voda, 0.0.9b).
func zone_at(pos: Vector2) -> StringName:
	return _zone_of(pos)


## Stav zóny šíření (`SpreadModel.ZoneState`) v bodě `pos`, -1 = mimo zóny nebo před během (zivy_svet.md 16).
func zone_state_at(pos: Vector3) -> int:
	return int((model.get("state", {}) as Dictionary).get(_zone_of(Vector2(pos.x, pos.z)), -1))


## Přebere zombie vytvořenou jiným uzlem (první proměna, 0.0.10 H): od teď patří do poolu, počítá se
## do hustoty své zóny a řídí se jako ostatní. Vrací se přes `unadopt`.
func adopt(z: Zombie) -> void:
	if pool.has(z):
		return
	_sync_tune(z)
	z.zone_id = String(zone_at(Vector2(z.global_position.x, z.global_position.z)))
	pool.append(z)


## Vrátí přebranou zombie majiteli: z poolu pryč, deaktivovaná.
func unadopt(z: Zombie) -> void:
	if pool.size() > 1 and z != pool[0] and pool.has(z):
		pool.erase(z)
		_release(z)


## Zóna bodu: na městě podle `CityZones` (hranice jako město, mimo výřez &""), jinak podle grafu.
func _zone_of(pos: Vector2) -> StringName:
	if _level != null and _level.has_method("zone_of_point"):
		var id: StringName = _level.call("zone_of_point", pos)
		if id != &"":
			return id
	return ZoneGraph.zone_of(graph, pos)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_overlay"):
		_set_overlay(not _overlay_on)


## Nový běh šíření: seed 0 = náhodný, `source` (neprázdný) vynutí zdroj vypuknutí.
func restart(seed_arg: int = 0, source: StringName = &"") -> void:
	seed_value = seed_arg if seed_arg != 0 else _rng.randi_range(1, 2147483646)
	_rng.seed = seed_value
	_source_override = source
	_refresh_params()
	if graph.is_empty():
		return
	var player := _primary_player()
	var start_pos := Vector3.INF
	if _level != null and _level.has_method("player_start"):
		start_pos = _level.call("player_start")
	elif player != null:
		start_pos = player.global_position
	start_zone = _zone_of(Vector2(start_pos.x, start_pos.z)) if start_pos != Vector3.INF \
		else (ZoneGraph.ids(graph)[0] as StringName)
	graph["homes"] = _homes()
	home_zone = _home_zone()
	source = ZoneGraph.fit_source(graph, start_zone, source, home_zone)
	_source_override = source
	model = Model.new_model(graph, seed_value, start_zone, _p, source, home_zone)
	killed.clear()
	bonus.clear()
	front_n = 0
	front_live = false
	stats = Stats.new_stats()
	_anchor_sent = false
	_stats_emit_at = STATS_EMIT_S
	_front_heard_sent = false
	intensity = Intensity.new_state()
	_intensity_sec = 0.0
	tension = 0.0
	tension_aware = 0
	_tension_sent = 0.0
	_last_said = -1.0
	_said_fallen = false
	_pending.clear()
	muted = false
	_player_noise_clock = -100.0
	pulled_total = 0
	_tick_acc = 0.0
	_manage_acc = 0.0
	_clock = 0.0
	_ensure_pool()
	for z in pool:
		_release(z)
	print("[šíření] seed %d, zdroj %s, start %s, domov %s" % [seed_value, model["source"], start_zone, home_zone])


## Posune šíření o `seconds` bez zombií ve scéně (scénáře F6). Události se vyšlou, rozhlas mlčí.
func fast_forward(seconds: float) -> void:
	_silent = true
	_ff_plain(seconds)
	_silent = false


## Posune šíření, dokud hlava fronty nebude od hráče tak daleko, že ji dojde za `seconds` s.
func fast_forward_until_front(seconds: float) -> void:
	_silent = true
	_ff_until_front(seconds)
	_silent = false


## Posune šíření, dokud zóna `zone` nedosáhne stavu `state`.
func fast_forward_until_state(zone: StringName, state: int) -> void:
	_silent = true
	_ff_until_state(zone, state)
	_silent = false


## Vnitřek `fast_forward`.
func _ff_plain(seconds: float) -> void:
	_refresh_params()
	var step: float = float(_p["tune_spread_tick_s"])
	var t: float = 0.0
	while t < seconds:
		t += step
		_apply_events(_tick(step))


## Vnitřek `fast_forward_until_front`; končí i když fronta nevznikne (limit 4000 kroků).
func _ff_until_front(seconds: float) -> void:
	_refresh_params()
	var player := _primary_player()
	if player == null:
		return
	var step: float = float(_p["tune_spread_tick_s"])
	var want: float = seconds * float(_p["tune_front_speed"])
	var p2 := Vector2(player.global_position.x, player.global_position.z)
	for _i in 4000:
		_apply_events(_tick(step))
		var f: Dictionary = model["front"]
		if not f.is_empty() and int(f["phase"]) == Front.Phase.MOVE and (f["head"] as Vector2).distance_to(p2) <= want:
			return


## Vnitřek `fast_forward_until_state`.
func _ff_until_state(zone: StringName, state: int) -> void:
	_refresh_params()
	var step: float = float(_p["tune_spread_tick_s"])
	for _i in 4000:
		if int(model["state"][zone]) >= state:
			return
		_apply_events(_tick(step))


func _physics_process(delta: float) -> void:
	ZombieScript.path_budget = tune_paths_per_frame  # i po změně v F1
	if model.is_empty():
		return
	_clock += delta
	_flush_events()
	if _caption_left > 0.0:
		_caption_left -= delta
		if _caption_left <= 0.0:
			_caption.visible = false
	_tick_acc += delta
	var step: float = maxf(0.1, tune_spread_tick_s)
	if _tick_acc >= step:
		_refresh_params()
		while _tick_acc >= step:
			_tick_acc -= step
			_apply_events(_tick(step))
	_manage_acc += delta
	if _manage_acc >= MANAGE_INTERVAL:
		_manage_acc = 0.0
		_refresh_params()
		_manage_nodes()
		_tick_intensity(MANAGE_INTERVAL)
		_tick_tension(MANAGE_INTERVAL)
		_sample_stats()
		if _overlay_on:
			_update_overlay()


## Měření pravidla 58 (každých `MANAGE_INTERVAL` s): vzdálenost hlavy a nejbližšího člena-uzlu od hráče,
## rezidenti (uzly mimo frontu) v kruhu `SpreadModel.REF_RADIUS` podle stavu zóny hráče, kotva do záznamu.
func _sample_stats() -> void:
	var player := _primary_player()
	if player == null:
		return
	var pp := Vector2(player.global_position.x, player.global_position.z)
	var residents := PackedVector2Array()
	var member_d: float = INF
	for z in pool:
		if not _is_active_node(z):
			continue
		var zp := Vector2(z.global_position.x, z.global_position.z)
		if z.front_member:
			member_d = minf(member_d, zp.distance_to(pp))
		else:
			residents.append(zp)
	var head_d: float = INF
	var f: Dictionary = model["front"]
	if front_live and not f.is_empty() and int(f["phase"]) == Front.Phase.MOVE:
		head_d = (f["head"] as Vector2).distance_to(pp)
	Stats.add_closest(stats, head_d, member_d)
	var pz: StringName = model.get("player_zone", &"")
	if (model["state"] as Dictionary).has(pz):
		Stats.add_circle(stats, int(model["state"][pz]), Stats.count_in_circle(residents, pp, Model.REF_RADIUS))
	if model.has("anchor") and not _anchor_sent:
		_anchor_sent = true
		var a: Vector2 = model["anchor"]
		Events.front_anchor_set.emit(Vector3(a.x, 0.0, a.y))
	if _clock >= _stats_emit_at:
		_stats_emit_at = _clock + STATS_EMIT_S
		Events.circle_residents_sampled.emit(Stats.averages(stats))


## Tik modelu; zónu hráče čte fronta při každé volbě cíle (pravidlo 53).
func _tick(step: float) -> Array:
	var pz := _player_zone()
	if pz != &"":
		model["player_zone"] = pz
	var player := _primary_player()
	if player != null:
		model["player_pos"] = Vector2(player.global_position.x, player.global_position.z)
	return Sim.tick(model, graph, step, _p)


## Domovy pro kotvu fronty: `[{rect, door}]` ze skupiny `safe_home` (dveře = meta `door`, jinak střed obdélníku).
func _homes() -> Array:
	var out: Array = []
	for n in get_tree().get_nodes_in_group("safe_home"):
		if n.is_queued_for_deletion():
			continue
		var rect: Rect2 = n.get_meta("rect", Rect2())
		if rect.has_area():
			out.append({"rect": rect, "door": n.get_meta("door", rect.get_center())})
	return out


## Zóna domova: meta `zone_id` markeru `safe_home`, jinak zóna středu jeho obdélníku.
func _home_zone() -> StringName:
	for n in get_tree().get_nodes_in_group("safe_home"):
		if n.is_queued_for_deletion():
			continue
		var id := StringName(String(n.get_meta("zone_id", "")))
		if (graph["zones"] as Dictionary).has(id):
			return id
		var rect: Rect2 = n.get_meta("rect", Rect2())
		if rect.has_area():
			return _zone_of(rect.get_center())
	return &""


## Hodnoty `tune_*` jako Dictionary pro čistou logiku (`SpreadModel`, `SpawnBudget`, …).
func _refresh_params() -> void:
	_p = Model.default_params()
	for prop: Dictionary in get_property_list():
		var n: String = prop["name"]
		if n.begins_with("tune_") and n != "tune_seed":
			_p[n] = float(get(n))


func params() -> Dictionary:
	return _p


# --- Události modelu ---------------------------------------------------------

func _apply_events(events: Array) -> void:
	for e: Dictionary in events:
		match String(e["type"]):
			"state":
				print("[šíření %.0f s] zóna %s: %s" % [model["t"], e["zone"], STATE_NAMES[int(e["state"])]])
				Events.zone_state_changed.emit(e["zone"], int(e["state"]))
				_on_zone_state(e["zone"], int(e["state"]))
			"front_started":
				if not front_live:
					front_live = true
					front_n = roundi(tune_front_size)
					print("[šíření %.0f s] fronta vyrazila ze zóny %s, členů %d" % [model["t"], e["from"], front_n])
				Events.front_started.emit(e["from"], e["to"])
				_announce_front()
			"front_entered":
				print("[šíření %.0f s] fronta vstoupila do zóny %s" % [model["t"], e["zone"]])
				Events.front_entered_zone.emit(e["zone"])
				_drop_members(e["zone"])
			"front_done":
				print("[šíření %.0f s] fronta se rozplynula v zóně %s" % [model["t"], e["from"]])
				_end_front(e["from"])
				Events.front_done.emit()


# --- Pool a aktivní oblast ---------------------------------------------------

func _ensure_pool() -> void:
	var want: int = tune_max_active
	while pool.size() < want:
		var z := ZombieScene.instantiate() as Zombie
		z.name = "Zombie" if pool.is_empty() else "Resident%d" % pool.size()
		z.start_active = false
		add_child(z)
		if not pool.is_empty():
			z.remove_from_group("tunable")  # v F1 je jen první, ostatní od ní přebírají hodnoty
		pool.append(z)


## Dočasně místní hráč (co-op), viz `Actors.first_player`; kde jde o místo ve světě, ber `Actors.nearest_player`.
func _primary_player() -> Node3D:
	return Actors.first_player(get_tree())


func _players() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for n in Actors.players(get_tree()):
		out.append(n as Node3D)
	return out


func _camera() -> Camera3D:
	return get_viewport().get_camera_3d()


func _view_dir() -> Vector3:
	var cam := _camera()
	if cam == null:
		return Vector3(0.0, 0.0, -1.0)
	var f := -cam.global_basis.z
	f.y = 0.0
	return f.normalized() if f.length() > 0.001 else Vector3(0.0, 0.0, -1.0)


func _has_los(from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from + Vector3(0.0, EYE_HEIGHT, 0.0),
		to + Vector3(0.0, EYE_HEIGHT, 0.0), WALL_MASK)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Vidí hráč bod na obrazovce a bez zdi mezi sebou?
func _seen(pos: Vector3) -> bool:
	var cam := _camera()
	if cam == null or not cam.is_position_in_frustum(pos + Vector3(0.0, EYE_HEIGHT, 0.0)):
		return false
	var pl := _primary_player()
	return pl == null or _has_los(pl.global_position, pos)


## Domov a ve stavu OPEN okruh evakuace (start_a_finale.md 28): tam nikdo nevznikne.
func _in_home(pos: Vector3) -> bool:
	return SafeAreas.contains(get_tree(), pos)


func _is_active_node(z: Zombie) -> bool:
	return z.active and not z.dead


func _active_count() -> int:
	var n: int = 0
	for z in pool:
		if _is_active_node(z):
			n += 1
	return n


## Číslo zóny (pravidla 48 a 50): hustota × plocha polygonu bez zabitých. Rezidenti, které nechala fronta,
## se do něj počítají; když jich je víc, číslo je jejich počet (nic se nedoplňuje).
## Necelé číslo, ať se hustota malé zóny (plocha 0,36 ha) zaokrouhlením neztratí; zaokrouhlí se až kvóty.
func zone_target(id: StringName) -> float:
	var poly: PackedVector2Array = graph["zones"][id]["polygon"]
	var area: float = ZoneGraph.polygon_area(poly)
	var base: float = Model.zone_density(int(model["state"][id]), int(graph["zones"][id]["dwellings"]), area, _p) * area
	return maxf(0.0, maxf(base, float(bonus.get(id, 0))) - float(killed.get(id, 0)))


func _manage_nodes() -> void:
	var player := _primary_player()
	if player == null or model.is_empty():
		return
	var ppos: Vector3 = player.global_position
	var radius: float = float(_p["tune_active_radius"])
	var p2 := Vector2(ppos.x, ppos.z)
	var expected: Dictionary = {}
	targets.clear()
	for id: StringName in ZoneGraph.ids(graph):
		var poly: PackedVector2Array = graph["zones"][id]["polygon"]
		var area: float = ZoneGraph.polygon_area(poly)
		targets[id] = zone_target(id)
		zone_fs[id] = Model.zone_f(int(graph["zones"][id]["dwellings"]), area, _p)
		# Kvóta = hustota (číslo / plocha) × plocha průniku s aktivní oblastí (pravidlo 49).
		expected[id] = float(targets[id]) / maxf(1.0, area) * ZoneGraph.area_in_circle(poly, p2, radius)
		targets[id] = roundi(float(targets[id]))
	var max_active: int = mini(tune_max_active, pool.size())
	quotas = Budget.fit_quotas(Budget.circle_quotas(expected), max_active)
	node_counts.clear()
	for id: StringName in ZoneGraph.ids(graph):
		node_counts[id] = 0
	# Vrácení do čísel (pravidlo 24) a mrtvoly.
	for z in pool:
		if not z.active:
			continue
		var d: float = Actors.nearest_player_distance(get_tree(), z.global_position)
		var far: bool = d > radius + float(_p["tune_active_hysteresis"])
		if z.dead:
			if far and not _seen(z.global_position):
				_release(z)
			continue
		var hunting: bool = HUNTING_STATES.has(z.state)
		# Přebytek nad kvótou zóny, který fronta nechala, mizí mimo dohled (kolo 2).
		if bool(z.get_meta("leaving", false)) and not hunting and not _seen(z.global_position):
			_release(z)
			continue
		if Budget.should_despawn(d, _seen(z.global_position), hunting, _p):
			_release(z)
			continue
		if bool(z.get_meta("leaving", false)):
			continue  # odcházející přebytek nezabírá kvótu zóny (doplní se rezidenti, kruh nespadne pod cíl)
		var zid := StringName(String(z.zone_id))
		node_counts[zid] = int(node_counts.get(zid, 0)) + 1
	_manage_front(ppos, max_active)
	_refill(ppos, max_active)


# --- Fronta nákazy -----------------------------------------------------------

func _member_nodes() -> Array[Zombie]:
	var out: Array[Zombie] = []
	for z in pool:
		if _is_active_node(z) and z.front_member and not bool(z.get_meta("leaving", false)):
			out.append(z)
	return out


func _front_head() -> Vector2:
	return model["front"]["head"]


## Vzdálenost hráče od hlavy fronty (INF, když fronta neběží).
func front_distance(ppos: Vector3) -> float:
	if not front_live or (model["front"] as Dictionary).is_empty():
		return INF
	return _front_head().distance_to(Vector2(ppos.x, ppos.z))


func _manage_front(ppos: Vector3, max_active: int) -> void:
	if not front_live or (model["front"] as Dictionary).is_empty():
		return
	var f: Dictionary = model["front"]
	if int(f["phase"]) != Front.Phase.MOVE:
		return
	var head: Vector2 = f["head"]
	var dir: Vector2 = f["dir"]
	var width: float = float(_p["tune_front_width"])
	var d: float = head.distance_to(Vector2(ppos.x, ppos.z))
	# Průchod kolem hráče (pravidlo 57): poprvé ≤ `tune_front_pass_dist`, potom dál než pass_dist + 20 m.
	match Front.pass_event(model, d, _p):
		&"at_street":
			print("[šíření %.0f s] fronta v ulici hráče (hlava %.0f m)" % [float(model["t"]), d])
			Events.front_at_street.emit()
		&"passed":
			if Intensity.relax_after_front(intensity, _p):
				Events.intensity_phase_changed.emit(int(intensity["phase"]))
			print("[šíření %.0f s] fronta prošla kolem hráče" % float(model["t"]))
			Events.front_passed_player.emit()
			Events.front_closest.emit(float(stats["head_min"]), float(stats["member_min"]))
	var used: Dictionary = {}
	var members := _member_nodes()
	var updates: int = tune_paths_per_frame
	for z in members:
		var idx: int = int(z.get_meta("front_index", 0))
		used[idx] = true
		var hunting: bool = HUNTING_STATES.has(z.state)
		if hunting:
			z.set_meta("lost", true)  # pravidlo 34: odpadl, vrátí se, až se uklidní a je-li hlava blízko
			continue
		var head_dist: float = Actors.flat_distance(z.global_position, Vector3(head.x, 0.0, head.y))
		if bool(z.get_meta("lost", false)):
			z.set_meta("lost", false)
			if Front.should_rejoin(head_dist, _p):
				z.set_front_target(_member_target3(head, dir, idx, width), _member_speed(z, idx))
			else:
				_leave_front(z)
				used.erase(idx)
			continue
		if updates <= 0:
			continue
		var want := _member_target3(head, dir, idx, width)
		if Actors.flat_distance(want, z.front_target) > 3.0:
			z.set_front_target(want, _member_speed(z, idx))
			updates -= 1
	_pull_residents(head, dir, width, used, max_active)
	# Virtuální členové se stanou uzly jen v aktivní oblasti, mimo zorné pole a za hlavou (pravidlo 38).
	var virtual_left: int = front_n - members.size()
	var spawned: int = 0
	var idx2: int = 0
	while virtual_left > 0 and spawned < 2 and idx2 < front_n:
		if used.has(idx2):
			idx2 += 1
			continue
		var at := _member_target3(head, dir, idx2, width)
		var snapped := NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, at)
		if Budget.can_spawn(_active_count(), max_active) and Actors.flat_distance(snapped, at) <= NAV_SNAP \
				and Actors.flat_distance(snapped, ppos) <= float(_p["tune_active_radius"]) and _spawn_ok(snapped):
			_spawn_member(idx2, snapped, head, dir, width)
			used[idx2] = true
			virtual_left -= 1
			spawned += 1
		idx2 += 1


## Hluk hráče nebo světa (rozbité sklo, dveře) si pamatujeme; hluk zombií frontu nikdy nestrhne (pravidla 33, 35).
func _on_noise(_pos: Vector3, _radius: float, source: Node) -> void:
	if Front.noise_can_pull(int(Brain.noise_source_kind(source, null))):
		_player_noise_clock = _clock


## Horda roste jen hlukem (pravidlo 35): rezident, kterého čerstvý hluk hráče / bariér dostal do INVESTIGATE
## a který je blíž než `tune_front_pull_radius` od hlavy, se k frontě přidá.
func _pull_residents(head: Vector2, dir: Vector2, width: float, used: Dictionary, max_active: int) -> void:
	if _clock - _player_noise_clock > 2.0:
		return
	for z in pool:
		if not z.active or z.dead or z.front_member:
			continue
		if int(z.state) != Brain.State.INVESTIGATE or float(z.last_noise_age) > 1.5:
			continue
		var hd: float = Actors.flat_distance(z.global_position, Vector3(head.x, 0.0, head.y))
		if not Front.should_pull(hd, front_n, max_active, _p):
			continue
		var idx: int = 0
		while used.has(idx):
			idx += 1
		used[idx] = true
		front_n += 1
		pulled_total += 1
		z.set_meta("front_index", idx)
		z.set_meta("lost", false)
		z.set_front_target(_member_target3(head, dir, idx, width), _member_speed(z, idx))
		print("[šíření %.0f s] hluk přidal zombii k frontě (členů %d)" % [float(model["t"]), front_n])


## Obdélníky domova (skupina `safe_home`): cíle fronty do nich nevedou (domov nemá dveře, jen otvory).
func _home_rects() -> Array:
	var out: Array = []
	for n in get_tree().get_nodes_in_group("safe_home"):
		out.append(n.get_meta("rect", Rect2()))
	return out


func _member_target3(head: Vector2, dir: Vector2, idx: int, width: float) -> Vector3:
	var t := Front.keep_out(Front.member_target(head, dir, idx, width), _home_rects(), 2.0)
	return Vector3(t.x, 0.0, t.y)


func _member_speed(z: Zombie, idx: int) -> float:
	var base: float = float(_p["tune_front_speed"]) * Front.member_speed_factor(idx)
	var t: Vector3 = z.front_target
	return base * (1.5 if Actors.flat_distance(z.global_position, t) > 6.0 else 1.0)


func _spawn_member(idx: int, at: Vector3, head: Vector2, dir: Vector2, width: float) -> void:
	var z := _free_slot()
	if z == null:
		return
	_sync_tune(z)
	z.zone_id = String(_zone_of(Vector2(at.x, at.z)))
	z.slow_speed = float(_p["tune_slow_chase_speed"]) if Budget.is_slow(_rng.randf(), _p) else 0.0
	z.activate(at + Vector3(0.0, 0.1, 0.0), atan2(-dir.x, -dir.y), 0.0)
	z.set_meta("front_index", idx)
	z.set_meta("lost", false)
	z.set_front_target(_member_target3(head, dir, idx, width), _member_speed(z, idx))


## Člen, kterého fronta nechá (odpadl, pád zóny, konec fronty): rezidentem zóny, kde stojí, jen do kvóty
## zóny; přebytek jde dál trasou a mizí mimo dohled (rozhodnutí producenta, kolo 2).
func _leave_front(z: Zombie) -> void:
	var zid := _zone_of(Vector2(z.global_position.x, z.global_position.z))
	if Front.stays_resident(_zone_residents(zid), int(quotas.get(zid, 0))):
		_make_resident(z)
	else:
		_make_leaver(z)


## Člen se stane rezidentem zóny, kde stojí. Bonus zóny nepřeroste číslo z hustoty.
func _make_resident(z: Zombie) -> void:
	z.clear_front()
	z.zone_id = String(_zone_of(Vector2(z.global_position.x, z.global_position.z)))
	z.set_meta("lost", false)
	z.set_meta("leaving", false)
	front_n = maxi(0, front_n - 1)
	var zid := StringName(String(z.zone_id))
	bonus[zid] = Front.capped_bonus(int(bonus.get(zid, 0)), 1, _zone_base(zid))


## Přebytečný člen: z fronty odejde (už není jejím členem pro formaci ani počet), jde dál směrem trasy
## a `_manage_nodes` ho vrátí do poolu, jakmile ho hráč nevidí.
func _make_leaver(z: Zombie) -> void:
	front_n = maxi(0, front_n - 1)
	z.set_meta("lost", false)
	z.set_meta("leaving", true)
	var goal := _leave_goal(z)
	z.set_front_target(goal, float(_p["tune_front_speed"]))


## Kam přebytečný člen odchází: konec trasy fronty, jinak 40 m před hlavou, bez fronty 40 m od hráče.
func _leave_goal(z: Zombie) -> Vector3:
	var f: Dictionary = model.get("front", {})
	if not f.is_empty():
		var route: PackedVector2Array = f.get("route", PackedVector2Array())
		var end: Vector2 = route[route.size() - 1] if route.size() > 0 else Vector2.INF
		if end == Vector2.INF or end.distance_to(Vector2(z.global_position.x, z.global_position.z)) < 10.0:
			end = (f["head"] as Vector2) + (f["dir"] as Vector2) * 40.0
		return Vector3(end.x, 0.0, end.y)
	var away := Vector3.FORWARD
	var player := _primary_player()
	if player != null:
		away = (z.global_position - player.global_position) * Vector3(1.0, 0.0, 1.0)
		away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	return z.global_position + away * 40.0


## Rezidenti (uzly mimo frontu) zóny `zid` v aktivní oblasti.
func _zone_residents(zid: StringName) -> int:
	var n: int = 0
	for z in pool:
		if _is_active_node(z) and not z.front_member and StringName(String(z.zone_id)) == zid:
			n += 1
	return n


## Číslo zóny jen z hustoty (bez bonusu a zabitých).
func _zone_base(id: StringName) -> float:
	if not (graph["zones"] as Dictionary).has(id):
		return 0.0
	var poly: PackedVector2Array = graph["zones"][id]["polygon"]
	var area: float = ZoneGraph.polygon_area(poly)
	return Model.zone_density(int(model["state"][id]), int(graph["zones"][id]["dwellings"]), area, _p) * area


## Fronta nechá v zóně podíl členů jako rezidenty (pravidlo 36): nejdřív uzly, zbytek jako čísla.
func _drop_members(zone: StringName) -> void:
	var n: int = mini(Front.drop_count(front_n, _p), front_n)
	for z in _member_nodes():
		if n <= 0:
			break
		_leave_front(z)
		n -= 1
	if n > 0:
		front_n -= n
		bonus[zone] = Front.capped_bonus(int(bonus.get(zone, 0)), n, _zone_base(zone))


func _end_front(zone: StringName) -> void:
	for z in _member_nodes():
		_leave_front(z)
	if front_n > 0:
		bonus[zone] = Front.capped_bonus(int(bonus.get(zone, 0)), front_n, _zone_base(zone))
	front_n = 0
	front_live = false


## Doplní nejvýš jednu zombie za vyhodnocení (pravidla 20–23); při plném rozpočtu uvolní místo (21).
func _refill(ppos: Vector3, max_active: int) -> void:
	if not _refill_allowed():
		return
	for id: StringName in ZoneGraph.ids(graph):
		if int(node_counts[id]) >= int(quotas[id]):
			continue
		if not Budget.can_spawn(_active_count(), max_active):
			_evict_one(ppos)
			return
		var at: Variant = _find_spawn(id, ppos)
		if at == null:
			continue
		_spawn(id, at)
		node_counts[id] = int(node_counts[id]) + 1
		return


# --- Rytmus intenzity a rozhlas ----------------------------------------------

## Vstupy intenzity ze scény: honí hráče, drží ho, je blízko (zranění zatím žádný signál nemá).
func _intensity_inputs() -> Dictionary:
	var hunted: bool = false
	var near: bool = false
	for z in pool:
		if not z.active or z.dead:
			continue
		var d: float = Actors.nearest_player_distance(get_tree(), z.global_position)
		var st: int = int(z.state)
		if d < INTENSITY_NEAR_DIST:
			near = true
		if d < INTENSITY_HUNT_DIST and (st == Brain.State.CHASE or st == Brain.State.ATTACK):
			hunted = true
	var grabbed: bool = false
	for pl in _players():
		var pp := pl as Player
		if pp != null and pp.is_grabbed():
			grabbed = true
	return {"hunted": hunted, "grabbed": grabbed, "near": near}


## Napětí (zivost_z_knih 11–14): váhy vnímajících zombií v dosahu, nejvýš `tune_aware_max_count`,
## vyhlazené. Viditelnost zombie na výsledek nemá vliv (jen stav, vzdálenost a zeď). Nic nezpětně neovlivňuje.
func _tick_tension(dt: float) -> void:
	var weights: Array[float] = []
	var space := get_viewport().world_3d.direct_space_state if get_viewport() != null else null
	for z in pool:
		if not z.active or z.dead:
			continue
		var st: int = int(z.state)
		var pl := Actors.nearest_player(get_tree(), z.global_position)
		if pl == null:
			continue
		var d: float = Actors.flat_distance(z.global_position, pl.global_position)
		if d >= tune_aware_range:
			continue
		var wall := false
		if space != null and (st == Brain.State.INVESTIGATE or st == Brain.State.SEARCH or st == Brain.State.CHASE):
			var q := PhysicsRayQueryParameters3D.create(z.global_position + Vector3(0.0, 1.5, 0.0),
				pl.global_position + Vector3(0.0, 1.5, 0.0), ZombieScript.WALL_MASK)
			wall = not space.intersect_ray(q).is_empty()
		var w := Tension.aware_weight(st, d, tune_aware_range, wall)
		if w > 0.0:
			weights.append(w)
	tension_aware = mini(weights.size(), tune_aware_max_count)
	tension = Tension.tension_step(tension, Tension.target(weights, tune_aware_max_count), dt,
		tune_tension_attack, tune_tension_release)
	if absf(tension - _tension_sent) >= 0.02:
		_tension_sent = tension
		Events.tension_changed.emit(tension)
	_tension_sec += dt
	if _tension_sec >= 1.0:
		_tension_sec -= 1.0
		Events.tension_sampled.emit(tension, tension_aware)


func _tick_intensity(dt: float) -> void:
	if Intensity.step(intensity, _intensity_inputs(), dt, _p):
		print("[šíření %.0f s] intenzita: %s" % [float(model["t"]), Intensity.phase_name(int(intensity["phase"]))])
		Events.intensity_phase_changed.emit(int(intensity["phase"]))
	_intensity_sec += dt
	if _intensity_sec >= 1.0:
		_intensity_sec -= 1.0
		Events.intensity_sampled.emit(float(intensity["intensity"]), int(intensity["phase"]))
	var player := _primary_player()
	if player != null and front_live and not _front_heard_sent \
			and Front.audible(front_distance(player.global_position), _p):
		_front_heard_sent = true
		Events.front_heard.emit()


func _player_zone() -> StringName:
	var player := _primary_player()
	if player == null:
		return &""
	return _zone_of(Vector2(player.global_position.x, player.global_position.z))


func _load_broadcast() -> void:
	var f := FileAccess.open(BROADCAST_FILE, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		_broadcast = parsed


## Veřejné hlášení události (start_a_finale.md pravidlo 12): zařadí se do fronty, počká na mezeru
## `tune_broadcast_gap_s` a zahodí jen stavová hlášení. `kind` je klíč šablony, `with_direction` doplní
## `{smer}` od hráče k místu `at` (svět, x/z) v okamžiku hlášení.
func announce(kind: String, at: Vector2 = Vector2.INF) -> void:
	_pending.append({"kind": kind, "at": at})


## Popisky míst z plánu úrovně pro `{vydejna}` / `{evakuace}`; mapa ukazuje tentýž popisek.
func set_place(key: String, label: String, at: Vector2) -> void:
	_places[key] = label
	_place_pos[key] = at


func _flush_events() -> void:
	var i: int = Broadcast.next_event(_pending, _clock, _last_said, tune_broadcast_gap_s)
	if i < 0:
		return
	var ev: Dictionary = _pending[i]
	var dir_word: String = ""
	var at: Vector2 = ev["at"]
	var player := _primary_player()
	if at != Vector2.INF and player != null:
		dir_word = Broadcast.direction_word(at - Vector2(player.global_position.x, player.global_position.z))
	var text: String = Broadcast.text_for(_broadcast, String(ev["kind"]), _pick, String(_player_zone()), dir_word, _places)
	var templates: Array = _broadcast.get(String(ev["kind"]), [])
	if text != "" and not templates.is_empty() and Broadcast.needs_places(String(templates[0]), _places):
		text = ""
	_pending.remove_at(i)
	_pick += 1
	if text == "":
		return
	_emit_said(text)
	# Mapa (0.0.10, pravidlo 17): značka místa přibude až po prvním hlášení.
	var place_key: String = {"vydej": "vydejna", "evakuace": "evakuace"}.get(String(ev["kind"]), "")
	if place_key != "" and _places.has(place_key) and _place_pos.has(place_key):
		Events.place_announced.emit(place_key, String(_places[place_key]), _place_pos[place_key])


## Veřejné hlášení při změně stavu startovní zóny (pravidlo 8, 9). Vrací true, když nahradilo stavové.
func _announce_start_zone(state: int) -> bool:
	if state == 1:
		announce("cviceni")
		if _places.has("vydejna"):
			announce("vydej", _place_pos["vydejna"])
		return true
	if state == 2 and _places.has("evakuace"):
		announce("evakuace", _place_pos["evakuace"])
		return true
	return false


func _say(kind: String, dir_word: String = "") -> void:
	var text: String = Broadcast.text_for(_broadcast, kind, _pick, String(_player_zone()), dir_word)
	_pick += 1
	if text == "":
		return
	if _silent:
		return
	_emit_said(text)


## Ztlumí rozhlas do konce běhu a zahodí čekající hlášení (odjezd evakuace).
func mute() -> void:
	muted = true
	_pending.clear()


func _emit_said(text: String) -> void:
	if muted:
		return
	_last_said = _clock
	print("[rozhlas] %s" % text)
	Events.broadcast_said.emit(text)
	_show_caption(text)


## Rozhlas mluví jen při změně stavu zóny hráče, nejvýš jednou za `tune_broadcast_gap_s` (pravidlo 17).
## Dech v mikrofonu padlé zóny jen jednou za běh (pravidlo 15), mimo odstup.
func _on_zone_state(zone: StringName, state: int) -> void:
	if zone == start_zone and _announce_start_zone(state):
		return
	if zone != _player_zone():
		return
	if not _pending.is_empty():
		return  # hlášení události má přednost, stavové se při kolizi zahodí (pravidlo 12)
	var kind: String = Broadcast.kind_for_state(state)
	if kind == "":
		return
	if kind == "fallen":
		if _said_fallen:
			return
		_said_fallen = true
		_say(kind)
		return
	if Broadcast.can_say(_clock, _last_said, tune_broadcast_gap_s):
		_say(kind)


## Rozhlas ohlásí, odkud fronta jde (pravidlo 16), když se hráč nenachází v padlé zóně.
func _announce_front() -> void:
	var player := _primary_player()
	if player == null or not _pending.is_empty() or not Broadcast.can_say(_clock, _last_said, tune_broadcast_gap_s):
		return
	if int(model["state"][_player_zone()]) >= 3:
		return
	var head: Vector2 = _front_head()
	var v := Vector2(head.x - player.global_position.x, head.y - player.global_position.z)
	_say("front", Broadcast.direction_word(v))


func _show_caption(text: String) -> void:
	_caption.text = text
	_caption.visible = true
	_caption_left = CAPTION_SECONDS


## Místo pro krok doplňování (rytmus intenzity ho v kroku 4 omezuje).
func _refill_allowed() -> bool:
	var player := _primary_player()
	var near: bool = player != null and Front.warns(front_distance(player.global_position), _p)
	return Intensity.allow_refill(intensity, near)


## Nejvzdálenější rezident, kterého hráč nevidí, se vrátí do čísel (pravidlo 21).
func _evict_one(ppos: Vector3) -> void:
	var nodes: Array = []
	var refs: Array[Zombie] = []
	for z in pool:
		if not _is_active_node(z):
			continue
		var kind: int = Budget.Kind.HUNTING if HUNTING_STATES.has(z.state) else Budget.Kind.RESIDENT
		if z.front_member:
			kind = Budget.Kind.FRONT
		nodes.append({"kind": kind, "dist": Actors.flat_distance(z.global_position, ppos), "visible": _seen(z.global_position)})
		refs.append(z)
	var i: int = Budget.eviction_index(nodes)
	if i >= 0:
		_release(refs[i])


func _release(z: Zombie) -> void:
	z.front_member = false
	z.set_meta("leaving", false)
	z.slow_speed = 0.0
	z.deactivate()


func _free_slot() -> Zombie:
	for z in pool:
		if not z.active:
			return z
	return null


## Místo vzniku v zóně: dveře budov, POI zóny a okraj aktivní oblasti (pravidlo 23); nikdy volný prostor.
func _find_spawn(zone: StringName, ppos: Vector3) -> Variant:
	var cands: Array[Vector3] = []
	for n in get_tree().get_nodes_in_group("zombie_spawn"):
		if String(n.get_meta("zone_id", "")) == String(zone) \
				and not blocked_spawn_buildings.has(int(n.get_meta("building", -1))):
			cands.append((n as Node3D).global_position)
	for n in get_tree().get_nodes_in_group("wander_poi"):
		if String(n.get_meta("zone_id", "")) == String(zone):
			cands.append((n as Node3D).global_position)
	var radius: float = float(_p["tune_active_radius"])
	var map := get_world_3d().navigation_map
	var a0: float = _rng.randf() * TAU
	for i in 12:
		var ang: float = a0 + float(i) * TAU / 12.0
		var ring := ppos + Vector3(cos(ang), 0.0, sin(ang)) * radius * 0.9
		if _zone_of(Vector2(ring.x, ring.z)) != zone:
			continue
		var snapped := NavigationServer3D.map_get_closest_point(map, ring)
		if Actors.flat_distance(snapped, ring) <= NAV_SNAP:
			cands.append(snapped)
	# Fisher–Yates se seedem (deterministický výběr).
	for i in range(cands.size() - 1, 0, -1):
		var j: int = _rng.randi() % (i + 1)
		var tmp: Vector3 = cands[i]
		cands[i] = cands[j]
		cands[j] = tmp
	for c in cands:
		if Actors.flat_distance(c, ppos) <= radius and _spawn_ok(c):
			return c
	return null


func _spawn_ok(point: Vector3) -> bool:
	var cam := _camera()
	if cam != null and cam.is_position_in_frustum(point + Vector3(0.0, EYE_HEIGHT, 0.0)):
		return false
	var in_home: bool = _in_home(point)
	for pl in _players():
		var ok: bool = Budget.is_valid_spawn(point, pl.global_position, _view_dir(), VIEW_FOV_DEG,
			_has_los(pl.global_position, point), in_home, _p)
		if not ok:
			return false
	for z in pool:
		if _is_active_node(z) and Actors.flat_distance(z.global_position, point) < SPAWN_SPACING:
			return false
	return true


func _spawn(zone: StringName, at: Vector3) -> void:
	var z := _free_slot()
	if z == null:
		return
	_sync_tune(z)
	z.zone_id = String(zone)
	z.front_member = false
	z.slow_speed = float(_p["tune_slow_chase_speed"]) if Budget.is_slow(_rng.randf(), _p) else 0.0
	z.activate(at + Vector3(0.0, 0.1, 0.0), _rng.randf() * TAU, 0.0)


## Ostatní zombie přebírají `tune_*` od první (F1 ladí jen ji).
func _sync_tune(z: Zombie) -> void:
	if pool.is_empty() or z == pool[0]:
		return
	for prop: Dictionary in pool[0].get_property_list():
		var n: String = prop["name"]
		if n.begins_with("tune_"):
			z.set(n, pool[0].get(n))


func _on_zombie_killed(killed_node: Node3D, _attacker: Node3D) -> void:
	var zombie := killed_node as Zombie
	if zombie != null and pool.has(zombie):
		if zombie.front_member:
			front_n = maxi(0, front_n - 1)
			zombie.clear_front()
		var zid := StringName(String(zombie.zone_id))
		killed[zid] = int(killed.get(zid, 0)) + 1


# --- F3: zóny a rozpočet -----------------------------------------------------

## Plochy zón pro F3 (po každém novém grafu; staré se zahodí).
func _build_zone_planes() -> void:
	if _planes_root != null:
		remove_child(_planes_root)
		_planes_root.queue_free()
	_planes_root = Node3D.new()
	_planes_root.name = "ZonePlanes"
	add_child(_planes_root)
	_zone_planes.clear()
	for id: StringName in ZoneGraph.ids(graph):
		var poly: PackedVector2Array = graph["zones"][id]["polygon"]
		var rect := Rect2(poly[0], Vector2.ZERO)
		for pt in poly:
			rect = rect.expand(pt)
		var mesh := PlaneMesh.new()
		mesh.size = rect.size - Vector2(0.6, 0.6)
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = STATE_COLORS[0]
		var mi := MeshInstance3D.new()
		mi.name = "ZonePlane_%s" % id
		mi.mesh = mesh
		mi.material_override = mat
		mi.position = Vector3(rect.get_center().x, 0.06, rect.get_center().y)
		mi.visible = _overlay_on
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_planes_root.add_child(mi)
		_zone_planes[id] = mi


func _build_overlay() -> void:
	_head_marker = MeshInstance3D.new()
	_head_marker.name = "FrontHead"
	var box := BoxMesh.new()
	box.size = Vector3(1.5, 4.0, 1.5)
	var hmat := StandardMaterial3D.new()
	hmat.albedo_color = Color(1.0, 0.1, 0.1, 0.7)
	hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_head_marker.mesh = box
	_head_marker.material_override = hmat
	_head_marker.visible = false
	add_child(_head_marker)
	# Kotva (modrý sloup) a trasa hlavy (žlutá čára) pro F3 (pravidlo 58).
	_anchor_marker = MeshInstance3D.new()
	_anchor_marker.name = "FrontAnchor"
	var abox := BoxMesh.new()
	abox.size = Vector3(1.0, 6.0, 1.0)
	var amat := hmat.duplicate() as StandardMaterial3D
	amat.albedo_color = Color(0.2, 0.5, 1.0, 0.8)
	_anchor_marker.mesh = abox
	_anchor_marker.material_override = amat
	_anchor_marker.visible = false
	add_child(_anchor_marker)
	_route_line = MeshInstance3D.new()
	_route_line.name = "FrontRoute"
	_route_line.mesh = ImmediateMesh.new()
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color(1.0, 0.85, 0.1)
	rmat.no_depth_test = true
	_route_line.material_override = rmat
	_route_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_route_line)
	var cap_layer := CanvasLayer.new()
	cap_layer.layer = 20
	add_child(cap_layer)
	_caption = Label.new()
	_caption.visible = false
	_caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_caption.offset_top = -90.0
	_caption.offset_left = -360.0
	_caption.offset_right = 360.0
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.add_theme_color_override("font_outline_color", Color.BLACK)
	_caption.add_theme_constant_override("outline_size", 6)
	cap_layer.add_child(_caption)
	_layer = CanvasLayer.new()
	_layer.visible = false
	add_child(_layer)
	_label = Label.new()
	_label.position = Vector2(16.0, 120.0)
	_label.add_theme_color_override("font_color", Color.WHITE)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	_layer.add_child(_label)


func _set_overlay(on: bool) -> void:
	_overlay_on = on
	_layer.visible = on
	for id: StringName in _zone_planes:
		(_zone_planes[id] as Node3D).visible = on
	if not on:
		_head_marker.visible = false
		_anchor_marker.visible = false
		_route_line.visible = false
	if on:
		_update_overlay()


func _update_overlay() -> void:
	if model.is_empty():
		return
	for id: StringName in _zone_planes:
		var mat := ((_zone_planes[id] as MeshInstance3D).material_override as StandardMaterial3D)
		mat.albedo_color = STATE_COLORS[int(model["state"][id])]
	_label.text = summary_text() + _utility_text()
	var live: bool = front_live and not (model["front"] as Dictionary).is_empty() \
		and int(model["front"]["phase"]) == Front.Phase.MOVE
	_head_marker.visible = live
	if live:
		var h: Vector2 = _front_head()
		_head_marker.position = Vector3(h.x, 2.0, h.y)
	_anchor_marker.visible = model.has("anchor")
	if model.has("anchor"):
		var a: Vector2 = model["anchor"]
		_anchor_marker.position = Vector3(a.x, 3.0, a.y)
	var lines := _route_line.mesh as ImmediateMesh
	lines.clear_surfaces()
	_route_line.visible = live
	if live:
		var route: PackedVector2Array = model["front"]["route"]
		var seg: int = int(model["front"]["seg"])
		var pts := PackedVector2Array([_front_head()])
		pts.append_array(route.slice(seg + 1))
		if pts.size() >= 2:
			lines.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
			for pt: Vector2 in pts:
				lines.surface_add_vertex(Vector3(pt.x, 0.6, pt.y))
			lines.surface_end()


## Řádky F3 o proudu a vodě (0.0.9b), prázdné bez `UtilityDirector`.
func _utility_text() -> String:
	var u := get_tree().get_first_node_in_group("utility_director")
	return "\n" + String(u.call("overlay_text")) if u != null else ""


## Text pro F3: zóny (stav, p, cíl / kvóta / uzly) a rozpočet.
static func _m_text(d: float) -> String:
	return "–" if d == INF else "%.0f m" % d


func summary_text() -> String:
	var lines: PackedStringArray = []
	lines.append("šíření t=%.0f s, seed %d, zdroj %s" % [float(model["t"]), seed_value, model["source"]])
	for id: StringName in ZoneGraph.ids(graph):
		var mark := "*" if id == start_zone else " "
		lines.append("%s%s %-9s p %3d %%  f %.2f  číslo %d  kvóta %d  uzlů %d" % [mark, id,
			STATE_NAMES[int(model["state"][id])], int(roundf(float(model["p"][id]) * 100.0)),
			float(zone_fs.get(id, 1.0)), int(targets.get(id, 0)), int(quotas.get(id, 0)), int(node_counts.get(id, 0))])
	if front_live and not (model["front"] as Dictionary).is_empty():
		var fr: Dictionary = model["front"]
		var h: Vector2 = fr["head"]
		var dir: Vector2 = fr["dir"]
		var pl := _primary_player()
		lines.append("fronta %s → %s  hlava (%.0f, %.0f) směr (%.1f, %.1f)  členů %d, uzlů %d%s" % [fr["from"], fr["to"],
			h.x, h.y, dir.x, dir.y, front_n, _member_nodes().size(),
			("  %.0f m od hráče" % front_distance(pl.global_position)) if pl != null else ""])
		var anchor_text: String = "kotva (%.0f, %.0f)" % [model["anchor"].x, model["anchor"].y] if model.has("anchor") else "kotva –"
		lines.append("%s, zóna hráče %s, domov %s, %s" % [anchor_text, model.get("player_zone", &""), home_zone,
			"prošla kolem" if bool(model.get("passed", false)) else ("v ulici" if bool(model.get("at_street", false)) else "míří k hráči")])
	elif not (model["front"] as Dictionary).is_empty():
		lines.append("fronta se sbírá (%.0f s)" % float(model["front"]["gather_left"]))
	lines.append("intenzita %.2f, fáze %s%s" % [float(intensity["intensity"]), Intensity.phase_name(int(intensity["phase"])),
		(", oddech %.0f s" % float(intensity["relax_left"])) if int(intensity["phase"]) == Intensity.Phase.RELAX else ""])
	lines.append("napětí %.2f (vnímá %d)" % [tension, tension_aware])
	lines.append("rozpočet %d / %d" % [_active_count(), tune_max_active])
	var avg := Stats.averages(stats)
	var avg_parts: PackedStringArray = []
	for st: int in avg:
		avg_parts.append("%s %.1f" % [STATE_NAMES[st] if st < STATE_NAMES.size() else str(st), float(avg[st])])
	lines.append("v kruhu 50 m průměrně: %s  |  nejblíž hlava %s, člen %s" % [", ".join(avg_parts) if not avg_parts.is_empty() else "–",
		_m_text(float(stats["head_min"])), _m_text(float(stats["member_min"]))])
	return "\n".join(lines)
