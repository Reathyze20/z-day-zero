extends SceneTree
## Boti interiérů (0.0.5a, docs/design/interiery.md kap. 6.3; není to unit test, runner ho nespouští):
##   godot --headless --fixed-fps 60 --path game -s res://tests/interior_bots.gd -- \
##     --scenario=I1 --repeat=20 --seed=1000 [--out=<soubor .md>] [--lead=<m>: náskok zombie místo výchozího]
## Hraje testovací ulici (`interior_street.tscn`) jen přes vstupy hráče (pohyb, sprint, E) a vypíše
## souhrn proti kritériím. Cestu hledá bot ve stejné navigaci jako zombie (jen jako člověk, který ví kam).
##   I1  bot vběhne do dvoupatrového domu a vyjde nahoru, zombie v CHASE 6 m za ním.
##       Kritérium: zombie dojde do patra 20/20, nikde nestojí > 2 s.
##   I2  bot vběhne do domu, zabouchne vstupní dveře a schová se mimo okna.
##       Kritérium: nechycen 20/20, zombie bouchá a přejde do SEARCH 20/20, průchod zavřenými dveřmi 0×.
##   I3  bot stojí u okna v přízemí (dveře otevřené), zombie venku 8 m za oknem ho vidí.
##       Kritérium: zombie najde cestu dveřmi a chytí ho ≥ 18/20.
##   I3z totéž se zavřenými vstupními dveřmi. Kritérium: zombie bouchá do okna 20/20, dovnitř 0×.
##   I4  bot páčí zamčené vstupní dveře, zombie (WANDER) v doslechu 7 m za rohem domu (zeď tlumí).
##   I4o totéž, zombie 12 m daleko na volném prostranství (bez zdi mezi).
##       Kritérium obou: zombie u dveří do `PRY_WINDOW` s po prasknutí v ≥ 10/20 (páčení je sázka).

const SCENE := "res://scenes/building/interior_street.tscn"
const Plan := preload("res://scripts/building/building_plan.gd")
const DoorLogic := preload("res://scripts/building/door_logic.gd")
const BotPlan := preload("res://scripts/debug/bot_plan.gd")
const BuildingDiff := preload("res://scripts/building/building_diff.gd")

const SETTLE_TIME: float = 0.4
const STALL_WINDOW: float = 2.0
const STALL_SPEED: float = 0.3
const CORNER_REACH: float = 0.45
const REPATH_TIME: float = 0.4
const CHASE := 2
const SEARCH := 3
const ATTACK := 4

const SCENARIOS: Dictionary = {
	"I1": {"building": "dum2", "lead": 6.0, "limit": 30.0},
	"I2": {"building": "dum1", "lead": 8.0, "limit": 30.0},
	"I3": {"building": "dum1", "lead": 8.0, "limit": 40.0},
	"I3z": {"building": "dum1", "lead": 8.0, "limit": 30.0},
	"I4": {"building": "dum1", "lead": 7.0, "limit": 25.0, "place": "corner"},
	"I4o": {"building": "dum1", "lead": 12.0, "limit": 25.0, "place": "open"},
}
## I4: okno po prasknutí dveří, do kdy se příchod zombie počítá (s).
const PRY_WINDOW: float = 6.0
## I4: odstup zombie od boční zdi domu (m).
const CORNER_OFFSET: float = 1.5
## I4: zombie „přišla“, když je k botovi blíž než tohle (m).
const CAME_DISTANCE: float = 2.5

