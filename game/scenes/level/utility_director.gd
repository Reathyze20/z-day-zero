class_name UtilityDirector
extends Node
## Proud a voda ve hře (0.0.9b, docs/design/proud_a_voda.md). Tenký uzel: tiká se `SpreadDirector`, z jeho modelu
## počítá `UtilityState` a vysílá `Events.power_phase_changed` a `Events.water_changed`. Žádné pravidlo tu nevzniká,
## všechno je v `UtilityState`. Uzel je ve skupinách `tunable` a `utility_director`.

const Cue := preload("res://scenes/utility/utility_cue.gd")
const Light := preload("res://scenes/utility/utility_light.gd")
const Util := preload("res://scripts/spread/utility_state.gd")
const Gen := preload("res://scripts/spread/generator_logic.gd")
const Generator := preload("res://scenes/utility/utility_generator.gd")
## Kolik pater se hlídá (přízemí + 4, kap. 7 specifikace).
const FLOORS: int = 5
const CHECK_INTERVAL: float = 0.25
## Jak dlouho bliká proud před vynuceným výpadkem (scénář F6 „Proud padá“, `schedule_blackout`).
const FORCED_FLICKER_S: float = 8.0
const PHASE_NAMES: PackedStringArray = ["svítí", "bliká", "vypnuto"]

@export var director_path: NodePath
@export_range(0.5, 0.9, 0.01) var tune_power_flicker_p: float = 0.75
@export_range(0.0, 180.0, 5.0) var tune_power_off_delay_s: float = 60.0
@export_range(10.0, 60.0, 1.0) var tune_flicker_interval_s: float = 25.0
@export_range(0.0, 600.0, 10.0) var tune_water_reserve_s: float = 240.0
@export_range(0.0, 150.0, 5.0) var tune_water_floor_loss_s: float = 60.0
@export_range(5.0, 40.0, 1.0) var tune_water_warn_s: float = 15.0
@export_range(1.0, 6.0, 0.1) var tune_drip_interval_s: float = 2.5
@export_range(90.0, 600.0, 10.0) var tune_gen_fuel_s: float = 240.0
@export_range(1.0, 6.0, 0.1) var tune_gen_refuel_time: float = 3.0
@export_range(0.0, 10.0, 0.5) var tune_refuel_noise: float = 3.0
@export_range(0.5, 4.0, 0.1) var tune_gen_start_s: float = 2.0
@export_range(0.0, 2.0, 0.1) var tune_gen_stop_s: float = 0.5
@export_range(12.0, 40.0, 1.0) var tune_gen_start_noise: float = 28.0
@export_range(8.0, 35.0, 1.0) var tune_gen_noise: float = 20.0
@export_range(0.5, 3.0, 0.1) var tune_gen_noise_interval_s: float = 1.2
@export_range(0.5, 4.0, 0.1) var tune_curtain_cover_s: float = 1.5
@export_range(0.0, 1.0, 0.05) var tune_curtain_uncover_s: float = 0.2
@export_range(0.0, 4.0, 0.5) var tune_curtain_noise: float = 1.0

var _spread: Node
var _phases: Dictionary = {}
var _water: Dictionary = {}
var _flicker_since: Dictionary = {}
var _acc: float = 0.0
var _seed_salt: int = 0
## Hodiny uzlu (s) a naplánovaný vynucený výpadek bez šíření (INF = žádný). Jen pro scénář F6 v bytě.
var _clock: float = 0.0
var _forced_off_at: float = INF


func _enter_tree() -> void:
	add_to_group("tunable")
	add_to_group("utility_director")


func _ready() -> void:
	_spread = get_node_or_null(director_path)
	set_physics_process(true)
	var cue := Cue.new()
	cue.name = "UtilityCue"
	add_child(cue)


func params() -> Dictionary:
	var p := Util.default_params()
	for key: String in p.keys():
		p[key] = float(get(key))
	return p


## Ladění agregátu (kap. 4) pro `GeneratorLogic`.
func gen_params() -> Dictionary:
	var p := Gen.default_params()
	for key: String in p.keys():
		p[key] = float(get(key))
	return p


