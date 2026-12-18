class_name DayNight
extends Node
## Uzel dne a noci (docs/design/den_noc.md): drží čas hry, vysílá `Events.day_phase_changed` a
## `Events.daylight_changed` a řídí světla jen změnou hodnot (pravidlo 9): `DirectionalLight3D`, ambient (u oblohy
## barvy oblohy), pozadí a mlhu. Žádný postprocess, shader ani nové stíny. Bez uzlu (nebo mimo šíření, `auto_run`
## false) je stále den a scény fungují jako dřív. Čistá pravidla jsou v `DayClock`.
## Čas jde s šířením (pravidlo 6): čte `tune_spread_speed` z ředitele a při skoku jeho modelu (F6) čas dožene.

const Clock := preload("res://scripts/daynight/day_clock.gd")

## Největší skok času modelu šíření bez posunu hodin za jeden snímek (s); víc znamená F6 přetočení.
const MODEL_JUMP: float = 3.0
## Nejčastější vysílání `daylight_changed` (s) a nejmenší změna.
const EMIT_INTERVAL: float = 0.1
const EMIT_STEP: float = 0.01

@export var director_path: NodePath
@export var sun_path: NodePath = ^"../Sun"
@export var environment_path: NodePath = ^"../WorldEnvironment"
## Běží čas hned od začátku? Mimo šíření false: aréna zůstává ve dne, dokud neskočíš (F6).
@export var auto_run: bool = true
## Začít s baterkou u sebe (bot, ladění); jinak ji hráč najde jako předmět v domově.
@export var start_with_flashlight: bool = false

# Hodiny (kap. 4): hlavní tři nahoře.
@export_range(300.0, 1200.0, 10.0) var tune_dusk_start_s: float = 600.0
@export_range(0.3, 1.0, 0.05) var tune_night_view_factor: float = 0.6
@export_range(0.0, 1.0, 0.05) var tune_conceal_effect: float = 0.8
@export_range(30.0, 300.0, 5.0) var tune_dusk_len_s: float = 120.0
@export_range(120.0, 480.0, 10.0) var tune_night_len_s: float = 240.0
@export_range(30.0, 300.0, 5.0) var tune_dawn_len_s: float = 180.0
@export_range(0, 1, 1) var tune_clock_follows_spread: int = 1
@export_range(0.0, 1200.0, 10.0) var tune_clock_start_s: float = 0.0
# Vzhled.
@export var tune_night_light_color: Color = Color("3A4660")
@export var tune_night_ambient_color: Color = Color("2C3650")
@export_range(0.15, 0.6, 0.01) var tune_night_min_luma: float = 0.28
@export var tune_dusk_warm_color: Color = Color("B8774A")
@export_range(2.0, 10.0, 0.5) var tune_lamp_pool_radius: float = 5.0
# Skrytost a aktivita.
@export_range(0.0, 0.6, 0.01) var tune_conceal_dark: float = 0.35
@export_range(0.0, 0.4, 0.01) var tune_conceal_still: float = 0.2
@export_range(1.0, 1.6, 0.01) var tune_night_wander_speed: float = 1.25
@export_range(0.2, 1.0, 0.01) var tune_night_pause: float = 0.5

## Čas hry (s) a poslední vyslané hodnoty.
const STILL_SPEED: float = 0.3

var game_time: float = 0.0
var daylight: float = 1.0
var current_phase: int = DayClock.Phase.DAY

var _running: bool = true
var _director: SpreadDirector = null
var _last_model_t: float = 0.0
var _emit_clock: float = 0.0
var _emitted_daylight: float = 1.0
var _sun: DirectionalLight3D = null
var _env: Environment = null
var _sky_mat: ProceduralSkyMaterial = null
var _base: Dictionary = {}


func _enter_tree() -> void:
	add_to_group("tunable")
	add_to_group("day_night")


func _ready() -> void:
	_director = get_node_or_null(director_path) as SpreadDirector
	_running = auto_run
	game_time = tune_clock_start_s
	_capture_base()
	_update_all(true)
	_place_props.call_deferred()


