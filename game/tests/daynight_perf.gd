extends SceneTree
## Měření výkonu den vs noc (0.0.8): kopie `spread_perf.gd` s `-- --phase=day|night` (skok hodin DayNight) a `--light=1` (baterka
## zapnutá a hráč ji má). Spouštět výhradně se zámkem Godotu.
## Měření výkonu G5 (okenní běh, ne headless): plocha šíření, 30 aktivních zombií, 60 s.
##   godot --path game -s res://tests/spread_perf.gd
## Řízení rozpočtu ředitele se vypne a 30 zombií z poolu se rozmístí kolem hráče (bloumají). Měří délku snímku
## (1% low FPS = FPS nejhoršího percentilu snímků), průměr FPS a čas fyzikálního kroku (zahrnuje AI zombií).
## `-- --scene=city`: město se šířením (pilot, CZ-7K3QX); zombie dostanou `zone_id` své zóny (POI jako ve hře).
## `-- --zombies=0`: základ bez zombií; čas AI = fyzikální krok s 30 zombiemi − základ (profiler v pilotu nemáme).
const SCENE := "res://scenes/level/sireni_plocha.tscn"
const CITY_SCENE := "res://scenes/level/city_spread.tscn"
const ZOMBIES := 30
var _zombies: int = ZOMBIES
const WARMUP_S := 5.0
const MEASURE_S := 60.0
var _scene: Node
var _t: float = 0.0
var _setup: bool = false
var _frames: Array = []
var _phys: Array = []
var _last_us: int = 0
var _city: bool = false
var _phase: String = "day"
var _light: bool = false


func _initialize() -> void:
	_city = OS.get_cmdline_user_args().has("--scene=city")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--phase="):
			_phase = arg.trim_prefix("--phase=")
		elif arg == "--light=1":
			_light = true
		elif arg.begins_with("--zombies="):
			_zombies = arg.trim_prefix("--zombies=").to_int()
	_scene = (load(CITY_SCENE if _city else SCENE) as PackedScene).instantiate()
	_scene.get_node("RunRecorder").set("output_dir", "user://runs_perf_dn")
	CityLevel.pin_tool_seed(_scene)
	root.add_child(_scene)
	current_scene = _scene


func _process(delta: float) -> bool:
	_t += delta
	if not _setup:
		if _t < 1.0 or (_scene.get_node("SpreadDirector").get("model") as Dictionary).is_empty():
			return false
		_setup = true
		var dn: Node = _scene.get_node("DayNight")
		dn.call("jump_to", 2 if _phase == "night" else 0)
		var pl0: Node3D = _scene.get_node("Player")
		if _light:
			pl0.call("give_flashlight")
			pl0.call("set_flashlight", true)
		var d: Node = _scene.get_node("SpreadDirector")
		d.set_physics_process(false)
		var p: Node3D = _scene.get_node("Player")
		var pool: Array = d.get("pool")
		var n: int = 0
		for z: Node3D in pool:
			if n >= _zombies:
				break
			var a: float = TAU * float(n) / float(_zombies)
			var r: float = 12.0 + float(n % 3) * 6.0
			var at := p.global_position + Vector3(cos(a) * r, 0.1, sin(a) * r)
			var map := (_scene as Node3D).get_world_3d().navigation_map
			at = NavigationServer3D.map_get_closest_point(map, at) + Vector3(0, 0.1, 0)
			if _city:
				z.set("zone_id", String(d.call("_zone_of", Vector2(at.x, at.z))))
			z.call("activate", at, a, 0.0)
			n += 1
		print("[perf] aktivních zombií: %d, pool %d" % [n, pool.size()])
		_t = 0.0
		return false
	var now_us := Time.get_ticks_usec()
	if _t < WARMUP_S:
		_last_us = now_us
		return false
	# Skutečná délka snímku: `delta` je při vsync vyhlazené (delta smoothing) a špičky skrývá.
	_frames.append(float(now_us - _last_us) / 1000.0)
	_last_us = now_us
	_phys.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	if _t >= WARMUP_S + MEASURE_S:
		var f := _frames.duplicate()
		f.sort()
		var ph := _phys.duplicate()
		ph.sort()
		var worst: float = 0.0
		var cnt: int = maxi(1, int(ceilf(f.size() * 0.01)))
		for i in cnt:
			worst += float(f[f.size() - 1 - i])
		worst /= cnt
		var sum: float = 0.0
		for v: float in f:
			sum += v
		var mean: float = sum / f.size()
		var psum: float = 0.0
		for v: float in ph:
			psum += v
		print("[perf] scéna %s, fáze %s, baterka %s, vsync %s" % [("město CZ-7K3QX" if _city else "plocha"), _phase,
			_light, DisplayServer.window_get_vsync_mode()])
		print("[perf] RESULT snímků %d, průměr FPS %.1f, 1%% low FPS %.1f, fyzikální krok průměr %.2f ms, p99 %.2f ms" % [
			f.size(), 1000.0 / mean, 1000.0 / worst, psum / ph.size(), float(ph[int(ph.size() * 0.99)])])
		quit(0)
	return false
