extends SceneTree
## Boti domova (0.0.7, docs/design/domov.md kap. 6). Není to unit test (nezačíná `test_`).
##   godot --headless --fixed-fps 60 --path game -s res://tests/domov_bots.gd -- --scenario=D1 --repeat=5
## Testovací ulice interiérů, domov = `dum1` (byt `docs/levels/domov_byt.json`): hlavní vstupní dveře do ulice
## zavřené a za nimi skříň (`Pushable`, 60 kg dřeva), každé okno přízemí zatlučené 2 prkny (pravidlo 2),
## zadní dveře do dvora zavřené (bez barikády). Hráč stojí 2 m za hlavními dveřmi a nic nedělá.
##   D1 Tichý: ulicí projde fronta (`--zombies`, členové fronty), hráč během průchodu udělá `--noises`
##       krátkých hluků (1–3 podněty jako v simulaci kroku 0). Kritérium: barikáda nepovolí v ≥ 4 z 5,
##       žádný úder bez řádku „ano“ tabulky 22 (podnět „ano“ ne starší než `tune_door_bang_time`).
##   D3 Bloudění: 8 rezidentů bloudí kolem domova `--duration` s (výchozí 600), bez hluku a bez fronty.
##       Kritérium: 0 úderů do otvorů domova.
##   D2 Hlučný: 6 rezidentů kolem domova, bot každé 2 s švihne do vzduchu a vydá hluk boje (`NOISE_RADIUS`).
##       Kritérium: některý otvor domova povolí za 30–90 s v 5 z 5.
##   D6 Výkon: 30 zombií v ulici před domovem, hráč každé 2 s hlučí, zombie bouchají do 3 otvorů jižní fasády
##       (sloty a fronty čekajících). `tune_bang_damage` se sníží na `D6_BANG_DAMAGE` (měří se výkon, ne výdrž).
##       Kritérium: ≥ 60 FPS, AI (`PerfProbe` úsek `z_all`) ≤ 4 ms na fyzikální krok, 0 přepočtů cesty u zombie,
##       která čekala na slot v minulém i tomto kroku. Měří se okenně a výhradně (bez `--headless`):
##         godot --path game -s res://tests/domov_bots.gd -- --scenario=D6 --vsync=off
##   DZ Zatloukání (kontrola kroku 3, ne bot ze spec): hráč s prknem v ruce a kladivem v batohu drží E u okna
##       (1 prkno, 4 údery, první do 100 ms), puštění E úkon zruší, zombie za zatlučeným oknem hráče nevidí,
##       ale hluk přes prkna slyší, odbití prkna ze dveří vrátí prkno do ruky.
##   D4 Úzké místo: vstupní dveře povolené (BROKEN, bez nábytku), 5 zombií honí hráče, který stojí s latí 1,5 m
##       za prahem, kope a seká. Kritérium: ≥ 3 zabité po jedné (nikdo další uvnitř) v ≥ 3 z 5, každé zabití
##       ≥ 2 s a ≥ 3 zásahy, smrt jen přes druhou zombii po chycení. Lať vydrží ~7 zásahů (pravidlo 25 boje),
##       proto za hráčem leží D4_SPARES náhradních latí: když se lať zlomí, bot se otočí, sebere další (E) a bojuje dál.
##   D5 Okno: jedno okno přízemí rozbité (bez skla a prken), 4 zombie, hráč s latí uvnitř zasahuje lezoucí.
##       Kritérium: žádné chycení během lezení, ≥ 1 zombie vyhozená ven zásahem.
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
const Brain := preload("res://scripts/zombie/zombie_brain.gd")