var _scene: Node
var _street: Node
var _player: Node3D
var _zombie: Node3D
var _name: String = "I1"
var _cfg: Dictionary = {}
var _repeat: int = 20
var _base_seed: int = 1000
var _out: String = ""
var _rep: int = 0
var _rng := RandomNumberGenerator.new()
var _clock: float = 0.0
var _phase: String = "boot"
var _t: float = 0.0
var _st: Dictionary = {}
var _results: Array[Dictionary] = []
var _path: PackedVector3Array = PackedVector3Array()
var _path_i: int = 0
var _repath_t: float = 0.0
var _lead_override: float = 0.0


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
		elif arg.begins_with("--lead="):
			_lead_override = arg.trim_prefix("--lead=").to_float()
	if not SCENARIOS.has(_name):
		printerr("[ibot] neznámý scénář %s" % _name)
		quit(2)
		return
	_cfg = (SCENARIOS[_name] as Dictionary).duplicate()
	if _lead_override > 0.0:
		_cfg["lead"] = _lead_override
	_scene = (load(SCENE) as PackedScene).instantiate()
	_scene.get_node("RunRecorder").set("output_dir", "user://runs_interior_bots")
	root.add_child(_scene)
	current_scene = _scene
	_street = _scene.get_node("Street")
	_player = _scene.get_node("Player") as Node3D
	_zombie = _scene.get_node("Zombie") as Node3D
	var e: Object = root.get_node("Events")
	e.connect("player_grabbed", _on_grabbed)
	e.connect("grapple_started", _on_grabbed)
	e.connect("zombie_banged", _on_banged)
	e.connect("zombie_state_changed", _on_zombie_state)
	print("[ibot] %s × %d (seed %d)" % [_name, _repeat, _base_seed])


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
			_tick(delta)
	return false


# --- Opakování ---------------------------------------------------------------

func _prepare_rep() -> void:
	_rep += 1
	_rng.seed = (_base_seed + _rep) * 7919 + 17
	_release_moves()
	_street.set("diff", BuildingDiff.new())
	_street.call("spawn_interiors")
	_zombie.call("deactivate")
	_phase = "settle"
	_t = 0.0


func _interior() -> Node3D:
	return (_street.get("interiors") as Dictionary)[String(_cfg["building"])]


## Vstupní dveře k ulici (dum1 má od 0.0.7 i zadní dveře do dvora, Domov 38).
func _entry_door() -> Node3D:
	return _street.call("main_entry", String(_cfg["building"]))


func _start_rep() -> void:
	var interior := _interior()
	# Všechny dveře budovy otevřené: test je o schodech, oknech a vstupních dveřích, ne o hledání klíčů.
	for did: String in interior.get("doors"):
		(interior.get("doors") as Dictionary)[did].call("restore", DoorLogic.State.OPEN, false, 0.0)
	var door := _entry_door()
	# Zadní dveře (Domov 38) zamčené: scénáře 0.0.5a počítají s jediným vstupem, jako dřív zeď.
	for did: String in interior.get("doors"):
		var other: Node3D = (interior.get("doors") as Dictionary)[did]
		if bool(other.get("is_entry")) and other != door:
			other.call("restore", DoorLogic.State.LOCKED, false, 0.0)
	if _name == "I3z":
		door.call("restore", DoorLogic.State.CLOSED, false, 0.0)
	elif _name.begins_with("I4"):
		door.call("restore", DoorLogic.State.LOCKED, false, 0.0)
	var n: Vector3 = door.call("normal")
	var dp := door.global_position
	var j := Vector3(_rng.randf_range(-0.3, 0.3), 0.0, _rng.randf_range(-0.3, 0.3))
	var p := dp + n * 3.0 + j
	var keep := {}
	var zp := dp + n * (3.0 + float(_cfg["lead"]))
	if _name == "I3" or _name == "I3z":
		var w := _far_window()
		var wn: Vector3 = w.call("normal")
		var wp := Vector3(w.global_position.x, 0.0, w.global_position.z)
		p = wp - wn * 0.8 + Vector3(j.x, 0.0, j.z) * 0.3
		zp = wp + wn * float(_cfg["lead"]) + j
		keep["window"] = w
	elif _name.begins_with("I4"):
		p = dp + n * 0.9 + Vector3(j.x, 0.0, j.z) * 0.3
		var rect := _footprint_rect(interior.get("plan"))
		var t := Vector3(n.z, 0.0, -n.x)
		# Boční zeď domu: nejmenší průmět rohu půdorysu na tečnu dveří (záporný = vlevo od dveří).
		var side := INF
		for corner: Vector2 in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
				Vector2(rect.position.x, rect.end.y)]:
			side = minf(side, (interior.to_global(Vector3(corner.x, 0.0, corner.y)) - dp).dot(t))
		var lead := float(_cfg["lead"])
		if String(_cfg["place"]) == "corner":
			# Za rohem: kousek od boční zdi, za linií průčelí, vzdušnou čarou `lead` od dveří (zeď mezi).
			var dx := absf(side) + CORNER_OFFSET
			var dz := sqrt(maxf(lead * lead - dx * dx, 0.0))
			zp = dp - t * dx - n * dz + j * 0.5
		else:
			# Volné prostranství: na ulici před domem, bokem, bez zdi mezi zombií a dveřmi.
			zp = dp + n * 3.0 + t * sqrt(maxf(lead * lead - 9.0, 0.0)) + j
	_player.call("reset_to", Vector3(p.x, 0.1, p.z))
	_zombie.set("wander_home", Vector3(zp.x, 0.0, zp.z))
	_zombie.call("activate", Vector3(zp.x, 0.1, zp.z), atan2(-(p.x - zp.x), -(p.z - zp.z)), 0.0)
	var zrng: Variant = _zombie.get("_rng")
	if zrng is RandomNumberGenerator:
		(zrng as RandomNumberGenerator).seed = _base_seed + _rep
	if not _name.begins_with("I4"):
		_zombie.call("start_chase", _player)
	_st = {"grabbed": false, "banged": 0, "window_bangs": 0, "search": false, "max_stall": 0.0, "stall": 0.0,
		"top_floor": false, "passage": 0, "closed": false, "closed_t": -1.0, "stage": "in", "inside_closed": 0.0,
		"came": false, "pried_t": -1.0, "zombie_inside": false}
	_st.merge(keep, true)
	if _name == "I1" or _name == "I2":
		_set_goal(_goal_point())
	else:
		_path = PackedVector3Array()
		_path_i = 0
		_st["stage"] = "stand"
	_phase = "run"
	_t = 0.0


