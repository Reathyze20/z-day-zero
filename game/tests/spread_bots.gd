extends SceneTree
## Boti plochy šíření (0.0.9a, sireni.md kap. 7). Není to unit test (nezačíná `test_`). Spouští `tools/spread_bots.py`:
##   godot --headless --fixed-fps 60 --path game -s res://tests/spread_bots.gd -- --bot=B1 --seed=1
## Kritéria sireni.md 15.8. B1 od 5 s stojí v obdélníku `safe_home` v bodě nejdál od kotvy, kam vede navmesh
## (město: za domem, budovy nemají interiéry), B2 stojí u domova a hlukem 12 m vedle hlavy na odvrácené straně
## odláká členy, B3 běží proti frontě (nejvíc uzlů), B4 stojí na startu (osa a průměr rezidentů v kruhu).
## Všichni měří předzvěst (hlava ≤ `tune_front_audio_radius` → `front_at_street`), nejbližší hlavu a člena
## (`SpreadDirector.stats`) a počet členů-uzlů, když je hlava poprvé ≤ 40 m. Výstup: řádek `[bot] {json}`.
## Rychlost šíření je 2,0. `--scene=city`: město se šířením (pilot, `city_spread.tscn`, CZ-7K3QX).

const SCENE := "res://scenes/level/sireni_plocha.tscn"
const CITY_SCENE := "res://scenes/level/city_spread.tscn"
const BotPlan := preload("res://scripts/debug/bot_plan.gd")
const Front := preload("res://scripts/spread/front_logic.gd")
const SpreadStats := preload("res://scripts/spread/spread_stats.gd")
const SpreadGraph := preload("res://scripts/spread/zone_graph.gd")
const SpreadSimRun := preload("res://scripts/spread/spread_sim.gd")
const SPEED: float = 2.0
const MAX_MODEL_S: float = 1500.0
const AFTER_PASS_S: float = 25.0
## B4 sbírá po průchodu déle průměr rezidentů v padlé zóně hráče.
const AFTER_PASS_B4_S: float = 120.0
const NODES_AT_M: float = 40.0
const HIDE_GRID_M: float = 1.0
const NAV_ON_M: float = 0.5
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
var _noise_members: int = -1  # členové fronty (uzly) v dosahu hluku B2 v okamžiku hluku = platnost (kolo 2)
var _noise_slots: int = -1  # totéž včetně virtuálních členů podle místa ve formaci (jen pro rozbor)
var _frame_ms: Array = []
var _wall_t: float = 0.0
var _hunted_peak: int = 0
var _nodes_40: int = -1
var _city: bool = false
var _progress_at: float = 0.0
## Reálný čas, po kterém bot skončí s tím, co má (`"timeout": true`), ať `spread_bots.py` dostane výsledek
## dřív, než proces zabije. 0 = bez limitu.
var _real_limit_s: float = 0.0
## `--list-seeds=N`: jen vypíše N seedů s navzájem různým pořadím zón pro tuto scénu a skončí (kolo 2).
var _list_seeds: int = 0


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
		elif arg.begins_with("--list-seeds="):
			_list_seeds = arg.trim_prefix("--list-seeds=").to_int()
	_scene = (load(CITY_SCENE if _city else SCENE) as PackedScene).instantiate()
	_scene.get_node("RunRecorder").set("output_dir", "user://runs_bots_spread")
	CityLevel.pin_tool_seed(_scene)
	_scene.get_node("SpreadDirector").set("tune_spread_speed", SPEED)
	_scene.get_node("SpreadDirector").set("tune_seed", _seed)
	root.add_child(_scene)
	current_scene = _scene
	_player = _scene.get_node("Player") as Node3D
	_director = _scene.get_node("SpreadDirector")
	var ev: Node = root.get_node("Events")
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
	if _list_seeds > 0:
		var seeds := SpreadSimRun.distinct_seeds(_director.get("graph"), _director.get("start_zone"),
			_director.get("home_zone"), _list_seeds, _director.get("_p"), MAX_MODEL_S / 60.0,
			_director.get("_source_override"))
		for sd in seeds:
			print("[seed-order] %d %s" % [sd, SpreadSimRun.fall_order(_director.get("graph"), sd,
				_director.get("start_zone"), _director.get("_p"), MAX_MODEL_S / 60.0, _director.get("_source_override"),
				_director.get("home_zone"))])
		print("[seeds] " + JSON.stringify(seeds))
		_done = true
		quit(0)
		return false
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
	_watch_head(t)
	_hunted_peak = maxi(_hunted_peak, hunted)
	if nodes >= 25:
		_frame_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	match _bot:
		"B1":
			if not _hidden and t >= HIDE_AT_S:
				_hidden = true
				_player.call("reset_to", _hide_spot())
		"B2":
			if not _hidden and t >= HIDE_AT_S:
				_hidden = true
				_player.call("reset_to", _home_position())
			_bot_noise(t)
		"B3":
			_bot_run()
	if _passed >= 0.0 and _after < 0.0:
		_after = 0.0
	if _after >= 0.0:
		_after += delta
	var real_out: bool = _real_limit_s > 0.0 and float(Time.get_ticks_msec()) / 1000.0 > _real_limit_s
	var after_limit: float = AFTER_PASS_B4_S if _bot == "B4" else AFTER_PASS_S
	if _after >= after_limit or t > MAX_MODEL_S or _wall_t > 60.0 * 30.0 or real_out:
		_finish(t, real_out)
	return false


