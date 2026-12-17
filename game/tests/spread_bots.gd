extends SceneTree
## Boti plochy šíření (0.0.9a, sireni.md kap. 7). Není to unit test (nezačíná `test_`). Spouští `tools/spread_bots.py`:
##   godot --headless --fixed-fps 60 --path game -s res://tests/spread_bots.gd -- --bot=B1 --seed=1
## B1 přečkává uvnitř domova od 4. minuty, B2 hlukem odláká členy fronty, B3 běží proti frontě a měří čas
## simulace, B4 jen pozoruje (milníky osy). Výstup: řádek `[bot] {json}` s výsledkem. Rychlost šíření je 2,0.
## Bot B1 stojí v domově, ne za „zavřenými dveřmi“: dveře v plochě nejdou zavřít (greybox).
## `--scene=city`: město se šířením (pilot, `city_spread.tscn`, CZ-7K3QX). Budovy města nemají interiéry (0.0.5a),
## B1 proto stojí u dveří domova (`home_position()`, uvnitř obdélníku `safe_home`).

const SCENE := "res://scenes/level/sireni_plocha.tscn"
const CITY_SCENE := "res://scenes/level/city_spread.tscn"
const BotPlan := preload("res://scripts/debug/bot_plan.gd")
const SpreadGraph := preload("res://scripts/spread/zone_graph.gd")
const SPEED: float = 2.0
const MAX_MODEL_S: float = 1500.0
const AFTER_PASS_S: float = 25.0
const HIDE_AT_S: float = 5.0
const NOISE_HEAD_DIST: float = 40.0
const NOISE_RADIUS: float = 30.0
const NOISE_WINDOW_S: float = 12.0
const BOT_WALL_LIMIT_S: float = 240.0

var _bot: String = "B4"
var _seed: int = 1
var _scene: Node
var _player: Node3D
var _director: Node
var _booted: bool = false
var _hidden: bool = false
var _noise_done: bool = false
var _noise_t: float = -1.0
var _after: float = -1.0
var _done: bool = false
var _grabs: int = 0
var _first_grab: float = -1.0
var _grab_member: bool = false
var _grab_zone: String = ""
var _heard: float = -1.0
var _street: float = -1.0
var _passed: float = -1.0
var _zone_marks: Dictionary = {}
var _max_nodes: int = 0
var _lured: int = 0
var _frame_ms: Array = []
var _wall_t: float = 0.0
var _hunted_peak: int = 0
var _city: bool = false
var _progress_at: float = 0.0
## Reálný čas, po kterém bot skončí s tím, co má (`"timeout": true`), ať `spread_bots.py` dostane výsledek
## dřív, než proces zabije. 0 = bez limitu.
var _real_limit_s: float = 0.0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--bot="):
			_bot = arg.trim_prefix("--bot=")
		elif arg.begins_with("--seed="):
			_seed = arg.trim_prefix("--seed=").to_int()
		elif arg == "--scene=city":
			_city = true
		elif arg.begins_with("--real-limit="):
			_real_limit_s = arg.trim_prefix("--real-limit=").to_float()
	_scene = (load(CITY_SCENE if _city else SCENE) as PackedScene).instantiate()
	_scene.get_node("RunRecorder").set("output_dir", "user://runs_bots_spread")
	_scene.get_node("SpreadDirector").set("tune_spread_speed", SPEED)
	_scene.get_node("SpreadDirector").set("tune_seed", _seed)
	root.add_child(_scene)
	current_scene = _scene
	_player = _scene.get_node("Player") as Node3D
	_director = _scene.get_node("SpreadDirector")
	var ev: Node = root.get_node("Events")
	ev.connect("front_heard", func() -> void: _heard = _model_t())
	ev.connect("front_at_street", func() -> void: _street = _model_t())
	ev.connect("front_passed_player", func() -> void: _passed = _model_t())
	ev.connect("player_grabbed", func(_p: Node3D, z: Node3D) -> void:
		_grabs += 1
		if _first_grab < 0.0:
			_first_grab = _model_t()
			_grab_member = bool(z.get("front_member"))
			_grab_zone = String(z.get("zone_id")))
	ev.connect("zone_state_changed", func(zone: StringName, state: int) -> void:
		if zone == _director.get("start_zone"):
			var key := "z%d" % state
			if not _zone_marks.has(key):
				_zone_marks[key] = _model_t())


