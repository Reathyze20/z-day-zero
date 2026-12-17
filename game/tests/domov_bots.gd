extends SceneTree
## Boti domova (0.0.7, docs/design/domov.md kap. 6). Není to unit test (nezačíná `test_`).
##   godot --headless --fixed-fps 60 --path game -s res://tests/domov_bots.gd -- --scenario=D1 --repeat=5
## Testovací ulice interiérů, domov = `dum1`: vstupní dveře zavřené a za nimi „skříň“ (předmět na zemi
## 60 kg dřeva, tlačitelný nábytek přijde v kroku 4), každé okno přízemí zatlučené 2 prkny (pravidlo 2).
## Hráč stojí uprostřed přízemí a nic nedělá.
##   D1 Tichý: ulicí projde fronta (`--zombies`, členové fronty), hráč během průchodu udělá `--noises`
##       krátkých hluků (1–3 podněty jako v simulaci kroku 0). Kritérium: barikáda nepovolí v ≥ 4 z 5,
##       žádný úder bez řádku „ano“ tabulky 22 (podnět „ano“ ne starší než `tune_door_bang_time`).
##   D3 Bloudění: 8 rezidentů bloudí kolem domova `--duration` s (výchozí 600), bez hluku a bez fronty.
##       Kritérium: 0 úderů do otvorů domova.
## Výstup: řádky `[dbot] …`, souhrn a s `--out=<soubor>` JSON výsledků.

const SCENE := "res://scenes/building/interior_street.tscn"
const ZOMBIE_SCENE := "res://scenes/zombie/zombie.tscn"
const ITEM_SCENE := "res://scenes/items/pickup_item.tscn"
const DoorLogic := preload("res://scripts/building/door_logic.gd")
const BarricadeLogic := preload("res://scripts/building/barricade_logic.gd")
const BuildingDiff := preload("res://scripts/building/building_diff.gd")
const Item := preload("res://scripts/items/item_data.gd")

const HOME := "dum1"
const SETTLE_TIME: float = 0.5
const SCENARIOS: Dictionary = {
	"D1": {"zombies": 10, "noises": 2, "duration": 110.0, "front_speed": 1.3},
	"D3": {"zombies": 8, "noises": 0, "duration": 600.0},
}
## D1: fronta jde ulicí v pásu kolem z = FRONT_Z od x = -START_X k +START_X, dvojstup po FRONT_GAP m.
const FRONT_Z: float = 3.0
const FRONT_START_X: float = 42.0
const FRONT_GAP: float = 1.6
## D1: hluk hráče (m) a čas prvního hluku od chvíle, kdy hlava fronty mine domov; další po NOISE_GAP s.
const NOISE_RADIUS: float = 18.0
const NOISE_GAP: float = 15.0
## D3: rezidenti bloudí kolem bodů do RESIDENT_SPREAD m od středu průčelí domova.
const RESIDENT_SPREAD: float = 14.0

var _scene: Node
var _street: Node
var _player: Node3D
var _name: String = "D1"
var _cfg: Dictionary = {}
var _repeat: int = 5
var _base_seed: int = 1000
var _out: String = ""
var _rep: int = 0
var _rng := RandomNumberGenerator.new()
var _phase: String = "boot"
var _t: float = 0.0
var _clock: float = 0.0
var _zombies: Array[Node3D] = []
var _openings: Array[Node3D] = []
var _st: Dictionary = {}
var _results: Array[Dictionary] = []
var _bang_time: float = 6.0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--scenario="):
			_name = arg.trim_prefix("--scenario=")
		elif arg.begins_with("--repeat="):
			_repeat = maxi(1, arg.trim_prefix("--repeat=").to_int())
		elif arg.begins_with("--seed="):
			_base_seed = arg.trim_prefix("--seed=").to_int()
		elif arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	if not SCENARIOS.has(_name):
		printerr("[dbot] neznámý scénář %s" % _name)
		quit(2)
		return
	_cfg = (SCENARIOS[_name] as Dictionary).duplicate()
	for arg in OS.get_cmdline_user_args():
		for key in ["zombies", "noises", "duration"]:
			if arg.begins_with("--%s=" % key):
				_cfg[key] = arg.trim_prefix("--%s=" % key).to_float()
	_scene = (load(SCENE) as PackedScene).instantiate()
	_scene.get_node("RunRecorder").set("output_dir", "user://runs_domov_bots")
	root.add_child(_scene)
	current_scene = _scene
	_street = _scene.get_node("Street")
	_player = _scene.get_node("Player") as Node3D
	var zs := load(ZOMBIE_SCENE) as PackedScene
	for i in int(_cfg["zombies"]):
		var z := zs.instantiate() as Node3D
		z.name = "DZombie%d" % i
		_scene.add_child(z)
		_zombies.append(z)
	var e: Object = root.get_node("Events")
	e.connect("zombie_banged", _on_banged)
	e.connect("opening_broken", _on_broken)
	print("[dbot] %s × %d (seed %d, %d zombií, %.0f s)" % [_name, _repeat, _base_seed, int(_cfg["zombies"]),
		float(_cfg["duration"])])