## Ladění závěsu (kap. 9): cover, uncover, noise.
func curtain_params() -> Dictionary:
	return {"cover_s": tune_curtain_cover_s, "uncover_s": tune_curtain_uncover_s, "noise": tune_curtain_noise}


## Scénář F6 „Proud padá“: za `seconds` s zhasne síť všude (zóna &"" bez šíření), posledních `FORCED_FLICKER_S` s bliká.
## Řadí se přes `UtilityState.forced_phase`; model šíření se k tomu nepoužívá.
func schedule_blackout(seconds: float) -> void:
	_forced_off_at = _clock + seconds
	_phases.erase(&"")
	_flicker_since.erase(&"")


## Zbývá do vynuceného výpadku (s), INF bez naplánovaného.
func blackout_left() -> float:
	return _forced_off_at - _clock if _forced_off_at != INF else INF


## Napájí bod (x, z) běžící agregát (pravidlo 25: budova domova)?
func generator_powers(pos: Vector3) -> bool:
	for n in get_tree().get_nodes_in_group("generator"):
		if n.has_method("powers_at") and bool(n.call("powers_at", pos)):
			return true
	return false


## Je v bodě proud: síť v zóně bodu, nebo běžící agregát domova (pravidla 18, 25)?
func has_power_at(pos: Vector3) -> bool:
	return has_grid_power(zone_at(pos)) or generator_powers(pos)


## Je model šíření připravený?
func is_ready() -> bool:
	return _spread != null and not (_spread.get("model") as Dictionary).is_empty()


## Čas běhu (s) podle modelu šíření, bez něj hodiny uzlu (vynucený výpadek).
func run_time() -> float:
	return float(_spread.get("model")["t"]) if is_ready() else _clock


func ctx() -> Dictionary:
	if not is_ready():
		return {}
	return {"model": _spread.get("model"), "graph": _spread.get("graph"), "params": params()}


## Zóna bodu (x, z) nebo &"" bez šíření.
func zone_at(pos: Vector3) -> StringName:
	if _spread == null or (_spread.get("graph") as Dictionary).is_empty():
		return &""
	return _spread.call("zone_at", Vector2(pos.x, pos.z))


func phase(zone: StringName) -> int:
	if _forced_off_at != INF and zone == &"":
		return Util.forced_phase(_clock, _forced_off_at, FORCED_FLICKER_S)
	if not is_ready() or not (_spread.get("model")["state"] as Dictionary).has(zone):
		return Util.Phase.ON
	var c := ctx()
	return Util.power_phase(c["model"], c["graph"], zone, c["params"])


## Je v zóně proud (síť, ne agregát)? Bliká = ještě je.
func has_grid_power(zone: StringName) -> bool:
	return phase(zone) != Util.Phase.OFF


func water_on(zone: StringName, floor_index: int) -> bool:
	if not is_ready() or not (_spread.get("model")["state"] as Dictionary).has(zone):
		return true
	var c := ctx()
	return Util.water_on(c["model"], c["graph"], zone, floor_index, c["params"])


func water_warning(zone: StringName, floor_index: int) -> bool:
	if not is_ready() or not (_spread.get("model")["state"] as Dictionary).has(zone):
		return false
	var c := ctx()
	return Util.water_warning(c["model"], c["graph"], zone, floor_index, c["params"])


## Je světlo zóny teď zhasnuté bliknutím? Čas se počítá od chvíle, kdy ředitel poprvé viděl blikání.
func blink_dark(zone: StringName) -> bool:
	if phase(zone) != Util.Phase.FLICKER or not _flicker_since.has(zone):
		return false
	return Util.blink_dark(_zone_salt(zone), run_time() - float(_flicker_since[zone]), tune_flicker_interval_s)


func _zone_salt(zone: StringName) -> int:
	return hash([_seed_salt, String(zone)])


