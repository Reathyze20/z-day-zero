extends SceneTree
## Smoke běh plochy šíření (není to unit test, runner ho nespouští: nezačíná `test_`).
##   godot --headless --fixed-fps 60 --path game -s res://tests/sireni_smoke.gd
## Pustí `sireni_plocha.tscn`, hráč stojí. Přetočí šíření na `SKIP_S` s (zóny kolem zdroje jsou v chaosu a
## padlé), nechá běžet `DURATION` s a ověří: aspoň jedna zombie vznikla, každá nová vznikla aspoň
## `tune_spawn_min_dist` od hráče a mimo domov, nikdy víc než `tune_max_active` uzlů a každý uzel má zónu.
## Pak scénář „fronta za 60 s“ (`SpreadScenarios`, hráč je v domově): hlava je ~60 m od hráče, za `FRONT_S` s
## fronta zónu hráče shodí, členové vzniknou jako uzly (ne blíž než `tune_spawn_min_dist`), fronta projde
## kolem domova (hlava ≤ `tune_front_pass_dist` od kotvy) a nahlásí průchod. Trasa vede přes kotvu
## a `tune_front_overshoot` dál, pak k výstupnímu přechodu (sireni.md 55), proto 200 s.
## `-- --city` totéž na městě (`city_spread.tscn`, seed CZ-7K3QX): F6 „fronta za 60 s“ projde kolem domova.
## Konec: „[sireni-smoke] OK“, jinak „[sireni-smoke] FAIL …“ a kód 1.

const SCENE := "res://scenes/level/sireni_plocha.tscn"
const CITY_SCENE := "res://scenes/level/city_spread.tscn"
const DURATION := 20.0
const SKIP_S := 600.0
const FRONT_S := 200.0

var _scene: Node
var _player: Node3D
var _director: Node
var _t: float = 0.0
var _was_active: Dictionary = {}
var _spawned: int = 0
var _failed: PackedStringArray = []
var _done: bool = false
var _started: bool = false
var _max_seen: int = 0
var _phase: int = 0
var _passed: bool = false
var _members_seen: int = 0
var _anchor_min: float = INF


func _initialize() -> void:
	var city: bool = OS.get_cmdline_user_args().has("--city")
	_scene = (load(CITY_SCENE if city else SCENE) as PackedScene).instantiate()
	_scene.get_node("RunRecorder").set("output_dir", "user://runs_smoke")
	CityLevel.pin_tool_seed(_scene)
	root.add_child(_scene)
	current_scene = _scene
	_player = _scene.get_node("Player") as Node3D
	_director = _scene.get_node("SpreadDirector")
	root.get_node("Events").connect("front_passed_player", func() -> void: _passed = true)


func _physics_process(delta: float) -> bool:
	if _done:
		return false
	if not _started:
		if (_director.get("model") as Dictionary).is_empty():
			return false  # město se ještě staví (plocha má model hned)
		_started = true
		_director.call("restart", 3)
		_director.call("fast_forward", SKIP_S)
		return false
	_t += delta
	var min_dist: float = float(_director.get("tune_spawn_min_dist"))
	var active: int = 0
	for z: Node3D in _director.get("pool"):
		var on: bool = bool(z.get("active")) and not bool(z.get("dead"))
		if on:
			active += 1
			if String(z.get("zone_id")) == "":
				_check(false, "%s nemá zónu" % z.name)
		if on and not bool(_was_active.get(z, false)):
			_spawned += 1
			var d := Vector2(z.global_position.x - _player.global_position.x, z.global_position.z - _player.global_position.z).length()
			_check(d >= min_dist - 0.5, "%s vznikla jen %.1f m od hráče" % [z.name, d])
			_check(not _in_home(z.global_position), "%s vznikla v domově" % z.name)
		_was_active[z] = on
	_max_seen = maxi(_max_seen, active)
	_check(active <= int(_director.get("tune_max_active")), "uzlů %d > rozpočet" % active)
	var limit: float = DURATION if _phase == 0 else 0.0
	if _t >= limit:
		if _phase == 0:
			_check(_spawned > 0, "žádná zombie nevznikla")
			print("[sireni-smoke] vzniklo %d zombií, nejvíc naráz %d" % [_spawned, _max_seen])
			print(_director.call("summary_text"))
			_phase = 1
			_t = 0.0
			_was_active.clear()
			_scene.get_node("SpreadScenarios").call("apply", 1)
			var head: Vector2 = _director.get("model")["front"]["head"]
			var d := Vector2(head.x - _player.global_position.x, head.y - _player.global_position.z).length()
			_check(absf(d - 60.0) < 3.0, "hlava fronty je %.1f m od hráče, má 60" % d)
			return false
		if _t < FRONT_S:
			_members_seen = maxi(_members_seen, _count_members())
			var m: Dictionary = _director.get("model")
			var f: Dictionary = m["front"]
			if m.has("anchor") and not f.is_empty():
				_anchor_min = minf(_anchor_min, (f["head"] as Vector2).distance_to(m["anchor"]))
			return false
		_check(_members_seen > 0, "žádný člen fronty nevznikl jako uzel")
		_check(_passed, "fronta nenahlásila průchod kolem hráče")
		_check(_anchor_min <= float(_director.get("tune_front_pass_dist")), "hlava minula kotvu o %.1f m" % _anchor_min)
		var home_zone: StringName = _director.get("home_zone")
		_check(int(_director.get("model")["state"][home_zone]) == 3, "zóna hráče %s nepadla" % home_zone)
		print("[sireni-smoke] fronta: členů uzlů nejvíc %d, hlava nejblíž kotvě %.1f m" % [_members_seen, _anchor_min])
		print(_director.call("summary_text"))
		_done = true
		if _failed.is_empty():
			print("[sireni-smoke] OK")
			quit(0)
		else:
			for f in _failed:
				print("[sireni-smoke] FAIL %s" % f)
			quit(1)
	return false


func _count_members() -> int:
	var n: int = 0
	for z: Node3D in _director.get("pool"):
		if bool(z.get("active")) and bool(z.get("front_member")):
			n += 1
	return n


func _in_home(p: Vector3) -> bool:
	for n in get_nodes_in_group("safe_home"):
		var rect: Rect2 = n.get_meta("rect", Rect2())
		if rect.has_point(Vector2(p.x, p.z)):
			return true
	return false


func _check(ok: bool, message: String) -> void:
	if not ok and not _failed.has(message):
		_failed.append(message)