## B2: když je hlava 40 m daleko, vydá hluk světa (30 m) 12 m vedle hlavy na straně odvrácené od sebe;
## po 12 s spočítá odlákané členy. Platnost (≥ 8 členů uzlem v tu chvíli) je `nodes_40`.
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
		var side := Vector2(-dir.y, dir.x)
		if side.dot(ppos - head) > 0.0:
			side = -side  # na stranu odvrácenou od bota
		var at := head + side * 12.0
		_count_noise_members(at, head, dir)
		root.get_node("Events").emit_signal("noise_emitted", Vector3(at.x, 1.0, at.y), NOISE_RADIUS, null)
	elif _noise_done and _lured == 0 and t - _noise_t >= NOISE_WINDOW_S:
		_lured = -1
		for z: Node3D in _director.get("pool"):
			if bool(z.get("active")) and bool(z.get_meta("lost", false)):
				_lured += 1
		_lured += 1


## Platnost B2 (rozhodnutí producenta, kolo 2): kolik členů fronty je v okamžiku hluku v jeho dosahu.
## Uzly se počítají podle polohy, virtuální členové (`_noise_slots`) podle místa ve formaci za hlavou.
func _count_noise_members(at: Vector2, head: Vector2, dir: Vector2) -> void:
	_noise_members = 0
	for z: Node3D in _director.get("pool"):
		if bool(z.get("active")) and not bool(z.get("dead")) and bool(z.get("front_member")) \
				and Vector2(z.global_position.x, z.global_position.z).distance_to(at) <= NOISE_RADIUS:
			_noise_members += 1
	_noise_slots = 0
	var width: float = float(_director.get("tune_front_width"))
	for i in int(_director.get("front_n")):
		if Front.member_target(head, dir, i, width).distance_to(at) <= NOISE_RADIUS:
			_noise_slots += 1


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


## Předzvěst od hlavy `tune_front_audio_radius` od hráče (15.8) a členové-uzly, když je hlava poprvé ≤ 40 m.
func _watch_head(t: float) -> void:
	var model: Dictionary = _director.get("model")
	if not bool(_director.get("front_live")) or (model["front"] as Dictionary).is_empty():
		return
	var head: Vector2 = model["front"]["head"]
	var d: float = head.distance_to(Vector2(_player.global_position.x, _player.global_position.z))
	if _heard < 0.0 and d <= float(_director.get("tune_front_audio_radius")):
		_heard = t
	if _nodes_40 < 0 and d <= NODES_AT_M:
		_nodes_40 = 0
		for z: Node3D in _director.get("pool"):
			if bool(z.get("active")) and not bool(z.get("dead")) and bool(z.get("front_member")):
				_nodes_40 += 1


func _home_position() -> Vector3:
	return _scene.get_node("City" if _city else "Level").call("home_position")


## B1 (15.8): bod obdélníku domova nejdál od kotvy, který leží na navmeshi. Kotva domova závisí jen na dveřích
## (pravidlo 54), takže jde spočítat předem stejnou funkcí jako ve frontě.
func _hide_spot() -> Vector3:
	var home: Node3D = get_nodes_in_group("safe_home")[0] as Node3D
	var rect: Rect2 = home.get_meta("rect", Rect2())
	var graph: Dictionary = _director.get("graph")
	var anchor := Front.anchor(graph.get("streets", []), rect.get_center(), graph.get("homes", []))
	var nav_map: RID = _player.get_world_3d().navigation_map
	# Jen v zóně domova: obálka diagonálního domova ve městě sahá do sousední zóny (jinak by zónou hráče byla ta).
	var zone_id := StringName(String(home.get_meta("zone_id", "")))
	var zone_poly := PackedVector2Array()
	if (graph.get("zones", {}) as Dictionary).has(zone_id):
		zone_poly = graph["zones"][zone_id]["polygon"]
	for p in BotPlan.hide_candidates(rect, anchor, HIDE_GRID_M, zone_poly):
		var at := Vector3(p.x, 0.0, p.y)
		var snapped := NavigationServer3D.map_get_closest_point(nav_map, at)
		if Vector2(snapped.x - at.x, snapped.z - at.z).length() <= NAV_ON_M:
			return snapped + Vector3(0.0, 0.1, 0.0)
	return _home_position()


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
		"zone_marks": _zone_marks, "max_nodes": _max_nodes, "hunted_peak": _hunted_peak, "nodes_40": _nodes_40,
		"head_min": _opt_m(float(_director.get("stats")["head_min"])),
		"member_min": _opt_m(float(_director.get("stats")["member_min"])),
		"circle_avg": _circle_avg(), "f_player": snappedf(float((_director.get("zone_fs") as Dictionary).get((_director.get("model") as Dictionary).get("player_zone", &""), 1.0)), 0.01),
		"circle_targets": {"2": float(_director.get("tune_circle_chaos")), "3": float(_director.get("tune_circle_fallen"))},
		"lured": _lured, "noise_members": _noise_members, "noise_slots": _noise_slots, "pulled": int(_director.get("pulled_total")),
		"phys_ms_p99": snappedf(_percentile(_frame_ms, 0.99), 0.01), "phys_samples": _frame_ms.size(),
		"intensity_phase": int(_director.get("intensity")["phase"]),
		"timeout": timed_out, "real_s": snappedf(float(Time.get_ticks_msec()) / 1000.0, 1.0),
	}
	print("[bot] " + JSON.stringify(res))
	quit(0)


static func _opt_m(d: float) -> Variant:
	if d == INF:
		return null
	return snappedf(d, 0.1)


func _circle_avg() -> Dictionary:
	var out: Dictionary = {}
	var avg: Dictionary = SpreadStats.averages(_director.get("stats"))
	for st: int in avg:
		out[str(st)] = snappedf(float(avg[st]), 0.01)
	return out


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