const HOME := "dum1"
## Tloušťka zdí interiéru (`BuildingBuild.WALL_T`).
const WALL_T: float = 0.2
const SETTLE_TIME: float = 0.5
const SCENARIOS: Dictionary = {
	"D1": {"zombies": 10, "noises": 2, "duration": 110.0, "front_speed": 1.3},
	"D3": {"zombies": 8, "noises": 0, "duration": 600.0},
	"DZ": {"zombies": 1, "noises": 0, "duration": 30.0},
	"DP": {"zombies": 1, "noises": 0, "duration": 20.0},
	"D4": {"zombies": 5, "noises": 0, "duration": 90.0},
	"D5": {"zombies": 4, "noises": 0, "duration": 45.0},
	"D2": {"zombies": 6, "noises": 0, "duration": 120.0},
	"D6": {"zombies": 30, "noises": 0, "duration": 45.0, "repeat": 1},
}
## D2 a D6: hluk hráče každých FIGHT_NOISE_GAP s (D2 švih do vzduchu = hluk boje).
const FIGHT_NOISE_GAP: float = 2.0
## D2: okno povolení (s od prvního hluku).
const D2_MIN: float = 30.0
const D2_MAX: float = 90.0
## D6: zahřátí (zombie dojdou k domovu), délka měření, poškození úderem (barikáda vydrží celé měření).
const D6_WARMUP: float = 15.0
const D6_MEASURE: float = 30.0
const D6_BANG_DAMAGE: float = 0.05
## D6: zombie začínají v pásu před domovem D6_NEAR až D6_FAR m od hlavních dveří, ± D6_SPREAD m podél ulice.
const D6_NEAR: float = 6.0
const D6_FAR: float = 14.0
const D6_SPREAD: float = 10.0
const Probe := preload("res://scripts/debug/perf_probe.gd")
## D4: hráč stojí tolik m za prahem povolených dveří; zombie začínají venku v pásu před dveřmi.
const D4_STAND: float = 1.5
## D4: náhradní latě na zemi přímo za hráčem (tolik kusů, první tolik m za ním, další vždy o GAP dál).
## Do stran ne: vedlejší vnitřní dveře by E vzaly dřív než sebrání (pravidlo 32).
const D4_SPARES: int = 3
const D4_SPARE_BACK: float = 0.5
const D4_SPARE_GAP: float = 0.2
## Boj botů D4/D5: nejkratší mezera mezi akcemi (s), chyba míření (σ, m), reakce ve rvačce (s).
const FIGHT_GAP: float = 0.15
const FIGHT_SIGMA: float = 0.1
const GRAPPLE_REACTION: float = 0.4
## Reakce bota na přibližující se zombii (s), přičte se k době švihu.
const FIGHT_REACTION: float = 0.1
## D4: „uvnitř“ = dál než tolik m za rovinou dveří na straně hráče.
const INSIDE_MARGIN: float = 0.3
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
## --trace: každou sekundu vypíše stav boje D4/D5 (ladění).
var _trace: bool = false
## --weapon=<id>: zbraň bota v D4/D5 (`data/items/<id>.tres`, spec: lať).
var _weapon: String = "lath"
var _trace_next: float = 0.0
## D6: měření snímků (`_process`), vsync a čas posledního snímku.
var _vsync: bool = true
var _frames: Array[float] = []
var _last_us: int = 0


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
		elif arg == "--trace":
			_trace = true
		elif arg.begins_with("--weapon="):
			_weapon = arg.trim_prefix("--weapon=")
		elif arg == "--vsync=off":
			_vsync = false
	if not SCENARIOS.has(_name):
		printerr("[dbot] neznámý scénář %s" % _name)
		quit(2)
		return
	_cfg = (SCENARIOS[_name] as Dictionary).duplicate()
	if _cfg.has("repeat") and not _has_arg("--repeat="):
		_repeat = int(_cfg["repeat"])
	if not _vsync:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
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