## Greybox rekvizity noci: baterka (předmět v domově, nebo rovnou u hráče), lampy a okno poblíž domova. Bez domova
## (aréna) se staví jen baterka. Loot z 0.0.6 pak předmět nahradí (úkol).
func _place_props() -> void:
	var players := get_tree().get_nodes_in_group("player")
	var homes := get_tree().get_nodes_in_group("safe_home")
	if start_with_flashlight:
		for n in players:
			var pl := n as Player
			if pl != null:
				pl.give_flashlight()
	var scene_root := get_parent()
	if scene_root == null:
		return
	if homes.is_empty():
		return
	var home := homes[0] as Node3D
	var rect: Rect2 = home.get_meta("rect", Rect2(home.global_position.x - 6.0, home.global_position.z - 6.0, 12.0, 12.0))
	var c := Vector3(rect.get_center().x, 0.0, rect.get_center().y)
	if not start_with_flashlight:
		scene_root.add_child(LightProps.make_pickup(c + Vector3(1.0, 0.0, 1.0)))
	var props := Node3D.new()
	props.name = "NocniRekvizity"
	scene_root.add_child(props)
	props.add_child(LightProps.make_window(Vector3(rect.position.x + 1.0, 0.0, c.z), PI * 0.5))
	props.add_child(LightProps.make_lamp(Vector3(rect.position.x - 2.0, 0.0, rect.position.y - 2.0), tune_lamp_pool_radius))
	props.add_child(LightProps.make_lamp(Vector3(rect.end.x + 2.0, 0.0, rect.end.y + 2.0), tune_lamp_pool_radius))


func _exit_tree() -> void:
	Events.daylight = 1.0


func _physics_process(delta: float) -> void:
	if _running:
		game_time += delta * _speed_mult(delta)
	_update_all(false, delta)
	_update_players()


## Násobič rychlosti hodin: šíření (pravidlo 6) a skok modelu při přetočení F6.
func _speed_mult(delta: float) -> float:
	var speed := 1.0
	if _director != null:
		speed = float(_director.tune_spread_speed) if tune_clock_follows_spread == 1 else 1.0
		var model: Variant = _director.model
		if model is Dictionary and not (model as Dictionary).is_empty():
			var mt := float((model as Dictionary).get("t", 0.0))
			var d := mt - _last_model_t
			_last_model_t = mt
			if d < 0.0:
				# Nový běh šíření: hodiny zpátky na začátek.
				game_time = tune_clock_start_s
			elif d > MODEL_JUMP and delta > 0.0:
				# Přetočení (F6): hodiny dostihnou model.
				return d * speed / delta
	return speed


func _params() -> Dictionary:
	return {"dusk_start": tune_dusk_start_s, "dusk_len": tune_dusk_len_s, "night_len": tune_night_len_s,
		"dawn_len": tune_dawn_len_s}


## Skok do začátku fáze (F6, pravidlo 8): stejný stav jako při běžném přechodu, signály se vyšlou hned.
func jump_to(phase: int) -> void:
	game_time = Clock.phase_start(phase, _params())
	_running = true
	if _director != null:
		var model: Variant = _director.model
		if model is Dictionary and not (model as Dictionary).is_empty():
			_last_model_t = float((model as Dictionary).get("t", 0.0))
	_update_all(true)


## Hodiny na začátek (nový běh scénáře).
func reset_clock() -> void:
	game_time = tune_clock_start_s
	_running = auto_run
	_last_model_t = 0.0
	_update_all(true)


func _update_all(force: bool, delta: float = 0.0) -> void:
	var p := _params()
	var d := Clock.daylight(game_time, p)
	var ph := Clock.phase(game_time, p)
	var changed_phase := ph != current_phase
	daylight = d
	current_phase = ph
	_emit_clock += delta
	if force or absf(d - _emitted_daylight) >= EMIT_STEP and _emit_clock >= EMIT_INTERVAL:
		_emitted_daylight = d
		_emit_clock = 0.0
		Events.daylight = d
		_apply_lighting(d, ph)
		Events.daylight_changed.emit(d)
	if changed_phase or force:
		if changed_phase:
			Events.day_phase_changed.emit(ph)


# --- Ztmavení (pravidla 9–13) -----------------------------------------------

func _capture_base() -> void:
	_sun = get_node_or_null(sun_path) as DirectionalLight3D
	var we := get_node_or_null(environment_path) as WorldEnvironment
	if we != null and we.environment != null:
		# Prostředek scény je sdílený mezi načteními scény, upravuje se jen kopie.
		_env = we.environment.duplicate() as Environment
		we.environment = _env
		_base["bg_mode"] = _env.background_mode
		_base["bg_color"] = _env.background_color
		_base["amb_source"] = _env.ambient_light_source
		_base["amb_color"] = _env.ambient_light_color
		_base["amb_energy"] = _env.ambient_light_energy
		_base["fog_color"] = _env.fog_light_color
		if _env.sky != null and _env.sky.sky_material is ProceduralSkyMaterial:
			_env.sky = _env.sky.duplicate() as Sky
			_sky_mat = _env.sky.sky_material.duplicate() as ProceduralSkyMaterial
			_env.sky.sky_material = _sky_mat
			_base["sky_top"] = _sky_mat.sky_top_color
			_base["sky_horizon"] = _sky_mat.sky_horizon_color
			_base["ground_horizon"] = _sky_mat.ground_horizon_color
			_base["ground_bottom"] = _sky_mat.ground_bottom_color
	if _sun != null:
		_base["sun_color"] = _sun.light_color
		_base["sun_energy"] = _sun.light_energy