## I3: okno přízemí nejdál od vstupních dveří.
func _far_window() -> Node3D:
	var door := _entry_door()
	var best: Node3D = null
	var best_d := -1.0
	var floor0: Node3D = _interior().get("floor_nodes")[0]
	for child in floor0.get_children():
		if child.is_in_group("window"):
			var d := (child as Node3D).global_position.distance_to(door.global_position)
			if d > best_d:
				best_d = d
				best = child
	return best


func _end_rep(reason: String) -> void:
	_release_moves()
	var r := _st.duplicate()
	r["reason"] = reason
	r["rep"] = _rep
	r["t"] = snappedf(_t, 0.01)
	r.erase("window")
	r["ok"] = _rep_ok(r)
	_results.append(r)
	print("[ibot] %s %d/%d: %s %s za %.1f s, max stání %.1f s, bouchání %d, SEARCH %s, průchod %d" % [
		_name, _rep, _repeat, "OK" if r["ok"] else "FAIL", reason, _t, float(r["max_stall"]), int(r["banged"]),
		r["search"], int(r["passage"])])
	if _rep >= _repeat:
		_finish()
		return
	_prepare_rep()


func _rep_ok(r: Dictionary) -> bool:
	if _name == "I1":
		return bool(r["top_floor"]) and float(r["max_stall"]) <= STALL_WINDOW
	if _name == "I3":
		return bool(r["grabbed"])
	if _name == "I3z":
		return int(r["window_bangs"]) > 0 and not bool(r["zombie_inside"])
	if _name.begins_with("I4"):
		return bool(r["came"])
	return not bool(r["grabbed"]) and int(r["banged"]) > 0 and bool(r["search"]) and int(r["passage"]) == 0