func _model_t() -> float:
	var model: Dictionary = _director.get("model")
	return float(model.get("t", 0.0))


func _physics_process(delta: float) -> bool:
	if _done:
		return false
	_wall_t += delta
	if not _booted:
		_booted = true
		return false
	if (_director.get("model") as Dictionary).is_empty():
		if _real_limit_s > 0.0 and float(Time.get_ticks_msec()) / 1000.0 > _real_limit_s:
			print("[bot-progress] model šíření nevznikl, reálně %.0f s, fyzika %.0f s" % [
				float(Time.get_ticks_msec()) / 1000.0, _wall_t])
			_done = true
			quit(1)
		return false  # město se ještě staví
	var t: float = _model_t()
	if t >= _progress_at:
		# Průběh pro `spread_bots.py` (při vypršení času je vidět, kam běh došel).
		_progress_at += 60.0
		print("[bot-progress] model %.0f s, reálně %.0f s, fronta %s, průchod %.0f, f %s, čísla %s, kvóty %s, uzly %s" % [t,
			float(Time.get_ticks_msec()) / 1000.0, str(_director.get("front_live")), _passed, _f_text(),
			str(_director.get("targets")), str(_director.get("quotas")), str(_director.get("node_counts"))])
	var nodes: int = 0
	var hunted: int = 0
	for z: Node3D in _director.get("pool"):
		if bool(z.get("active")) and not bool(z.get("dead")):
			nodes += 1
			var st: int = int(z.get("state"))
			if st == 1 or st == 4:
				hunted += 1
	_max_nodes = maxi(_max_nodes, nodes)
	_hunted_peak = maxi(_hunted_peak, hunted)
	if nodes >= 25:
		_frame_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	match _bot:
		"B1":
			if not _hidden and t >= HIDE_AT_S:
				_hidden = true
				if _city:
					_player.call("reset_to", _scene.get_node("City").call("home_position"))
					return false
				var home: Node3D = get_nodes_in_group("safe_home")[0] as Node3D
				# Do rohu domova mimo osu dveří (dveře jsou uprostřed jižní stěny), ne doprostřed na očích z ulice.
				var rect: Rect2 = home.get_meta("rect", Rect2())
				_player.call("reset_to", Vector3(rect.position.x + 1.5, 0.1, rect.position.y + 1.5))
		"B2":
			_bot_noise(t)
		"B3":
			_bot_run()
	if _passed >= 0.0 and _after < 0.0:
		_after = 0.0
	if _after >= 0.0:
		_after += delta
	var real_out: bool = _real_limit_s > 0.0 and float(Time.get_ticks_msec()) / 1000.0 > _real_limit_s
	if _after >= AFTER_PASS_S or t > MAX_MODEL_S or _wall_t > 60.0 * 30.0 or real_out:
		_finish(t, real_out)
	return false


## B2: když je hlava 40 m daleko, rozbije sklo (hluk světa) kousek vedle; po 12 s spočítá odlákané členy.
func _bot_noise(t: float) -> void:
	var model: Dictionary = _director.get("model")
	if not bool(_director.get("front_live")) or (model["front"] as Dictionary).is_empty():
		return
	var head: Vector2 = model["front"]["head"]
	var ppos := Vector2(_player.global_position.x, _player.global_position.z)
	if not _noise_done and head.distance_to(ppos) <= NOISE_HEAD_DIST:
		_noise_done = true
		_noise_t = t
		var dir: Vector2 = model["front"]["dir"]
		var side := Vector2(-dir.y, dir.x) * 12.0 + dir * 6.0
		var at := head + side
		root.get_node("Events").emit_signal("noise_emitted", Vector3(at.x, 1.0, at.y), NOISE_RADIUS, null)
	elif _noise_done and _lured == 0 and t - _noise_t >= NOISE_WINDOW_S:
		_lured = -1
		for z: Node3D in _director.get("pool"):
			if bool(z.get("active")) and bool(z.get_meta("lost", false)):
				_lured += 1
		_lured += 1


