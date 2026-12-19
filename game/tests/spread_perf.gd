extends SceneTree
## Měření výkonu G5 (okenní běh, ne headless): plocha šíření, 30 aktivních zombií, 60 s.
##   godot --path game -s res://tests/spread_perf.gd
## Řízení rozpočtu ředitele se vypne a 30 zombií z poolu se rozmístí kolem hráče (bloumají). Měří délku snímku
## (1% low FPS = FPS nejhoršího percentilu snímků), průměr FPS a čas fyzikálního kroku (zahrnuje AI zombií).
## `-- --scene=city`: město se šířením (pilot, CZ-7K3QX); zombie dostanou `zone_id` své zóny (POI jako ve hře).
## `-- --zombies=0`: základ bez zombií.
## `-- --vsync=off`: bez vsync a bez limitu FPS (metodika G3); výchozí je vsync jako ve hře.
## `-- --walk`: hráč chodí po navmesh mezi náhodnými body a kurzor míří kousek před něj (stín a zrak
##   se přepočítávají jako při hraní). Bez něj hráč stojí.
## `-- --measure=S`: délka měření v s (výchozí 60).
## `-- --ring=R`: zombie začínají R až R + 12 m od hráče (výchozí 12; 60 = mimo doslech a dohled, bloumají).
## `-- --immortal`: jen pro měření (BUG-37) hráč nezemře: každá rvačka hned skončí vyproštěním (zombie
##   odskočí a honí dál), takže se měří honička se živým hráčem, ne zombie, které žerou a hledají.
## `-- --seed=N`: globální náhoda (body chůze `--walk`), ať jdou běhy před a po změně srovnat.
## Úseky zombie a pole zraku měří `PerfProbe` (zapne se jen tady), výsledek je řádek `[perf] PROBE`.
const SCENE := "res://scenes/level/sireni_plocha.tscn"
const CITY_SCENE := "res://scenes/level/city_spread.tscn"
const Probe := preload("res://scripts/debug/perf_probe.gd")
const BotPlan := preload("res://scripts/debug/bot_plan.gd")
const NB := preload("res://scripts/neighbour/neighbour_brain.gd")
const Marker := preload("res://tests/perf_marker.gd")
const ZOMBIES := 30
const WARMUP_S := 5.0
const WALK_SPEED_HINT := 0.6
var _zombies: int = ZOMBIES
var _measure_s: float = 60.0
var _ring: float = 12.0
var _scene: Node
var _player: Node3D
var _t: float = 0.0
var _setup: bool = false
var _frames: Array = []
var _phys: Array = []
var _proc: Array = []
var _gpu: Array = []
var _cpu: Array = []
var _draws: Array = []
var _spikes: Array = []
var _pipelines_start: float = 0.0
var _last_us: int = 0
var _city: bool = false
var _vsync: bool = true
var _walk: bool = false
var _immortal: bool = false
var _escapes: int = 0
var _path: PackedVector3Array = PackedVector3Array()
var _path_i: int = 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_city = args.has("--scene=city")
	_walk = args.has("--walk")
	_vsync = not args.has("--vsync=off")
	_immortal = args.has("--immortal")
	for arg in args:
		if arg.begins_with("--zombies="):
			_zombies = arg.trim_prefix("--zombies=").to_int()
		if arg.begins_with("--ring="):
			_ring = arg.trim_prefix("--ring=").to_float()
		if arg.begins_with("--seed="):
			seed(arg.trim_prefix("--seed=").to_int())
		if arg.begins_with("--measure="):
			_measure_s = arg.trim_prefix("--measure=").to_float()
	if not _vsync:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	_scene = (load(CITY_SCENE if _city else SCENE) as PackedScene).instantiate()
	_scene.get_node("RunRecorder").set("output_dir", "user://runs_perf")
	CityLevel.pin_tool_seed(_scene)
	root.add_child(_scene)
	current_scene = _scene
	if _immortal:
		root.get_node("Events").connect("grapple_started", func(_p: Node3D, _z: Node3D) -> void: _escape.call_deferred())
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	for first in [true, false]:
		var m := Node.new()
		m.set_script(Marker)
		m.set("first", first)
		m.process_physics_priority = -100000 if first else 100000
		root.add_child(m)


func _process(delta: float) -> bool:
	_t += delta
	if not _setup:
		if _t < 1.0 or (_scene.get_node("SpreadDirector").get("model") as Dictionary).is_empty():
			return false
		_setup = true
		var d: Node = _scene.get_node("SpreadDirector")
		d.set_physics_process(false)
		_player = _scene.get_node("Player")
		var pool: Array = d.get("pool")
		var n: int = 0
		for z: Node3D in pool:
			if n >= _zombies:
				break
			var a: float = TAU * float(n) / float(_zombies)
			var r: float = _ring + float(n % 3) * 6.0
			var at := _player.global_position + Vector3(cos(a) * r, 0.1, sin(a) * r)
			var map := (_scene as Node3D).get_world_3d().navigation_map
			at = NavigationServer3D.map_get_closest_point(map, at) + Vector3(0, 0.1, 0)
			if _city:
				z.set("zone_id", String(d.call("_zone_of", Vector2(at.x, at.z))))
			z.call("activate", at, a, 0.0)
			n += 1
		print("[perf] aktivních zombií: %d, pool %d, vsync %s, hráč %s" % [n, pool.size(),
			"zapnutý" if _vsync else "vypnutý (max_fps 0)", "chodí" if _walk else "stojí"])
		_t = 0.0
		return false
	if _walk:
		_steer()
	if _immortal and _player.get("grab_time_left") > 0.0:
		_player.set("grab_time_left", 0.0)  # starší chycení bez rvačky
	var now_us := Time.get_ticks_usec()
	if _t < WARMUP_S:
		_last_us = now_us
		Probe.on = true
		Probe.reset()
		_pipelines_start = _pipelines()
		return false
	# Skutečná délka snímku: `delta` je při vsync vyhlazené (delta smoothing) a špičky skrývá.
	var frame_ms := float(now_us - _last_us) / 1000.0
	_frames.append(frame_ms)
	_last_us = now_us
	_phys.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	_proc.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	var vp := root.get_viewport_rid()
	_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
	_cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp))
	_draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	if frame_ms > 33.4 and _spikes.size() < 12:
		_spikes.append("%.1f s: %.1f ms (fyzika %.1f, proces %.1f)" % [_t - WARMUP_S, frame_ms, _phys[-1], _proc[-1]])
	if _t >= WARMUP_S + _measure_s:
		_report()
		quit(0)
	return false