func _has_arg(prefix: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return true
	return false


## D6: skutečná délka snímku (jako `spread_perf.gd`), jen během měření.
func _process(_delta: float) -> bool:
	if _name != "D6" or _phase != "run":
		return false
	var now_us := Time.get_ticks_usec()
	if _t >= D6_WARMUP and _last_us > 0:
		_frames.append(float(now_us - _last_us) / 1000.0)
	_last_us = now_us
	return false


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
	for n in _scene.get_tree().get_nodes_in_group("dbot_spare"):
		# Lať v ruce hráče nemazat (Melee na ni drží odkaz); nahradí ji `give_in_hand` v dalším běhu.
		if n.get("holder") == null:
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
	# Hlavní vstup = dveře do ulice (`main_entry`); zadní dveře do dvora (pravidlo 38) zavřené bez prken,
	# v `_openings` až za okny (`_openings[1]` je první okno přízemí, DZ a D5 s tím počítají).
	var door: Node3D = _street.call("main_entry", HOME)
	var back: Array[Node3D] = []
	for did: String in interior.get("doors"):
		var d: Node3D = (interior.get("doors") as Dictionary)[did]
		if bool(d.get("is_entry")):
			d.call("restore", DoorLogic.State.CLOSED, false, 0.0)
			(d.get("barricade") as Object).call("restore", 0.0, 0, true)
			if d != door:
				back.append(d)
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
	_openings.append_array(back)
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
	elif _name == "D4" or _name == "D5":
		_start_fight(door, n)
	elif _name == "D6":
		_start_d6(door, n, bang_rules)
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
	if _name == "D4" or _name == "D5":
		_tick_fight()
		return
	if _name == "D6":
		_tick_d6()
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
	if _name == "D2":
		if float(_st["last_noise"]) < 0.0 or _t - float(_st["last_noise"]) >= FIGHT_NOISE_GAP:
			# Švih do vzduchu nemá vlastní hluk (hluk je jen při zásahu): bot vydá hluk boje sám.
			_press("attack")
			root.get_node("Events").emit_signal("noise_emitted", _player.global_position, NOISE_RADIUS, _player)
			_st["noises"] = int(_st["noises"]) + 1
			_st["last_noise"] = _t
		if int(_st["broken"]) > 0 and _t - float(_st["break_t"]) >= 1.0:
			_end_rep()
			return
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
		if not _st.has("break_t"):
			_st["break_t"] = _t
			_st["break_what"] = String(opening.name)


func _end_rep() -> void:
	var r := {"rep": _rep, "bangs": _st["bangs"], "home_bangs": _st["home_bangs"], "bad": _st["bad"],
		"broken": _st["broken"], "max_age": snappedf(float(_st["max_age"]), 0.01), "noises": _st["noises"],
		"lured": (_st["lured"] as Dictionary).size(), "start_hp": snappedf(float(_st["start_hp"]), 0.1),
		"end_hp": snappedf(_home_hp(), 0.1),
		"closest": snappedf(float(_st["closest"]), 0.1)}
	if _st.has("fails"):
		r["fails"] = _st["fails"]
	if _name == "D2":
		r["break_t"] = snappedf(float(_st.get("break_t", -1.0)), 0.1)
		r["break_what"] = String(_st.get("break_what", "-"))
		print("[dbot] D2 %d: první povolení %s za %.1f s (cíl %.0f–%.0f s)" % [_rep, r["break_what"],
			float(r["break_t"]), D2_MIN, D2_MAX])
	if _st.has("perf"):
		r["perf"] = _st["perf"]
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
	if _name == "DZ" or _name == "DP" or _name == "D4" or _name == "D5" or _name == "D6":
		return (r.get("fails", []) as Array).is_empty()
	if _name == "D2":
		var bt := float(r["break_t"])
		return bt >= D2_MIN and bt <= D2_MAX and int(r["bad"]) == 0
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
	elif _name == "D2":
		var times: Array = []
		for r in _results:
			times.append(r["break_t"])
		print("[dbot] D2: povolení za %s s (kritérium 30–90 s v 5 z 5)" % str(times))
	if _out != "":
		var f := FileAccess.open(_out, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(_results, "  "))
	if _name == "D4":
		print("[dbot] D4 (%s): splněno %d/%d (kritérium ≥ 3 z 5)" % [_weapon, ok, _results.size()])
	var need := ceili(float(_results.size()) * 0.8) if _name == "D1" else _results.size()
	if _name == "D4":
		need = ceili(float(_results.size()) * 0.6)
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


# --- D4 a D5: úzké místo a okno (krok 5) -------------------------------------------------------------

func _start_fight(door: Node3D, n: Vector3) -> void:
	var cab := _cabinet()
	var home: Transform3D = cab.get("home")
	cab.call("place", home.origin, home.basis.get_euler().y)
	var opening: Node3D = door
	if _name == "D4":
		door.call("restore", DoorLogic.State.BROKEN, false, 0.0)
		(door.get("barricade") as Object).call("restore", 0.0, 0, true)
	else:
		opening = _openings[1]
		(opening.get("barricade") as Object).call("restore", 0.0, 0, false)
	for o in _openings:
		(o.get("barricade") as Object).call("refresh_now")
		o.call("barricade_refresh")
	var on: Vector3 = opening.call("normal")
	var at := _nav_point(opening.global_position - on * (D4_STAND if _name == "D4" else 1.6))
	_player.call("reset_to", Vector3(at.x, 0.1, at.z))
	_face(opening.global_position)
	(_player.get("melee") as Object).call("give_in_hand", _make_item("res://data/items/%s.tres" % _weapon))
	var t := Vector3(on.z, 0.0, -on.x)
	var spares: Array[Node3D] = []
	if _name == "D4":
		for i in D4_SPARES:
			var spare := _make_item("res://data/items/%s.tres" % _weapon)
			spare.add_to_group("dbot_spare")
			spare.call("drop_at", _nav_point(at - on * (D4_SPARE_BACK + float(i) * D4_SPARE_GAP)))
			spares.append(spare)
	_st["spares"] = spares
	for i in _zombies.size():
		var z := _zombies[i]
		var p := opening.global_position + on * _rng.randf_range(3.5, 6.0) + t * _rng.randf_range(-2.5, 2.5)
		p = _nav_point(p)
		z.set("fixed_wander_home", false)
		z.call("activate", Vector3(p.x, 0.1, p.z), 0.0, 0.0)
		_seed_zombie(z, i)
		z.call("start_chase", _player)
	_st["opening"] = opening
	_st["fails"] = []
	_st["hits"] = {}
	_st["first_hit"] = {}
	_st["kills"] = []
	_st["grabs"] = 0
	_st["climb_grabs"] = 0
	_st["thrown"] = 0
	_st["climbed_in"] = 0
	_st["max_inside"] = 0
	_st["deaths"] = []
	_st["next_act"] = 0.0
	_st["grapple_t"] = -1.0
	var ev: Object = root.get_node("Events")
	for pair in [["zombie_hit", _on_fight_hit], ["zombie_killed", _on_fight_kill], ["player_grabbed", _on_fight_grab],
			["window_climb_ended", _on_climb_ended], ["grapple_ended", _on_grapple_ended]]:
		if not ev.is_connected(String(pair[0]), pair[1]):
			ev.connect(String(pair[0]), pair[1])


func _fight_active() -> bool:
	return _phase == "run" and (_name == "D4" or _name == "D5") and _st.has("kills")


func _on_fight_hit(zombie: Node3D, attacker: Node3D, _hit: Object) -> void:
	if not _fight_active() or attacker != _player:
		return
	var hits: Dictionary = _st["hits"]
	hits[zombie.name] = int(hits.get(zombie.name, 0)) + 1
	if not (_st["first_hit"] as Dictionary).has(zombie.name):
		_st["first_hit"][zombie.name] = _t


func _on_fight_kill(zombie: Node3D, _attacker: Node3D) -> void:
	if not _fight_active():
		return
	var others := 0
	for z in _zombies:
		if z != zombie and _is_inside(z):
			others += 1
	(_st["kills"] as Array).append({"name": String(zombie.name), "hits": int((_st["hits"] as Dictionary).get(zombie.name, 0)),
		"time": _t - float((_st["first_hit"] as Dictionary).get(zombie.name, _t)), "single": others == 0})


func _on_fight_grab(_player_node: Node3D, zombie: Node3D) -> void:
	if not _fight_active():
		return
	_st["grabs"] = int(_st["grabs"]) + 1
	if zombie.call("climbing_window") != null:
		_st["climb_grabs"] = int(_st["climb_grabs"]) + 1


func _on_climb_ended(_zombie: Node3D, _window: Node3D, inside: bool) -> void:
	if not _fight_active():
		return
	var key := "climbed_in" if inside else "thrown"
	_st[key] = int(_st[key]) + 1


func _on_grapple_ended(_p: Node3D, _zombie: Node3D, _outcome: int, info: Dictionary) -> void:
	if not _fight_active():
		return
	if String(info.get("outcome", "")) == "DEAD" or bool(_player.call("is_dead")):
		(_st["deaths"] as Array).append(bool(info.get("second_zombie", false)))
	_st["grapple_t"] = -1.0


## Je zombie živá na straně hráče, dál než INSIDE_MARGIN za rovinou otvoru?
func _is_inside(z: Node3D) -> bool:
	if not bool(z.get("active")) or bool(z.get("dead")):
		return false
	var o: Node3D = _st["opening"]
	var n: Vector3 = o.call("normal")
	return (z.global_position - o.global_position).dot(-n) > INSIDE_MARGIN


func _tick_fight() -> void:
	if _trace and _t >= _trace_next:
		_trace_next = _t + 1.0
		_trace_fight()
	var inside := 0
	for z in _zombies:
		inside += 1 if _is_inside(z) else 0
	_st["max_inside"] = maxi(int(_st["max_inside"]), inside)
	var g: Object = _player.get("grapple")
	var free := not bool(_player.call("is_held")) and not (g != null and bool(g.call("is_active")))
	if free and float(_st.get("free_since", -1.0)) < 0.0:
		_st["free_since"] = _t
	elif not free:
		_st["free_since"] = -1.0
	# Pravidlo 27/29: volný hráč (déle než 1 s po rvačce, kdy se vtažená zombie ještě zvedá) má uvnitř nejvýš jednu.
	if free and _t - float(_st["free_since"]) > 1.0:
		_st["max_free_inside"] = maxi(int(_st.get("max_free_inside", 0)), inside)
	var alive := 0
	for z in _zombies:
		alive += 1 if bool(z.get("active")) and not bool(z.get("dead")) else 0
	if bool(_player.call("is_dead")) or alive == 0 or _t >= float(_cfg["duration"]):
		_end_fight()
		return
	var grapple: Object = _player.get("grapple")
	if grapple != null and bool(grapple.call("is_active")):
		# Rvačka: vytržení pravým tlačítkem po reakční době (jako bot_runner, metoda „rmb“).
		if float(_st["grapple_t"]) < 0.0:
			_st["grapple_t"] = _t
		elif _t - float(_st["grapple_t"]) >= GRAPPLE_REACTION and _t >= float(_st["next_act"]):
			_press("kick")
			_st["next_act"] = _t + 0.3
		return
	var melee: Object = _player.get("melee")
	if bool(melee.call("is_move_slowed")) or _t < float(_st["next_act"]):
		return
	if melee.call("hand_item") == null and _pick_spare(melee):
		return
	var z := _fight_target()
	if z == null:
		return
	var me := Vector2(_player.global_position.x, _player.global_position.z)
	var zp := Vector2(z.global_position.x, z.global_position.z)
	var dist := me.distance_to(zp)
	var reach := float((melee.call("current_stats") as Dictionary)["reach"])
	var kick_reach := (float(melee.get("tune_kick_range")) + float(melee.get("tune_reach_tolerance"))) * 0.9
	var zv: Vector3 = z.get("velocity")
	var closing := Vector2(zv.x, zv.z).dot((me - zp).normalized()) if dist > 0.01 else 0.0
	var lead := float((melee.call("current_stats") as Dictionary)["hit_time"]) + FIGHT_REACTION
	# Hráč jako člověk (bot_runner, obrana 12.3): rána načasovaná na okraj dosahu podle přibližování (should_swing),
	# výpad přeruší ranou (O1v), ležící nebo zavrávoranou dorazí latí. Kop (zotavení 1 s) jen na zavrávoranou
	# zombii těsně u sebe: odhodí ji zpátky do otvoru (pravidlo 30).
	var action := ""
	if float(z.call("lunge_time_left")) > 0.0 and dist <= reach + 0.3:
		action = "attack"
	elif (bool(z.call("is_staggered")) or bool(z.call("is_down"))) and dist <= kick_reach * 0.8 \
			and _t >= float(_st.get("next_kick", 0.0)) and _name == "D4" and not bool(z.call("is_down")):
		action = "kick"
		_st["next_kick"] = _t + float(melee.get("tune_kick_recovery")) + float(melee.get("tune_kick_windup")) + 1.0
	elif bool(z.call("is_down")) or bool(z.call("is_staggered")):
		action = "attack" if dist <= reach else ""
	elif BotPlan.should_swing(dist, closing, lead, reach):
		action = "attack"
	if action == "":
		return
	var aim := BotPlan.aim_point(zp, FIGHT_SIGMA, _rng)
	_player.call("face_now", atan2(-(aim.x - me.x), -(aim.y - me.y)))
	_press(action)
	_st["next_act"] = _t + FIGHT_GAP
	if _trace:
		print("[trace]   %.2f %s → %s d=%.2f down=%s stag=%s lunge=%.2f" % [_t, action, z.name, dist,
			str(z.call("is_down")), str(z.call("is_staggered")), float(z.call("lunge_time_left"))])


## D4: prázdné ruce (lať se zlomila) → otočit se k nejbližší ležící náhradní lati a stisknout E (sebrání
## trvá `tune_pickup_time`). Vrací false, když náhrada už není (bot pak bojuje holýma rukama).
func _pick_spare(melee: Object) -> bool:
	var best: Node3D = null
	var best_d := INF
	for spare: Node3D in _st.get("spares", []):
		if not is_instance_valid(spare) or not bool(spare.call("is_available")):
			continue
		var d := spare.global_position.distance_to(_player.global_position)
		if d < best_d:
			best_d = d
			best = spare
	if best == null:
		return false
	_face(best.global_position)
	_press("interact")
	_st["next_act"] = _t + float(melee.get("tune_pickup_time")) + FIGHT_GAP
	if _trace:
		print("[trace]   %.2f sbírá náhradní lať d=%.2f" % [_t, best_d])
	return true


## Koho bot bije: D5 přednostně zombii, která leze oknem; jinak nejbližší živou.
func _fight_target() -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for z in _zombies:
		if not bool(z.get("active")) or bool(z.get("dead")):
			continue
		var d := z.global_position.distance_to(_player.global_position)
		if _name == "D5" and z.call("climbing_window") != null:
			d -= 100.0
		if d < best_d:
			best_d = d
			best = z
	return best


func _press(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)


func _end_fight() -> void:
	var kills: Array = _st["kills"]
	var single := 0
	var slow_ok := true
	for k: Dictionary in kills:
		single += 1 if bool(k["single"]) else 0
		if int(k["hits"]) < 3 or float(k["time"]) < 2.0:
			slow_ok = false
	var deaths: Array = _st["deaths"]
	if bool(_player.call("is_dead")) and deaths.is_empty():
		deaths.append(false)
	var desc := []
	for k: Dictionary in kills:
		desc.append("%s %d zás. %.1f s%s" % [k["name"], k["hits"], k["time"], "" if bool(k["single"]) else " (ne po jedné)"])
	if _name == "D4":
		_check(single >= 3, "zabité po jedné: %d (≥ 3); %s" % [single, ", ".join(desc)])
		_check(slow_ok, "každé zabití ≥ 2 s a ≥ 3 zásahy")
		_check(int(_st.get("max_free_inside", 0)) <= 1, "volný hráč má uvnitř nejvýš 1 zombii (max %d)" % int(_st.get("max_free_inside", 0)))
		_check(not deaths.has(false), "smrt jen přes druhou zombii (smrtí %d, chycení %d, max uvnitř %d)" % [
			deaths.size(), int(_st["grabs"]), int(_st["max_inside"])])
	else:
		_check(int(_st["climb_grabs"]) == 0, "žádné chycení během lezení (chycení celkem %d)" % int(_st["grabs"]))
		_check(int(_st["thrown"]) >= 1, "vyhozené ven zásahem: %d (≥ 1), dolezlo dovnitř %d, zabité %d" % [
			int(_st["thrown"]), int(_st["climbed_in"]), kills.size()])
	for a in ["move_left", "move_right", "move_forward", "move_back"]:
		Input.action_release(a)
	_end_rep()


func _trace_fight() -> void:
	var o: Node3D = _st["opening"]
	var n: Vector3 = o.call("normal")
	var tg := Vector3(n.z, 0.0, -n.x)
	var b: Object = o.get("barricade")
	var tok: Object = b.get("choke")
	var holder: Object = tok.call("holder")
	var pr := _player.global_position - o.global_position
	var line := "[trace] t=%.0f hráč (%.2f,%.2f) hp?%s zás=%s |" % [_t, pr.dot(n), pr.dot(tg),
		str(_player.call("is_dead")), str(_st["hits"])]
	for z in _zombies:
		if not bool(z.get("active")) or bool(z.get("dead")):
			line += " %s:x" % z.name
			continue
		var r := z.global_position - o.global_position
		line += " %s:(%.2f,%.2f)%s%s%s" % [z.name, r.dot(n), r.dot(tg), Brain.State.keys()[int(z.get("state"))].substr(0, 3),
			" W" if bool(z.get("choke_waiting")) else "", " T" if holder == z else ""]
	print(line)


# --- D6: výkon s 30 zombiemi u domova (krok 7) --------------------------------------------------------

func _start_d6(door: Node3D, n: Vector3, rules: Node) -> void:
	if rules != null:
		# Měří se výkon, ne výdrž: barikáda musí vydržet zahřátí i měření (fronty čekajících trvají).
		rules.set("tune_bang_damage", D6_BANG_DAMAGE)
	var t := Vector3(n.z, 0.0, -n.x)
	for i in _zombies.size():
		var z := _zombies[i]
		var p := door.global_position + n * _rng.randf_range(D6_NEAR, D6_FAR) \
			+ t * _rng.randf_range(-D6_SPREAD, D6_SPREAD)
		p = _nav_point(p)
		z.set("fixed_wander_home", true)
		z.set("wander_home", Vector3(p.x, 0.0, p.z))
		z.call("activate", Vector3(p.x, 0.1, p.z), _rng.randf_range(-PI, PI), 0.0)
		_seed_zombie(z, i)
	_st["fails"] = []
	_st["wait_prev"] = {}
	_st["q_prev"] = {}
	_st["violations"] = 0
	_st["viol_detail"] = ""
	_st["max_waiting"] = 0
	_st["wait_sum"] = 0
	_st["max_banging"] = 0
	_st["targets"] = {}
	_st["ticks"] = 0
	_st["ai"] = []
	_st["ai_last"] = 0
	_st["measuring"] = false
	_frames.clear()
	_last_us = 0


func _tick_d6() -> void:
	if float(_st["last_noise"]) < 0.0 or _t - float(_st["last_noise"]) >= FIGHT_NOISE_GAP:
		root.get_node("Events").emit_signal("noise_emitted", _player.global_position, NOISE_RADIUS, _player)
		_st["noises"] = int(_st["noises"]) + 1
		_st["last_noise"] = _t
	var measuring := _t >= D6_WARMUP
	if measuring and not bool(_st["measuring"]):
		_st["measuring"] = true
		Probe.on = true
		Probe.reset()
		_st["ai_last"] = 0
	var wait_prev: Dictionary = _st["wait_prev"]
	var q_prev: Dictionary = _st["q_prev"]
	var waiting := 0
	var banging := 0
	for z in _zombies:
		var w := bool(z.call("is_bang_waiting"))
		var q := int(z.get("path_queries"))
		var key := String(z.name)
		# Domov 25: čekající zombie (bez slotu v minulém i tomto kroku) cestu nepřepočítává.
		if w and bool(wait_prev.get(key, false)) and q > int(q_prev.get(key, q)):
			_st["violations"] = int(_st["violations"]) + q - int(q_prev[key])
			_st["viol_detail"] = "%s v %.1f s (stav %d)" % [key, _t, int(z.get("state"))]
		wait_prev[key] = w
		q_prev[key] = q
		var target: Variant = z.call("bang_target")
		if target != null:
			(_st["targets"] as Dictionary)[String((target as Node3D).name)] = true
			if w:
				waiting += 1
			else:
				banging += 1
	if measuring:
		_st["ticks"] = int(_st["ticks"]) + 1
		var tot := Probe.totals()
		var us := int((tot[&"z_all"] as Dictionary)["us"]) if tot.has(&"z_all") else 0
		(_st["ai"] as Array).append(float(us - int(_st["ai_last"])) / 1000.0)
		_st["ai_last"] = us
		_st["max_waiting"] = maxi(int(_st["max_waiting"]), waiting)
		_st["wait_sum"] = int(_st["wait_sum"]) + waiting
		_st["max_banging"] = maxi(int(_st["max_banging"]), banging)
	if _t >= D6_WARMUP + D6_MEASURE:
		_end_d6()


func _end_d6() -> void:
	Probe.on = false
	var f: Array = _frames.duplicate()
	f.sort()
	var worst := 0.0
	var cnt := maxi(1, int(ceilf(float(f.size()) * 0.01)))
	for i in mini(cnt, f.size()):
		worst += float(f[f.size() - 1 - i])
	worst /= float(cnt)
	var fps := 1000.0 / maxf(0.001, _mean(f))
	var low := 1000.0 / maxf(0.001, worst)
	var ai: Array = (_st["ai"] as Array).duplicate()
	ai.sort()
	var ai_mean := _mean(ai)
	var ai_p99 := float(ai[mini(ai.size() - 1, int(floorf(float(ai.size()) * 0.99)))]) if not ai.is_empty() else 0.0
	var ticks := maxi(1, int(_st["ticks"]))
	var mean_wait := float(_st["wait_sum"]) / float(ticks)
	var targets: Array = (_st["targets"] as Dictionary).keys()
	var headless := DisplayServer.get_name() == "headless"
	print("[dbot] D6 snímků %d, průměr FPS %.1f, 1%% low FPS %.1f, vsync %s%s" % [f.size(), fps, low,
		"zapnutý" if _vsync else "vypnutý", " (headless: FPS neplatí)" if headless else ""])
	print("[dbot] D6 AI z_all na fyzikální krok: průměr %.2f ms, p99 %.2f ms (%d kroků); čeká max %d (průměr %.1f), bouchá max %d, otvory %s" % [
		ai_mean, ai_p99, ticks, int(_st["max_waiting"]), mean_wait, int(_st["max_banging"]), str(targets)])
	if not headless:
		_check(fps >= 60.0, "≥ 60 FPS (průměr %.1f, 1%% low %.1f)" % [fps, low])
	_check(ai_mean <= 4.0, "AI ≤ 4 ms na krok (průměr %.2f, p99 %.2f)" % [ai_mean, ai_p99])
	_check(int(_st["violations"]) == 0, "čekající zombie cestu nepřepočítává (přepočtů %d%s)" % [int(_st["violations"]),
		"" if int(_st["violations"]) == 0 else ", poslední " + String(_st["viol_detail"])])
	_check(int(_st["max_waiting"]) >= 1, "vznikly fronty čekajících (max %d)" % int(_st["max_waiting"]))
	_st["perf"] = {"frames": f.size(), "fps": snappedf(fps, 0.1), "low1": snappedf(low, 0.1),
		"ai_mean_ms": snappedf(ai_mean, 0.01), "ai_p99_ms": snappedf(ai_p99, 0.01), "violations": _st["violations"],
		"max_waiting": _st["max_waiting"], "mean_waiting": snappedf(mean_wait, 0.1), "max_banging": _st["max_banging"],
		"openings": targets, "headless": headless, "vsync": _vsync}
	_end_rep()


static func _mean(a: Array) -> float:
	var s := 0.0
	for v: float in a:
		s += v
	return s / maxf(1.0, float(a.size()))