func _finish() -> void:
	var ok := 0
	for r in _results:
		ok += 1 if bool(r["ok"]) else 0
	var lines: PackedStringArray = []
	lines.append("[ibot] %s souhrn: %d/%d splněno" % [_name, ok, _results.size()])
	if _name == "I1":
		var top := 0
		var worst := 0.0
		for r in _results:
			top += 1 if bool(r["top_floor"]) else 0
			worst = maxf(worst, float(r["max_stall"]))
		lines.append("[ibot] I1: zombie v patře %d/%d, nejdelší stání %.1f s (kritérium 20/20, ≤ 2 s)" % [top,
			_results.size(), worst])
	elif _name == "I3":
		lines.append("[ibot] I3: chycen %d/%d (kritérium ≥ 18/20)" % [ok, _results.size()])
	elif _name == "I3z":
		var inside := 0
		for r in _results:
			inside += 1 if bool(r["zombie_inside"]) else 0
		lines.append("[ibot] I3z: bouchá do okna %d/%d, dovnitř %d× (kritérium 20/20, 0×)" % [ok, _results.size(),
			inside])
	elif _name.begins_with("I4"):
		lines.append("[ibot] %s: zombie u dveří do %.0f s po prasknutí %d/%d (kritérium ≥ 50 %%)" % [_name, PRY_WINDOW,
			ok, _results.size()])
	else:
		var free := 0
		var bang := 0
		var search := 0
		var passage := 0
		var closed := 0
		for r in _results:
			free += 0 if bool(r["grabbed"]) else 1
			bang += 1 if int(r["banged"]) > 0 else 0
			search += 1 if bool(r["search"]) else 0
			passage += int(r["passage"])
			closed += 1 if bool(r["closed"]) else 0
		lines.append("[ibot] I2: nechycen %d/%d, bouchá %d/%d, SEARCH %d/%d, průchod %d×, zavřeno %d/%d" % [free,
			_results.size(), bang, _results.size(), search, _results.size(), passage, closed, _results.size()])
	for l in lines:
		print(l)
	if _out != "":
		var f := FileAccess.open(_out, FileAccess.WRITE)
		if f != null:
			f.store_string("\n".join(lines) + "\n\n")
			for r in _results:
				f.store_line(JSON.stringify(r))
	_zombie.call("deactivate")
	_scene.queue_free()
	_scene = null
	quit(0)


# --- Průběh ------------------------------------------------------------------

func _tick(delta: float) -> void:
	_track_zombie(delta)
	if bool(_st["grabbed"]):
		if _name.begins_with("I4"):
			_st["came"] = float(_st["pried_t"]) < 0.0 or _t <= float(_st["pried_t"]) + PRY_WINDOW
		_end_rep("chycen")
		return
	if _name.begins_with("I4"):
		_tick_pry()
		return
	if _name == "I3" or _name == "I3z":
		_release_moves()
		var to := _zombie.global_position - _player.global_position
		_player.call("face_now", atan2(-to.x, -to.z))
		if _name == "I3z" and int(_st["window_bangs"]) > 0 and _t - float(_st.get("first_bang_t", _t)) > 4.0:
			_end_rep("bouchá do okna")
			return
	if _name == "I1" and bool(_st["top_floor"]):
		_end_rep("zombie v patře")
		return
	if _t >= float(_cfg["limit"]):
		_end_rep("limit")
		return
	if _name == "I2":
		_tick_close(delta)
	_follow(delta)


## I4: drží E u zamčených dveří, dokud nepraskne; pak čeká `PRY_WINDOW` s.
func _tick_pry() -> void:
	var door := _entry_door()
	for a in ["move_left", "move_right", "move_forward", "move_back", "sprint", "sneak"]:
		Input.action_release(a)
	var me := _player.global_position
	var zd := Vector2(_zombie.global_position.x - me.x, _zombie.global_position.z - me.z).length()
	if zd <= CAME_DISTANCE and absf(_zombie.global_position.y - me.y) < 1.5 and not bool(_st["came"]) \
			and (float(_st["pried_t"]) < 0.0 or _t <= float(_st["pried_t"]) + PRY_WINDOW):
		_st["came"] = true
		_st["came_t"] = _t - float(_st["pried_t"]) if float(_st["pried_t"]) >= 0.0 else -1.0
	if float(_st["pried_t"]) < 0.0:
		if int(door.get("state")) == DoorLogic.State.OPEN:
			_st["pried_t"] = _t
			Input.action_release("interact")
			return
		var to := door.global_position - me
		_player.call("face_now", atan2(-to.x, -to.z))
		if not bool(door.call("is_prying")):
			Input.action_release("interact")
			var ev := InputEventAction.new()
			ev.action = "interact"
			ev.pressed = true
			Input.parse_input_event(ev)
		return
	if bool(_st["came"]) or _t > float(_st["pried_t"]) + PRY_WINDOW:
		_end_rep("přišla" if bool(_st["came"]) else "nepřišla")