## B3: běží ulicí (směr k hlavě fronty), ať je v aktivní oblasti co nejvíc zombií.
func _bot_run() -> void:
	var model: Dictionary = _director.get("model")
	if not bool(_director.get("front_live")) or (model["front"] as Dictionary).is_empty():
		return
	var head: Vector2 = model["front"]["head"]
	var ppos := Vector2(_player.global_position.x, _player.global_position.z)
	var d: Vector2 = head - ppos
	if d.length() < 6.0:
		Input.action_release("move_left")
		Input.action_release("move_right")
		Input.action_release("move_forward")
		Input.action_release("move_back")
		return
	var inp := BotPlan.move_input(d, float(_player.get("camera_yaw")))
	_axis("move_right", "move_left", inp.x)
	_axis("move_back", "move_forward", inp.y)
	Input.action_press("sprint")


func _axis(pos: String, neg: String, v: float) -> void:
	if v > 0.0:
		Input.action_press(pos, v)
		Input.action_release(neg)
	else:
		Input.action_press(neg, -v)
		Input.action_release(pos)


func _percentile(values: Array, q: float) -> float:
	if values.is_empty():
		return -1.0
	var sorted := values.duplicate()
	sorted.sort()
	return float(sorted[mini(sorted.size() - 1, int(floorf(float(sorted.size()) * q)))])


func _finish(t: float, timed_out: bool = false) -> void:
	_done = true
	var res := {
		"bot": _bot, "seed": _seed, "scene": "city" if _city else "plocha", "model_s": snappedf(t, 0.1), "survived": _grabs == 0,
		"grabs": _grabs, "first_grab": snappedf(_first_grab, 0.1), "grab_member": _grab_member, "grab_zone": _grab_zone, "heard": snappedf(_heard, 0.1), "street": snappedf(_street, 0.1),
		"passed": snappedf(_passed, 0.1),
		"foreshadow": snappedf(_street - _heard, 0.1) if _heard >= 0.0 and _street >= 0.0 else -1.0,
		"heard_to_passed": snappedf(_passed - _heard, 0.1) if _heard >= 0.0 and _passed >= 0.0 else -1.0,
		"zone_marks": _zone_marks, "max_nodes": _max_nodes, "hunted_peak": _hunted_peak,
		"lured": _lured, "pulled": int(_director.get("pulled_total")),
		"phys_ms_p99": snappedf(_percentile(_frame_ms, 0.99), 0.01), "phys_samples": _frame_ms.size(),
		"intensity_phase": int(_director.get("intensity")["phase"]),
		"timeout": timed_out, "real_s": snappedf(float(Time.get_ticks_msec()) / 1000.0, 1.0),
	}
	print("[bot] " + JSON.stringify(res))
	quit(0)


## Zástavba f a byty na ha zón (spec 15.9 krok 1: výpis pro ladění `tune_ref_dwellings_ha`).
func _f_text() -> String:
	var graph: Dictionary = _director.get("graph")
	var fs: Dictionary = _director.get("zone_fs")
	var parts: PackedStringArray = []
	for id: StringName in graph.get("order", []):
		var z: Dictionary = graph["zones"][id]
		var ha: float = SpreadGraph.polygon_area(z["polygon"]) / 10000.0
		parts.append("%s %.0f/ha f %.2f" % [id, float(z["dwellings"]) / maxf(0.0001, ha), float(fs.get(id, 1.0))])
	return "{" + ", ".join(parts) + "}"