func _physics_process(delta: float) -> bool:
	if _scene == null:
		return false
	_clock += delta
	_t += delta
	match _phase:
		"boot":
			if _clock >= 0.5:
				_prepare_rep()
		"settle":
			if _t >= SETTLE_TIME:
				_start_rep()
		"run":
			_tick()
	return false


func _prepare_rep() -> void:
	_rep += 1
	_rng.seed = (_base_seed + _rep) * 7919 + 17
	(_scene.get_node("Zombie") as Node3D).call("deactivate")
	for z in _zombies:
		z.call("deactivate")
	for n in _scene.get_tree().get_nodes_in_group("dbot_cabinet"):
		n.queue_free()
	_street.set("diff", BuildingDiff.new())
	_street.call("spawn_interiors")
	_phase = "settle"
	_t = 0.0


func _interior() -> Node3D:
	return (_street.get("interiors") as Dictionary)[HOME]


func _start_rep() -> void:
	var interior := _interior()
	var bang_rules := _scene.get_tree().get_first_node_in_group("barricade_rules")
	_bang_time = float((_zombies[0] as Node3D).get("tune_door_bang_time"))
	var door: Node3D = null
	for did: String in interior.get("doors"):
		var d: Node3D = (interior.get("doors") as Dictionary)[did]
		if bool(d.get("is_entry")):
			d.call("restore", DoorLogic.State.CLOSED, false, 0.0)
			door = d
		else:
			d.call("restore", DoorLogic.State.OPEN, false, 0.0)
	_openings.clear()
	_openings.append(door)
	var floor0: Node3D = (interior.get("floor_nodes") as Array)[0]
	for w in _scene.get_tree().get_nodes_in_group("window"):
		var wn := w as Node3D
		if floor0.is_ancestor_of(wn):
			(wn.get("barricade") as Object).call("restore", 0.0, 2, true)
			_openings.append(wn)
	# „Skříň“ za vstupními dveřmi: dřevo 60 kg (pravidlo 3, ≈ 23 výdrže), natočená podél dveří.
	var n: Vector3 = door.call("normal")
	var data := Item.new()
	data.id = &"dbot_cabinet"
	data.display_name = "skříň (bot)"
	data.size = Vector3(1.0, 1.9, 0.55)
	data.mass = 60.0
	data.material = Item.MaterialKind.WOOD
	var cab := (load(ITEM_SCENE) as PackedScene).instantiate() as Node3D
	cab.set("data", data)
	cab.add_to_group("dbot_cabinet")
	_scene.add_child(cab)
	cab.global_position = door.global_position - n * 0.4
	cab.global_rotation = Vector3(0.0, door.global_rotation.y, 0.0)
	for o in _openings:
		(o.get("barricade") as Object).call("refresh_now")
	var dp := door.global_position
	var inside := _nav_point(dp - n * 2.0)
	_player.call("reset_to", Vector3(inside.x, 0.1, inside.z))
	_st = {"bangs": 0, "home_bangs": 0, "bad": 0, "broken": 0, "max_age": 0.0, "noises": 0, "lured": {},
		"last_noise": -1.0, "closest": INF, "start_hp": _home_hp(), "bad_detail": ""}
	if _name == "D1":
		for i in _zombies.size():
			var z := _zombies[i]
			var p := Vector3(-FRONT_START_X + float(i / 2) * FRONT_GAP, 0.1,
				FRONT_Z + (1.2 if i % 2 == 0 else -1.2) + _rng.randf_range(-0.4, 0.4))
			z.set("fixed_wander_home", false)
			z.call("activate", p, -PI * 0.5, 0.0)
			_seed_zombie(z, i)
			z.call("set_front_target", Vector3(FRONT_START_X, 0.0, p.z), float(_cfg["front_speed"]))
	else:
		var front := Vector3(dp.x, 0.0, dp.z) + n * 6.0
		for i in _zombies.size():
			var z := _zombies[i]
			var home := front + Vector3(_rng.randf_range(-RESIDENT_SPREAD, RESIDENT_SPREAD), 0.0,
				_rng.randf_range(0.0, RESIDENT_SPREAD * 0.6))
			home = _nav_point(home)
			z.set("fixed_wander_home", true)
			z.set("wander_home", Vector3(home.x, 0.0, home.z))
			z.call("activate", Vector3(home.x, 0.1, home.z), _rng.randf_range(-PI, PI), 0.0)
			_seed_zombie(z, i)
	if bang_rules == null:
		printerr("[dbot] ve scéně chybí uzel Barricade (barricade_rules)")
	_phase = "run"
	_t = 0.0


func _seed_zombie(z: Node3D, i: int) -> void:
	var zrng: Variant = z.get("_rng")
	if zrng is RandomNumberGenerator:
		(zrng as RandomNumberGenerator).seed = (_base_seed + _rep) * 131 + i


func _nav_point(p: Vector3) -> Vector3:
	var map := _player.get_world_3d().navigation_map
	return NavigationServer3D.map_get_closest_point(map, p)