## I2: dojde za práh, otočí se ke dveřím, zabouchne a schová se.
func _tick_close(_delta: float) -> void:
	var door := _entry_door()
	if String(_st["stage"]) == "in" and _path_i >= _path.size():
		_st["stage"] = "close"
		_release_moves()
	if String(_st["stage"]) == "close":
		var to := door.global_position - _player.global_position
		_player.call("face_now", atan2(-to.x, -to.z))
		if bool(door.call("is_closed")):
			_st["closed"] = true
			_st["closed_t"] = _t
			_st["stage"] = "hide"
			_set_goal(_hide_point())
		elif not bool(_st.get("pressed", false)) or _t - float(_st.get("press_t", 0.0)) > 0.6:
			_press("interact")
			_st["pressed"] = true
			_st["press_t"] = _t


func _follow(delta: float) -> void:
	if String(_st.get("stage", "")) == "close":
		return
	_repath_t -= delta
	if _repath_t <= 0.0 and _st.has("goal"):
		_set_goal(_st["goal"])
	while _path_i < _path.size():
		var c := _path[_path_i]
		var d := Vector2(c.x - _player.global_position.x, c.z - _player.global_position.z)
		if d.length() > CORNER_REACH or absf(c.y - _player.global_position.y) > 1.2:
			break
		_path_i += 1
	if _path_i >= _path.size():
		_release_moves()
		return
	var c := _path[_path_i]
	var to := Vector2(c.x - _player.global_position.x, c.z - _player.global_position.z)
	var input := BotPlan.move_input(to, float(_player.get("camera_yaw")))
	_set_axis("move_right", "move_left", input.x)
	_set_axis("move_back", "move_forward", input.y)
	_hold("sprint", true)


func _set_goal(goal: Vector3) -> void:
	_st["goal"] = goal
	var map := _player.get_world_3d().navigation_map
	_path = NavigationServer3D.map_get_path(map, _player.global_position, goal, true)
	_path_i = 1 if _path.size() > 1 else 0
	_repath_t = REPATH_TIME


## Cíl bota: I1 místnost v nejvyšším patře nejdál od schodů, I2 bod 1,3 m za prahem dveří.
func _goal_point() -> Vector3:
	var interior := _interior()
	var plan: Dictionary = interior.get("plan")
	if _name == "I1":
		var f := int(plan["floors"]) - 1
		var stairs: Dictionary = plan["stairs"]
		var sc: Vector2 = (stairs["rect"] as Rect2).get_center() if not stairs.is_empty() else Vector2.ZERO
		var best := Vector2.ZERO
		var best_d := -1.0
		for r: Dictionary in plan["rooms"]:
			if int(r["kind"]) == Plan.RoomKind.STAIRS:
				continue
			var c := (r["rect"] as Rect2).get_center()
			if c.distance_to(sc) > best_d:
				best_d = c.distance_to(sc)
				best = c
		return interior.to_global(Vector3(best.x, float(f) * Plan.FLOOR_H, best.y))
	var door := _entry_door()
	return door.global_position - (door.call("normal") as Vector3) * 1.3


## I2: bod v přízemí nejdál od oken a vstupních dveří (mřížka 0,5 m v místnostech).
func _hide_point() -> Vector3:
	var interior := _interior()
	var plan: Dictionary = interior.get("plan")
	var marks: Array[Vector2] = []
	for w: Dictionary in plan["windows"]:
		marks.append(((w["a"] as Vector2) + (w["b"] as Vector2)) * 0.5)
	for d: Dictionary in plan["doors"]:
		if bool(d["entry"]):
			marks.append(((d["a"] as Vector2) + (d["b"] as Vector2)) * 0.5)
	var best := Vector2.ZERO
	var best_d := -1.0
	for r: Dictionary in plan["rooms"]:
		if int(r["kind"]) == Plan.RoomKind.STAIRS:
			continue
		var rr: Rect2 = r["rect"]
		var x := rr.position.x + 0.6
		while x <= rr.end.x - 0.6:
			var y := rr.position.y + 0.6
			while y <= rr.end.y - 0.6:
				var p := Vector2(x, y)
				var m := INF
				for k in marks:
					m = minf(m, p.distance_to(k))
				if m > best_d:
					best_d = m
					best = p
				y += 0.5
			x += 0.5
	return interior.to_global(Vector3(best.x, 0.0, best.y))