func _physics_process(delta: float) -> void:
	_clock += delta
	_acc += delta
	if _acc < CHECK_INTERVAL:
		return
	_acc = 0.0
	if _forced_off_at != INF:
		_tick_forced()
	if not is_ready():
		return
	var model: Dictionary = _spread.get("model")
	_seed_salt = int(model["seed"])
	_spawn_home_lights()
	_spawn_home_generators()
	var c := ctx()
	for zone: StringName in model["state"]:
		var ph: int = Util.power_phase(model, c["graph"], zone, c["params"])
		var old: int = int(_phases.get(zone, Util.Phase.ON))
		if ph != old:
			_phases[zone] = ph
			if ph == Util.Phase.FLICKER:
				_flicker_since[zone] = float(model["t"])
			elif ph == Util.Phase.ON:
				_flicker_since.erase(zone)
			Events.power_phase_changed.emit(zone, ph)
		for f in FLOORS:
			var key := "%s|%d" % [zone, f]
			var on: bool = Util.water_on(model, c["graph"], zone, f, c["params"])
			if on != bool(_water.get(key, true)):
				_water[key] = on
				Events.water_changed.emit(zone, f, on)


## Vynucený výpadek: změna fáze zóny &"" se ohlásí jako u šíření; domov dostane světlo a agregát i bez modelu.
func _tick_forced() -> void:
	_spawn_home_lights()
	_spawn_home_generators()
	var ph := Util.forced_phase(_clock, _forced_off_at, FORCED_FLICKER_S)
	var old: int = int(_phases.get(&"", Util.Phase.ON))
	if ph == old:
		return
	_phases[&""] = ph
	if ph == Util.Phase.FLICKER:
		_flicker_since[&""] = _clock
	Events.power_phase_changed.emit(&"", ph)


## Řádky F3 (pravidlo 16): `grid_p`, fáze a `power_off_at` zóny hráče, vyschnutí vody po patrech.
func overlay_text() -> String:
	if not is_ready():
		return ""
	var model: Dictionary = _spread.get("model")
	var zone: StringName = StringName(model.get("player_zone", &""))
	if not (model["state"] as Dictionary).has(zone):
		return ""
	var c := ctx()
	var off: float = Util.power_off_at(model, c["graph"], zone, c["params"])
	var lines: PackedStringArray = []
	lines.append("proud %s: grid_p %.2f, %s, OFF v %s" % [zone, Util.grid_p(model, c["graph"], zone),
		PHASE_NAMES[Util.power_phase(model, c["graph"], zone, c["params"])], _t_text(off)])
	var water := PackedStringArray()
	for f in FLOORS:
		water.append("%d: %s" % [f, _t_text(Util.water_off_at(model, c["graph"], zone, f, c["params"]))])
	lines.append("voda vyschne po patrech  " + "  ".join(water))
	return "\n".join(lines)


static func _t_text(t: float) -> String:
	return "–" if t == INF else "%d s" % roundi(t)


## Stropní světlo s vypínačem v každém domově (`safe_home`), zatím jedno na domov (greybox, pravidlo 18).
func _spawn_home_lights() -> void:
	for n in get_tree().get_nodes_in_group("safe_home"):
		var home := n as Node3D
		if home == null or home.has_meta("utility_light"):
			continue
		home.set_meta("utility_light", true)
		var light := Light.new()
		light.name = "UtilityLight"
		light.zone = zone_at(home.global_position)
		if home.has_meta("door"):
			var door: Vector2 = home.get_meta("door")
			light.switch_position = Vector3(door.x, 0.0, door.y)
		add_child(light)
		light.global_position = Vector3(home.global_position.x, 0.0, home.global_position.z)


## Pevný agregát v každém domově (pravidlo 21), greybox kvádr na místě ze seedu.
func _spawn_home_generators() -> void:
	for n in get_tree().get_nodes_in_group("safe_home"):
		var home := n as Node3D
		if home == null or home.has_meta("utility_generator"):
			continue
		home.set_meta("utility_generator", true)
		var rect: Rect2 = home.get_meta("rect") if home.has_meta("rect") else Rect2(home.global_position.x - 4.0,
			home.global_position.z - 4.0, 8.0, 8.0)
		var door: Vector2 = home.get_meta("door") if home.has_meta("door") else rect.get_center()
		var at := Gen.spot(rect, door, _seed_salt)
		var gen := Generator.new()
		gen.name = "UtilityGenerator"
		gen.power_rect = rect
		add_child(gen)
		gen.global_position = Vector3(at.x, 0.0, at.y)