func _apply_lighting(d: float, ph: int) -> void:
	var n := Clock.night(d)
	var warm := Clock.warm_weight(d, ph)
	var factor := Clock.energy_factor(d, tune_night_light_color, tune_night_min_luma)
	if _sun != null and _base.has("sun_color"):
		_sun.light_color = Clock.light_color(_base["sun_color"], tune_night_light_color, d, warm, tune_dusk_warm_color)
		_sun.light_energy = float(_base["sun_energy"]) * factor
	if _env == null:
		return
	_env.ambient_light_color = Clock.light_color(_base["amb_color"], tune_night_ambient_color, d, warm,
		tune_dusk_warm_color)
	_env.ambient_light_energy = float(_base["amb_energy"]) * factor
	var sky_night := tune_night_ambient_color
	if _sky_mat != null:
		_sky_mat.sky_top_color = (_base["sky_top"] as Color).lerp(sky_night, n)
		_sky_mat.sky_horizon_color = (_base["sky_horizon"] as Color).lerp(sky_night.lightened(0.15), n).lerp(
			tune_dusk_warm_color, warm * 0.5)
		_sky_mat.ground_horizon_color = (_base["ground_horizon"] as Color).lerp(sky_night, n)
		_sky_mat.ground_bottom_color = (_base["ground_bottom"] as Color).lerp(sky_night.darkened(0.2), n)
	if int(_base["bg_mode"]) == Environment.BG_COLOR:
		_env.background_color = (_base["bg_color"] as Color).lerp(sky_night, n)
	_env.fog_light_color = (_base["fog_color"] as Color).lerp(sky_night.lightened(0.1), n)


## Text pro F3 (pravidlo 31).
func debug_text(player: Node = null) -> String:
	var text := "%s  t=%.0f s  daylight %.2f  dosah ×%.2f  aktivita %.2f" % [Clock.phase_name(current_phase), game_time,
		daylight, view_factor(), Clock.night(daylight)]
	var pl := player as Player
	if pl != null:
		text += "  skrytost c=%.2f%s" % [pl.concealment, "  VE SVĚTLE" if pl.lit else ""]
	return text


## Je bod v osvětlené oblasti (pravidlo 15)? Zdroje světla: uzly ve skupině `light_source` s meta `light_radius`
## (kaluž lampy, okno) a baterky hráčů (krok 3 přidá kužel). Ve dne se neptá nikdo, násobič je 1.
func is_lit(pos: Vector3) -> bool:
	for n in get_tree().get_nodes_in_group("light_source"):
		var src := n as Node3D
		if src == null or not src.visible or not src.has_meta("light_radius"):
			continue
		var r := float(src.get_meta("light_radius"))
		if r > 0.0 and DayClock.in_pool(src.global_position, pos, r):
			return true
	for n in get_tree().get_nodes_in_group("flashlight"):
		var fl := n as Flashlight
		if fl != null and fl.lights(pos):
			return true
	return false


## Úkryt (skupina `hide_spot`, meta `concealment`) do 1 m od bodu: nejvyšší hodnota, jinak 0.
func _hide_spot_value(pos: Vector3) -> float:
	var best := 0.0
	for n in get_tree().get_nodes_in_group("hide_spot"):
		var spot := n as Node3D
		if spot == null:
			continue
		var dist := Vector2(spot.global_position.x - pos.x, spot.global_position.z - pos.z).length()
		best = maxf(best, DayClock.with_hide_spot(0.0, float(spot.get_meta("concealment", 0.8)), dist))
	return best


## Skrytost a násobiče dosahu pro každého hráče (pravidla 14–20); co-op friendly, hráč není singleton.
func _update_players() -> void:
	var factor := view_factor()
	var cp := {"conceal_dark": tune_conceal_dark, "conceal_still": tune_conceal_still}
	for n in get_tree().get_nodes_in_group("player"):
		var pl := n as Player
		if pl == null:
			continue
		var lit := daylight < 1.0 and is_lit(pl.global_position)
		var still := pl.velocity.length() < STILL_SPEED or pl.is_sneaking()
		var c := DayClock.conceal(daylight, still, lit, cp)
		if daylight < 1.0:
			c = maxf(c, _hide_spot_value(pl.global_position) * Clock.night(daylight))
		pl.view_factor = factor
		pl.lit = lit
		pl.concealment = c
		pl.sight_factor = DayClock.sight_factor(c, tune_conceal_effect)


## Násobič dosahu hráčova zraku na postavy ve tmě (zatím jen pro F3; krok 2 ho napojí na Smysly).
func view_factor() -> float:
	return lerpf(1.0, tune_night_view_factor, Clock.night(daylight))
