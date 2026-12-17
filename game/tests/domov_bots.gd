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
##   DZ Zatloukání (kontrola kroku 3, ne bot ze spec): hráč s prknem v ruce a kladivem v batohu drží E u okna
##       (1 prkno, 4 údery, první do 100 ms), puštění E úkon zruší, zombie za zatlučeným oknem hráče nevidí,
##       ale hluk přes prkna slyší, odbití prkna ze dveří vrátí prkno do ruky.
##   DP Tlačení (kontrola kroku 4): hráč drží E u skříně (stojí u vstupní stěny vedle dveří) a jde k dveřím.
##       Skříň dojede před dveře a otvor ji počítá (pravidlo 17), hráč nejde rychleji než rychlost tlačení,
##       šoupání je hluk hráče, skříň nevyjede ze stěny ven a poloha je v `BuildingDiff`.
## Výstup: řádky `[dbot] …`, souhrn a s `--out=<soubor>` JSON výsledků.

const SCENE := "res://scenes/building/interior_street.tscn"
const ZOMBIE_SCENE := "res://scenes/zombie/zombie.tscn"
const ITEM_SCENE := "res://scenes/items/pickup_item.tscn"
const DoorLogic := preload("res://scripts/building/door_logic.gd")
const BarricadeLogic := preload("res://scripts/building/barricade_logic.gd")
const BuildingDiff := preload("res://scripts/building/building_diff.gd")
const BotPlan := preload("res://scripts/debug/bot_plan.gd")

