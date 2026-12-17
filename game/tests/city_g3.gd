extends SceneTree
## Zátěžový test G3 (0.0.4b, docs/design/mesto.md sekce 9). Není to unit test (runner ho nespouští).
## Spouští se s oknem, vsync vypnutý, bez jiného Godotu (výhradní měření):
##   godot --path game -s res://tests/city_g3.gd -- --seed=CZ-7K3QX [--zombies=30] [--seconds=20]
## Postaví scénu města, po presetu F1 nastaví `tune_city_zombies` a výřez postaví znovu (měří se plán,
## stavba a pečení). Hráč pak jde po trase start → domov 4 m/s (přesun po 0,25 s), každou 1 s
## zahlučí a bloudící zombie dostanou hráče jako cíl honičky (nejhorší případ: plná AI, cesty po navmeshi). Kamera v nejvzdálenějším
## ladění (22 m). Vypíše jeden řádek `[city-g3] {json}`.

const CityPerf := preload("res://tests/city_perf.gd")
const ZombieBrain := preload("res://scripts/zombie/zombie_brain.gd")
const CITY_SCENE := "res://scenes/level/city.tscn"
const WALK_SPEED: float = 4.0
const STEP: float = 0.25
const NOISE_EVERY: float = 1.0
const NOISE_RADIUS: float = 200.0

var _args: Dictionary = {}
var _main: Node
var _city: Node
var _player: Node3D
var _phase: int = 0
var _wait: int = 0
var _t: float = 0.0
var _step_t: float = 0.0
var _noise_t: float = 0.0
var _walked: float = 0.0
var _seconds: float = 20.0
var _frames: PackedFloat32Array = []
var _physics: PackedFloat32Array = []
var _result: Dictionary = {}
var _route: PackedVector2Array = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_seconds = float(_args.get("seconds", "20"))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var t0 := Time.get_ticks_msec()
	_main = (load(CITY_SCENE) as PackedScene).instantiate()
	get_root().add_child(_main)
	_city = _main.get_node("City")
	_player = _main.get_node("Player") as Node3D
	_result["scene_ms"] = Time.get_ticks_msec() - t0
	process_frame.connect(_on_frame)


func _on_frame() -> void:
	var dt := float(get_root().get_process_delta_time())
	match _phase:
		0:  # první stavba (2 zombie z presetu), pak ještě pár snímků na preset F1
			if (_city.get("plan") as Dictionary).is_empty():
				return
			_wait += 1
			if _wait < 30:
				return
			_result["first_build"] = (_city.get("build_stats") as Dictionary).duplicate()
			_result["first_build"].erase("region")
			var rig := _main.get_node_or_null("CameraRig")
			if rig != null:
				rig.set("tune_camera_distance", 22.0)
			_city.set("tune_city_zombies", int(_args.get("zombies", "30")))
			var t0 := Time.get_ticks_msec()
			_city.call("restart")
			_result["rebuild_ms"] = Time.get_ticks_msec() - t0
			var stats: Dictionary = (_city.get("build_stats") as Dictionary).duplicate()
			stats.erase("region")
			_result["build"] = stats
			_result["report"] = {"length": (_city.get("report") as Dictionary).get("length", 0.0)}
			var routes: Array = (_city.get("plan") as Dictionary).get("routes", [])
			_route = routes[0] if not routes.is_empty() else PackedVector2Array()
			_phase = 1
			_wait = 0
		1:  # zahřátí 3 s s chůzí
			_walk(dt)
			_t += dt
			if _t >= 3.0:
				_t = 0.0
				_phase = 2
		2:
			_walk(dt)
			_t += dt
			_frames.append(dt)
			_physics.append(float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)))
			if _t >= _seconds:
				_finish()


func _walk(dt: float) -> void:
	_step_t += dt
	_noise_t += dt
	_walked += WALK_SPEED * dt
	if _step_t >= STEP and _route.size() > 1:
		_step_t = 0.0
		var p := _point_on_route(fmod(_walked, _route_length() * 2.0))
		_player.call("reset_to", Vector3(p.x, 0.1, p.y))
	if _noise_t >= NOISE_EVERY:
		_noise_t = 0.0
		get_root().get_node("Events").emit_signal(&"noise_emitted", _player.global_position, NOISE_RADIUS, _player)
		# Nejhorší případ: kdo bloudí, dostane hráče jako cíl honičky (cesta po navmeshi přes výřez).
		for z in get_nodes_in_group("zombie"):
			if int(z.get("state")) == ZombieBrain.State.WANDER:
				z.call("start_chase", _player)


func _route_length() -> float:
	var total := 0.0
	for i in range(1, _route.size()):
		total += _route[i - 1].distance_to(_route[i])
	return maxf(total, 1.0)


## Bod na trase ve vzdálenosti `d`; za domovem se hráč vrací (tam a zpět).
func _point_on_route(d: float) -> Vector2:
	var length := _route_length()
	if d > length:
		d = 2.0 * length - d
	for i in range(1, _route.size()):
		var seg := _route[i - 1].distance_to(_route[i])
		if d <= seg:
			return _route[i - 1].lerp(_route[i], d / maxf(seg, 0.001))
		d -= seg
	return _route[_route.size() - 1]


func _finish() -> void:
	var sorted := _frames.duplicate()
	sorted.sort()
	var n := sorted.size()
	var total := 0.0
	for f in sorted:
		total += f
	var worst := maxi(1, n / 100)
	var worst_sum := 0.0
	for i in range(n - worst, n):
		worst_sum += sorted[i]
	var phys := 0.0
	for p in _physics:
		phys += p
	var states := {}
	for z in get_nodes_in_group("zombie"):
		var s: String = ZombieBrain.State.keys()[int(z.get("state"))]
		states[s] = int(states.get(s, 0)) + 1
	_result["seed"] = _city.get("code")
	_result["zombies"] = get_nodes_in_group("zombie").size()
	_result["zombie_states"] = states
	_result["frames"] = n
	_result["fps_avg"] = n / total
	_result["fps_1pct_low"] = worst / worst_sum
	_result["physics_ms_avg"] = phys / maxf(1.0, _physics.size()) * 1000.0
	_result["draw_calls"] = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	_result["primitives"] = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	_result["video_mem_mb"] = Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	_result["static_mem_mb"] = OS.get_static_memory_usage() / 1048576.0
	_result["process_mem_mb"] = CityPerf._process_memory_mb()
	_result["adapter"] = RenderingServer.get_video_adapter_name()
	print("[city-g3] ", JSON.stringify(_result))
	quit(0)