func _home_hp() -> float:
	var s := 0.0
	for o in _openings:
		if is_instance_valid(o):
			s += float((o.get("barricade") as Object).call("hp"))
	return s


func _tick() -> void:
	var lured: Dictionary = _st["lured"]
	for z in _zombies:
		if bool(z.get("active")) and float(z.call("bang_lure_age")) <= _bang_time:
			lured[z.name] = true
		for o in _openings:
			var d := Vector2(z.global_position.x - o.global_position.x, z.global_position.z - o.global_position.z)
			_st["closest"] = minf(float(_st["closest"]), d.length())
	if _name == "D1" and int(_st["noises"]) < int(_cfg["noises"]):
		var head_x := -INF
		for z in _zombies:
			head_x = maxf(head_x, z.global_position.x)
		var door := _openings[0]
		var due := head_x >= door.global_position.x - 4.0
		if due and (float(_st["last_noise"]) < 0.0 or _t - float(_st["last_noise"]) >= NOISE_GAP):
			root.get_node("Events").emit_signal("noise_emitted", _player.global_position, NOISE_RADIUS, _player)
			_st["noises"] = int(_st["noises"]) + 1
			_st["last_noise"] = _t
	if _t >= float(_cfg["duration"]):
		_end_rep()


func _on_banged(zombie: Node3D, barrier: Node3D) -> void:
	if _phase != "run":
		return
	_st["bangs"] = int(_st["bangs"]) + 1
	if _openings.has(barrier):
		_st["home_bangs"] = int(_st["home_bangs"]) + 1
	var age := float(zombie.call("bang_lure_age"))
	var reason := int(zombie.get("bang_reason"))
	_st["max_age"] = maxf(float(_st["max_age"]), age)
	var yes := reason == BarricadeLogic.Stimulus.PLAYER_SENSED or reason == BarricadeLogic.Stimulus.PLAYER_NOISE \
		or reason == BarricadeLogic.Stimulus.BARRIER_NOISE or reason == BarricadeLogic.Stimulus.LIGHT
	if not yes or age > _bang_time + 0.05:
		_st["bad"] = int(_st["bad"]) + 1
		_st["bad_detail"] = "%s stav %d důvod %d stáří %.1f s" % [zombie.name, int(zombie.get("state")), reason, age]


func _on_broken(opening: Node3D) -> void:
	if _phase == "run" and _openings.has(opening):
		_st["broken"] = int(_st["broken"]) + 1


func _end_rep() -> void:
	var r := {"rep": _rep, "bangs": _st["bangs"], "home_bangs": _st["home_bangs"], "bad": _st["bad"],
		"broken": _st["broken"], "max_age": snappedf(float(_st["max_age"]), 0.01), "noises": _st["noises"],
		"lured": (_st["lured"] as Dictionary).size(), "start_hp": snappedf(float(_st["start_hp"]), 0.1),
		"end_hp": snappedf(_home_hp(), 0.1),
		"closest": snappedf(float(_st["closest"]), 0.1)}
	r["ok"] = _passed(r)
	_results.append(r)
	print("[dbot] %s %d/%d: %s úderů %d (do domova %d), bez „ano“ %d, povolilo %d, přilákaných %d, hluků %d, "
		% [_name, _rep, _repeat, "OK" if bool(r["ok"]) else "FAIL", r["bangs"], r["home_bangs"], r["bad"],
		r["broken"], r["lured"], r["noises"]] + "výdrž %.1f → %.1f, max stáří podnětu %.1f s, nejblíž k otvoru %.1f m%s" % [
		r["start_hp"], r["end_hp"], r["max_age"], r["closest"], "" if int(r["bad"]) == 0 else " (%s)" % _st["bad_detail"]])
	if _rep >= _repeat:
		_finish()
	else:
		_prepare_rep()


func _passed(r: Dictionary) -> bool:
	if _name == "D3":
		return int(r["home_bangs"]) == 0
	return int(r["broken"]) == 0 and int(r["bad"]) == 0


func _finish() -> void:
	var ok := 0
	var bad := 0
	var broken := 0
	for r in _results:
		ok += 1 if bool(r["ok"]) else 0
		bad += int(r["bad"])
		broken += 1 if int(r["broken"]) > 0 else 0
	print("[dbot] %s souhrn: %d/%d splněno" % [_name, ok, _results.size()])
	if _name == "D1":
		print("[dbot] D1: nepovolilo %d/%d (kritérium ≥ 4/5), úderů bez „ano“ %d (kritérium 0)" % [
			_results.size() - broken, _results.size(), bad])
	else:
		var hb := 0
		for r in _results:
			hb += int(r["home_bangs"])
		print("[dbot] D3: úderů do otvorů domova %d (kritérium 0)" % hb)
	if _out != "":
		var f := FileAccess.open(_out, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(_results, "  "))
	var need := ceili(float(_results.size()) * 0.8) if _name == "D1" else _results.size()
	quit(0 if ok >= need and bad == 0 else 1)
