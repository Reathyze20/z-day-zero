extends SceneTree
## Bot noci (0.0.8, kritérium 3 a 7): město se šířením, noc, 30 zombií v kruhu 8 až 13 m od hráče, hráč stojí a
## baterka je zapnutá (`--light=1`) nebo ne. Po 30 s herního času vypíše `[bot] {json}`: kolik zombií skončilo v INVESTIGATE
## z hluku, ze světla a v CHASE, a kolikrát hráče chytily. Hodiny stojí v noci. Okenní běh se zámkem Godotu:
##   godot --path game -s res://tests/daynight_lure.gd -- --scene=city --light=1 --seed=1
const CITY_SCENE := "res://scenes/level/city_spread.tscn"
const ZOMBIES := 30
const RUN_S := 30.0
var _scene: Node
var _light: bool = false
var _setup: bool = false
var _t: float = 0.0
var _lured: int = 0
var _chase_after_light: int = 0
var _chase: int = 0
var _investigate: int = 0
var _grabs: int = 0
var _lured_ids: Dictionary = {}
var _seed: int = 1


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--light=1":
			_light = true
		elif arg.begins_with("--seed="):
			_seed = arg.trim_prefix("--seed=").to_int()
	_scene = (load(CITY_SCENE) as PackedScene).instantiate()
	_scene.get_node("RunRecorder").set("output_dir", "user://runs_bots_dn")
	CityLevel.pin_tool_seed(_scene)
	_scene.get_node("SpreadDirector").set("tune_seed", _seed)
	root.add_child(_scene)
	current_scene = _scene
	var ev: Node = root.get_node("Events")
	ev.connect("zombie_lured", func(z: Node3D, _l: int, _d: float) -> void:
		_lured += 1
		_lured_ids[z.get_instance_id()] = true)
	ev.connect("zombie_state_changed", func(z: Node3D, _prev: int, next: int, _r: int) -> void:
		_on_state(z, next))
	ev.connect("player_grabbed", func(_p: Node3D, _z: Node3D) -> void: _grabs += 1)


func _on_state(z: Node3D, next: int) -> void:
	var brain: Script = load("res://scripts/zombie/zombie_brain.gd")
	var st: Dictionary = brain.get_script_constant_map()["State"]
	if next == st["CHASE"]:
		_chase += 1
		if _lured_ids.has(z.get_instance_id()):
			_chase_after_light += 1
	elif next == st["INVESTIGATE"]:
		_investigate += 1


func _physics_process(delta: float) -> bool:
	_t += delta
	var d: Node = _scene.get_node("SpreadDirector")
	if not _setup:
		if _t < 1.0 or (d.get("model") as Dictionary).is_empty():
			return false
		_setup = true
		_scene.get_node("DayNight").call("jump_to", 2)
		d.set_physics_process(false)
		var p: Node3D = _scene.get_node("Player")
		if _light:
			p.call("give_flashlight")
			p.call("set_flashlight", true)
		var pool: Array = d.get("pool")
		var n: int = 0
		for z: Node3D in pool:
			if n >= ZOMBIES:
				break
			var a: float = TAU * float(n) / float(ZOMBIES)
			var r: float = 8.0 + float(n % 3) * 2.5
			var at := p.global_position + Vector3(cos(a) * r, 0.1, sin(a) * r)
			var map := (_scene as Node3D).get_world_3d().navigation_map
			at = NavigationServer3D.map_get_closest_point(map, at) + Vector3(0, 0.1, 0)
			z.set("zone_id", String(d.call("_zone_of", Vector2(at.x, at.z))))
			z.call("activate", at, a, 0.0)
			n += 1
		_t = 0.0
		return false
	if _t >= RUN_S:
		print("[bot] ", JSON.stringify({"bot": "N1", "light": _light, "seed": _seed, "lured": _lured,
			"lured_unique": _lured_ids.size(), "investigate": _investigate, "chase": _chase,
			"chase_after_light": _chase_after_light, "grabs": _grabs}))
		quit(0)
	return false