## `--immortal`: rvačka skončí vyproštěním hned po začátku (jen měření, mimo hru).
func _escape() -> void:
	var g: Node = _player.get("grapple")
	if g != null and bool(g.call("is_active")):
		g.call("_finish", NB.Outcome.ESCAPED_GRAB, null)
		_escapes += 1


func _pipelines() -> float:
	return Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE) + Performance.get_monitor(
		Performance.PIPELINE_COMPILATIONS_DRAW) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)


## Chůze po navmesh: další bod trasy, vstup jako u botů, kurzor 6 m před hráčem ve směru chůze.
func _steer() -> void:
	var map := (_scene as Node3D).get_world_3d().navigation_map
	if _path_i >= _path.size():
		var to := NavigationServer3D.map_get_random_point(map, 1, true)
		_path = NavigationServer3D.map_get_path(map, _player.global_position, to, true)
		_path_i = 1
		if _path.size() < 2:
			return
	var at := _path[_path_i]
	var d := Vector2(at.x - _player.global_position.x, at.z - _player.global_position.z)
	if d.length() < 0.8:
		_path_i += 1
		return
	var inp := BotPlan.move_input(d, float(_player.get("camera_yaw"))) * WALK_SPEED_HINT
	_axis("move_right", "move_left", inp.x)
	_axis("move_back", "move_forward", inp.y)
	var cam := root.get_viewport().get_camera_3d()
	if cam != null:
		var ahead := _player.global_position + Vector3(d.x, 0.0, d.y).normalized() * 6.0
		Input.warp_mouse(cam.unproject_position(ahead))


func _axis(pos: String, neg: String, v: float) -> void:
	if v > 0.0:
		Input.action_press(pos, v)
		Input.action_release(neg)
	else:
		Input.action_press(neg, -v)
		Input.action_release(pos)


static func _mean(a: Array) -> float:
	var s := 0.0
	for v: float in a:
		s += v
	return s / maxf(1.0, float(a.size()))


static func _pct(a: Array, q: float) -> float:
	var s := a.duplicate()
	s.sort()
	return float(s[mini(s.size() - 1, int(floorf(float(s.size()) * q)))])


func _report() -> void:
	var f := _frames.duplicate()
	f.sort()
	var worst: float = 0.0
	var cnt: int = maxi(1, int(ceilf(f.size() * 0.01)))
	for i in cnt:
		worst += float(f[f.size() - 1 - i])
	worst /= cnt
	var over16 := 0
	var over33 := 0
	for v: float in f:
		over16 += 1 if v > 16.7 else 0
		over33 += 1 if v > 33.4 else 0
	print("[perf] scéna %s, vsync %s, hráč %s, zombií %d, měření %d s" % ["město CZ-7K3QX" if _city else "plocha",
		"zapnutý" if _vsync else "vypnutý", "chodí" if _walk else "stojí", _zombies, int(_measure_s)])
	print("[perf] RESULT snímků %d, průměr FPS %.1f, 1%% low FPS %.1f, fyzikální krok průměr %.2f ms, p99 %.2f ms" % [
		f.size(), 1000.0 / _mean(f), 1000.0 / worst, _mean(_phys), _pct(_phys, 0.99)])
	print("[perf] SNÍMEK p99 %.2f ms, max %.2f ms, >16,7 ms: %d, >33,4 ms: %d; proces průměr %.2f ms; render CPU %.2f ms, GPU %.2f ms (p99 %.2f); draw calls %.0f; nové pipeline za měření %.0f" % [
		_pct(f, 0.99), float(f[-1]), over16, over33, _mean(_proc), _mean(_cpu), _mean(_gpu), _pct(_gpu, 0.99),
		_mean(_draws), _pipelines() - _pipelines_start])
	if _immortal:
		print("[perf] nesmrtelný hráč: rvaček ukončených vyproštěním %d" % _escapes)
	for s: String in _spikes:
		print("[perf] ŠPIČKA " + s)
	var tot := Probe.totals()
	var parts: Array = []
	for k: StringName in tot.keys():
		var e: Dictionary = tot[k]
		parts.append("%s %.1f µs/volání, %.3f ms/snímek, max %.2f ms" % [k, float(e["us"]) / maxf(1.0, float(e["n"])),
			float(e["us"]) / 1000.0 / maxf(1.0, float(f.size())), float(e["max"]) / 1000.0])
	parts.sort()
	print("[perf] PROBE " + " | ".join(parts))