func _track_zombie(delta: float) -> void:
	var zp := _zombie.global_position
	if zp.y >= Plan.FLOOR_H - 0.5:
		_st["top_floor"] = true
	# Stání: souvislá doba, kdy zombie v CHASE (ne při bouchání, chycení) jde pomaleji než 0,3 m/s.
	var v := (_zombie as CharacterBody3D).velocity
	var zstate := int(_zombie.get("state"))
	var waiting := zstate != CHASE or bool(_zombie.call("is_banging")) or bool(_st["grabbed"])
	if not waiting and Vector2(v.x, v.z).length() < STALL_SPEED:
		_st["stall"] = float(_st["stall"]) + delta
	else:
		_st["stall"] = 0.0
	_st["max_stall"] = maxf(float(_st["max_stall"]), float(_st["stall"]))
	var zl := _interior().to_local(zp)
	if _footprint_rect(_interior().get("plan")).grow(-0.3).has_point(Vector2(zl.x, zl.z)):
		_st["zombie_inside"] = true
	if _name == "I2":
		var door := _entry_door()
		var interior := _interior()
		var local := interior.to_local(zp)
		var rect := _footprint_rect(interior.get("plan"))
		var inside := rect.grow(-0.3).has_point(Vector2(local.x, local.z))
		if inside and bool(door.call("is_closed")):
			_st["inside_closed"] = float(_st["inside_closed"]) + delta
			# Zombie uvnitř, zatímco dveře jsou zavřené déle než 0,5 s = průchod zavřenými dveřmi.
			if float(_st["closed_t"]) >= 0.0 and _t - float(_st["closed_t"]) > 0.5 and int(_st["passage"]) == 0:
				_st["passage"] = 1
		if inside and not bool(door.call("is_closed")):
			_st["zombie_inside_open"] = true


static func _footprint_rect(plan: Dictionary) -> Rect2:
	var out := Rect2()
	var first := true
	for r: Dictionary in plan["rooms"]:
		var rr: Rect2 = r["rect"]
		out = rr if first else out.merge(rr)
		first = false
	return out


# --- Události ----------------------------------------------------------------

func _on_grabbed(player: Node3D, _zombie_node: Node3D) -> void:
	if player == _player and _phase == "run":
		_st["grabbed"] = true


func _on_banged(zombie: Node3D, barrier: Node3D) -> void:
	if zombie == _zombie and _phase == "run":
		_st["banged"] = int(_st["banged"]) + 1
		if barrier != null and barrier.is_in_group("window"):
			if int(_st["window_bangs"]) == 0:
				_st["first_bang_t"] = _t
			_st["window_bangs"] = int(_st["window_bangs"]) + 1


func _on_zombie_state(zombie: Node3D, _old: int, new_state: int, _reason: int) -> void:
	if zombie == _zombie and _phase == "run" and new_state == SEARCH:
		_st["search"] = true
	if OS.has_environment("IBOT_DEBUG") and zombie == _zombie and _phase == "run":
		var path: PackedVector3Array = _zombie.get("_path")
		print("  [dbg] t=%.1f %d→%d r=%d z=%s target=%s lk=%s end=%s door=%s closed=%s" % [_t, _old, new_state,
			_reason, _zombie.global_position, _zombie.get("_target_pos"), _zombie.get("last_known"),
			path[path.size() - 1] if not path.is_empty() else Vector3.INF, _entry_door().global_position,
			_st.get("closed")])


# --- Vstupy ------------------------------------------------------------------

func _set_axis(positive: String, negative: String, value: float) -> void:
	if value > 0.0:
		Input.action_press(positive, value)
		Input.action_release(negative)
	else:
		Input.action_press(negative, -value)
		Input.action_release(positive)


func _hold(action: String, on: bool) -> void:
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _release_moves() -> void:
	for a in ["move_left", "move_right", "move_forward", "move_back", "sprint", "sneak", "interact"]:
		Input.action_release(a)


func _press(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)