const HOME := "dum1"
## Tloušťka zdí interiéru (`BuildingBuild.WALL_T`).
const WALL_T: float = 0.2
const SETTLE_TIME: float = 0.5
const SCENARIOS: Dictionary = {
	"D1": {"zombies": 10, "noises": 2, "duration": 110.0, "front_speed": 1.3},
	"D3": {"zombies": 8, "noises": 0, "duration": 600.0},
	"DZ": {"zombies": 1, "noises": 0, "duration": 30.0},
	"DP": {"zombies": 1, "noises": 0, "duration": 20.0},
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
	# Skříň domova (`Pushable`, 60 kg dřevo, pravidlo 3 ≈ 23 výdrže) přisunutá za vstupní dveře, natočená podél nich.
	var n: Vector3 = door.call("normal")
	var cab := _cabinet()
	var half: Vector2 = cab.call("half_extents")
	cab.call("place", door.global_position - n * (half.y + 0.12), door.global_rotation.y)
	for o in _openings:
		(o.get("barricade") as Object).call("refresh_now")
	var dp := door.global_position
	var inside := _nav_point(dp - n * 2.0)
	_player.call("reset_to", Vector3(inside.x, 0.1, inside.z))
	_st = {"bangs": 0, "home_bangs": 0, "bad": 0, "broken": 0, "max_age": 0.0, "noises": 0, "lured": {},
		"last_noise": -1.0, "closest": INF, "start_hp": _home_hp(), "bad_detail": ""}
	if _name == "DZ":
		_start_dz(door, n)
	elif _name == "DP":
		_start_dp(door, n)
	elif _name == "D1":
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
	if _name == "DZ":
		_tick_dz()
		return
	if _name == "DP":
		_tick_dp()
		return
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
	if _st.has("fails"):
		r["fails"] = _st["fails"]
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
	if _name == "DZ" or _name == "DP":
		return (r.get("fails", []) as Array).is_empty()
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
	elif _name == "D3":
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


# --- DZ: zatloukání a odbíjení ---------------------------------------------------------------------

func _cabinet() -> Node3D:
	return (_street.get("furniture") as Dictionary)[HOME + "/skrin"]


func _start_dz(door: Node3D, n: Vector3) -> void:
	var cab := _cabinet()
	var home: Transform3D = cab.get("home")
	cab.call("place", home.origin, home.basis.get_euler().y)
	var w := _openings[1]
	(w.get("barricade") as Object).call("restore", 0.0, 0, true)
	(door.get("barricade") as Object).call("restore", 0.0, 1, true)
	(door as Object).call("barricade_refresh")
	(w as Object).call("barricade_refresh")
	var wn: Vector3 = w.call("normal")
	var at := _nav_point(w.global_position - wn * 0.9)
	_player.call("reset_to", Vector3(at.x, 0.1, at.z))
	_face(w.global_position)
	var melee: Object = _player.get("melee")
	var inv: Object = _player.get("inventory")
	inv.call("stash", _make_item("res://data/items/hammer.tres"), 0)
	melee.call("give_in_hand", _make_item("res://data/items/prkna.tres"))
	_st["stage"] = "board"
	_st["stage_t"] = 0.0
	_st["hammer"] = []
	_st["fails"] = []
	_st["door_n"] = n
	_st["door"] = door
	_hold_e(true)
	if not root.get_node("Events").is_connected("barricade_hammered", _on_hammered):
		root.get_node("Events").connect("barricade_hammered", _on_hammered)


func _on_hammered(_opening: Node3D, _actor: Node3D) -> void:
	if _st.has("hammer"):
		(_st["hammer"] as Array).append(_t - float(_st["stage_t"]))


func _make_item(path: String) -> Node3D:
	var item := (load(ITEM_SCENE) as PackedScene).instantiate() as Node3D
	item.set("data", load(path))
	_scene.add_child(item)
	item.global_position = _player.global_position
	return item


func _face(at: Vector3) -> void:
	var to := at - _player.global_position
	_player.call("face_now", atan2(-to.x, -to.z))


func _hold_e(on: bool) -> void:
	Input.action_release("interact")
	if on:
		var ev := InputEventAction.new()
		ev.action = "interact"
		ev.pressed = true
		Input.parse_input_event(ev)


func _check(ok: bool, what: String) -> void:
	print("[dbot] %s %s: %s" % [_name, "ok  " if ok else "FAIL", what])
	if not ok:
		(_st["fails"] as Array).append(what)


func _next(stage: String) -> void:
	_st["stage"] = stage
	_st["stage_t"] = _t
	_st["hammer"] = []


func _tick_dz() -> void:
	var w := _openings[1]
	var wb: Object = w.get("barricade")
	var melee: Object = _player.get("melee")
	var tune: Dictionary = wb.call("tune")
	var since := _t - float(_st["stage_t"])
	var z := _zombies[0]
	match String(_st["stage"]):
		"board":
			_face(w.global_position)
			if since >= float(tune["board_time"]) + 0.4:
				_hold_e(false)
				var hits: Array = _st["hammer"]
				_check(int(wb.get("boards")) == 1, "okno má po %.1f s držení E 1 prkno (má %d)" % [since,
					int(wb.get("boards"))])
				_check(melee.call("hand_item") == null, "prkno z ruky zmizelo")
				_check(hits.size() == int(tune["board_hits"]), "%d úderů kladiva (bylo %d)" % [
					int(tune["board_hits"]), hits.size()])
				_check(not hits.is_empty() and float(hits[0]) <= 0.1, "první úder do 100 ms (%s)" % [
					str(hits[0]) if not hits.is_empty() else "-"])
				_check(int(w.get("state")) == 2, "okno je BOARDED")
				melee.call("give_in_hand", _make_item("res://data/items/prkna.tres"))
				_next("cancel")
				_hold_e(true)
		"cancel":
			_face(w.global_position)
			if since >= 1.0 and Input.is_action_pressed("interact"):
				_hold_e(false)
			if since >= 1.4:
				_check(int(wb.get("boards")) == 1, "puštění E po 1 s: prkno nepřibyto")
				_check(melee.call("hand_item") != null, "puštění E: prkno zůstalo v ruce")
				var wn: Vector3 = w.call("normal")
				var zp := _nav_point(w.global_position + wn * 3.0)
				z.call("activate", Vector3(zp.x, 0.1, zp.z), atan2(wn.x, wn.z), 0.0)
				_st["saw"] = false
				_next("sight")
		"sight":
			_st["saw"] = bool(_st["saw"]) or bool(z.get("sees_target"))
			if since >= 3.0:
				_check(not bool(_st["saw"]), "zombie 3 m za zatlučeným oknem hráče nevidí")
				var wn: Vector3 = w.call("normal")
				var zp := _nav_point(w.global_position + wn * 5.5)
				z.call("deactivate")
				z.call("activate", Vector3(zp.x, 0.1, zp.z), atan2(-wn.x, -wn.z), 0.0)
				_next("hear")
		"hear":
			if since >= 0.5 and not bool(_st.get("noised", false)):
				_st["noised"] = true
				root.get_node("Events").emit_signal("noise_emitted", _player.global_position, 8.0, _player)
			if since >= 1.0:
				_check(float(z.get("last_noise_age")) < 1.0, "zombie 5,5 m za prkny slyší hluk 8 m (prkna netlumí)")
				z.call("deactivate")
				melee.call("drop")
				var door: Node3D = _st["door"]
				var n: Vector3 = _st["door_n"]
				var at := _nav_point(door.global_position - n * 1.0)
				# reset_to vyprázdní batoh: kladivo zpátky do batohu.
				_player.call("reset_to", Vector3(at.x, 0.1, at.z))
				(_player.get("inventory") as Object).call("stash", _make_item("res://data/items/hammer.tres"), 0)
				_face(door.global_position)
				_next("unboard")
		"unboard":
			var door: Node3D = _st["door"]
			_face(door.global_position)
			if since >= 0.3 and not bool(_st.get("pressed", false)):
				_st["pressed"] = true
				_hold_e(true)
			var db: Object = door.get("barricade")
			if since >= 0.3 + float(tune["unboard_time"]) + 0.4:
				_hold_e(false)
				_check(int(db.get("boards")) == 0, "dveře po odbití bez prken (mají %d)" % int(db.get("boards")))
				var hand: Variant = melee.call("hand_item")
				_check(hand != null and (hand as Node3D).get("data").get("tags").has("barricade"),
					"odbité prkno je v ruce")
				_check((_st["hammer"] as Array).size() >= 1, "odbíjení je hlučné (%d úderů)" % (
					_st["hammer"] as Array).size())
				_end_rep()


# --- DP: tlačení skříně před dveře --------------------------------------------------------------------

func _start_dp(door: Node3D, n: Vector3) -> void:
	var cab := _cabinet()
	var home: Transform3D = cab.get("home")
	cab.call("place", home.origin, home.basis.get_euler().y)
	var half: Vector2 = cab.call("half_extents")
	# Cíl: skříň těsně za vstupními dveřmi; hráč stojí za ní na opačné straně a tlačí ji k cíli.
	var target := door.global_position - n * (WALL_T * 0.5 + half.y + 0.05)
	var dir := target - home.origin
	dir.y = 0.0
	dir = dir.normalized()
	var ax := home.basis.x
	var az := home.basis.z
	var ext := absf(ax.dot(dir)) * half.x + absf(az.dot(dir)) * half.y
	var at := home.origin - dir * (ext + 0.45)
	_player.call("reset_to", Vector3(at.x, 0.1, at.z))
	_face(home.origin)
	print("[dbot] DP skříň z %s k %s (%.2f m)" % [home.origin, target, (target - home.origin).length()])
	_st["fails"] = []
	_st["dir"] = dir
	_st["target"] = target
	_st["n"] = n
	_st["door"] = door
	_st["home"] = home.origin
	_st["stage"] = "push"
	_st["stage_t"] = 0.0
	_st["push_noises"] = 0
	_st["max_speed"] = 0.0
	_st["max_out"] = -INF
	_st["pressed"] = false
	var ev: Object = root.get_node("Events")
	if not ev.is_connected("noise_emitted", _on_dp_noise):
		ev.connect("noise_emitted", _on_dp_noise)


func _on_dp_noise(_pos: Vector3, _radius: float, source: Node) -> void:
	if _name == "DP" and _st.has("push_noises") and source == _player and String(_st.get("stage", "")) == "push":
		_st["push_noises"] = int(_st["push_noises"]) + 1


func _tick_dp() -> void:
	var cab := _cabinet()
	var door: Node3D = _st["door"]
	var n: Vector3 = _st["n"]
	var dir: Vector3 = _st["dir"]
	var target: Vector3 = _st["target"]
	var half: Vector2 = cab.call("half_extents")
	var since := _t - float(_st["stage_t"])
	var melee: Object = _player.get("melee")
	match String(_st["stage"]):
		"push":
			if not bool(_st["pressed"]):
				_face(cab.global_position)
			if since >= 0.2 and not bool(_st["pressed"]):
				_st["pressed"] = true
				_hold_e(true)
			var rel := cab.global_position - door.global_position
			# Vnější líc skříně proti vnitřnímu líci vstupní stěny (> 0 = vyjela ze stěny ven).
			var out_ext := absf(cab.global_transform.basis.x.dot(n)) * half.x \
				+ absf(cab.global_transform.basis.z.dot(n)) * half.y
			_st["max_out"] = maxf(float(_st["max_out"]), rel.dot(n) + out_ext + WALL_T * 0.5)
			if bool(melee.call("is_pushing")):
				var v := Vector2(_player.get("velocity").x, _player.get("velocity").z).length()
				_st["max_speed"] = maxf(float(_st["max_speed"]), v)
			if since >= 0.3:
				var input := BotPlan.move_input(Vector2(dir.x, dir.z), float(_player.get("camera_yaw")))
				_set_axis("move_right", "move_left", input.x)
				_set_axis("move_back", "move_forward", input.y)
			var done := (target - cab.global_position).dot(dir) < 0.05
			if done or since > 10.0:
				for a in ["move_left", "move_right", "move_forward", "move_back"]:
					Input.action_release(a)
				_hold_e(false)
				_st["done"] = done
				_st["push_t"] = since
				_st["stage"] = "end"
				_st["stage_t"] = _t
		"end":
			if since < 0.3:
				return
			var tune: Dictionary = (door.get("barricade") as Object).call("tune")
			var cap := BarricadeLogic.push_speed(60.0, tune)
			var moved := (cab.global_position - Vector3(_st["home"])).length()
			_check(bool(_st["done"]), "skříň dojela před dveře za %.1f s (posun %.2f m)" % [float(_st["push_t"]), moved])
			_check(float(_st["max_speed"]) <= cap + 0.05, "hráč při tlačení ≤ %.2f m/s (max %.2f)" % [cap,
				float(_st["max_speed"])])
			_check(int(_st["push_noises"]) >= 2, "šoupání je hluk hráče (%d pulzů)" % int(_st["push_noises"]))
			_check(float(_st["max_out"]) <= 0.02, "skříň nevyjela ze stěny ven (%.3f m)" % float(_st["max_out"]))
			_check(not bool(melee.call("is_pushing")), "puštění E tlačení ukončí")
			var b: Object = door.get("barricade")
			b.call("refresh_now")
			_check((b.call("blocking_items") as Array).has(cab), "otvor skříň počítá (pravidlo 17)")
			var diff: Object = _street.get("diff")
			_check(bool(diff.call("has_furniture", HOME + "/skrin")) and Vector3((diff.call("furniture",
				HOME + "/skrin") as Dictionary)["pos"]).distance_to(cab.global_position) < 0.01,
				"poloha skříně je v BuildingDiff")
			_end_rep()


func _set_axis(positive: String, negative: String, value: float) -> void:
	if value > 0.0:
		Input.action_press(positive, value)
		Input.action_release(negative)
	else:
		Input.action_press(negative, -value)
		Input.action_release(positive)
