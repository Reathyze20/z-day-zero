extends SceneTree
## Bot scénářů (není to unit test, runner ho nespouští: nezačíná `test_`). Spouští `tools/bot_runs.py`:
##   godot --headless --fixed-fps 60 --path game -s res://tests/bot_runner.gd -- \
##     --scenario=<jméno> --repeat=5 --seed=1000 --out=<složka>
## Pustí arénu, odehraje scénář `--repeat`krát (každé opakování = jeden pokus v záznamu `RunRecorder`,
## řádek `attempt` nese `scenario`, `sid`, `seed`, `rep`) a skončí. Hraje jen přes vstupy hráče
## (`Input.action_press`, `parse_input_event`) a ladicí příkazy arény (Shift+F4 = `restart(true)`, F5).
## Scénáře popisuje `res://tests/bot_scenarios.json` (kroky viz `_doc` tam a `BotPlan`).

const SCENE := "res://scenes/level/zombie_arena.tscn"
const BotPlan := preload("res://scripts/debug/bot_plan.gd")
const NB := preload("res://scripts/neighbour/neighbour_brain.gd")
## Chvíle po startu scény, než bot začne první pokus (navmesh, první snímky), s.
const BOOT_TIME: float = 0.5
## Výchozí chyba míření (σ kurzoru, m) a reakční doba (s) jako u QA přes MCP.
const DEFAULT_SIGMA: float = 0.3
const DEFAULT_REACTION: Array = [0.0, 0.2]
const DEFAULT_JITTER: float = 0.3
## Tanec: krok po elipse (rad) a mrtvá zóna naproti zombii (rad).
const DANCE_STEP: float = 0.6
const DANCE_DEADZONE: float = 0.25
## Boj: když se zombie blíží aspoň takhle rychle (m/s), bot stojí a čeká na ni.
const APPROACH_WAIT_SPEED: float = 1.0
## Sebrání: jak blízko k předmětu dojde a kolikrát zkusí E.
const PICKUP_STOP: float = 0.6
const PICKUP_TRIES: int = 3
## Nápřah (obrana sekce 14, `"aim": "heavy"` v kroku `fight`): bot začne držet útok, když je zombie
## blíž než dosah plus tolik m. Puštění plného nápřahu má chybu načasování |N(0, `aim_sigma`)| s.
const AIM_START_EXTRA: float = 2.0
## Nápřah začne i dřív u zombie, která se blíží: bude v dosahu do tolika s (člověk drží předem).
const AIM_START_LEAD: float = 1.0
const DEFAULT_AIM_SIGMA: float = 0.06
## Nejkratší mezera mezi puštěním a dalším stiskem (s), ať hra vidí obě události zvlášť.
const AIM_PRESS_GAP: float = 0.1
## Kopnutí (sekce 14) bot naplánuje o tolik s dřív, než je ideální okamžik, a stiskne ho v ideálním
## okamžiku s chybou N(0, `aim_sigma`) s: člověk kope i předčasně (mine) nebo pozdě.
const KICK_PLAN_LEAD: float = 0.2

var _scene: Node
var _arena: Node
## Bez typu `Player`: skript SceneTree se kompiluje dřív, než existují autoloady (`Events`).
var _player: Node3D
var _scenario_node: Node
var _recorder: Node
var _scenario: Dictionary = {}
var _repeat: int = 5
var _base_seed: int = 1000
var _rep: int = 0
var _rng := RandomNumberGenerator.new()
var _clock: float = 0.0
var _running: bool = false
var _t: float = 0.0
var _step_i: int = 0
var _step_t: float = 0.0
## Stav rozdělaného kroku (pokusy o sebrání, naplánovaný úder…).
var _st: Dictionary = {}
## Index bodu cesty kroků `goto` podle indexu kroku: přežije konec kroku, takže s `repeat_steps`
## (P6j, P6k: jde, stojí, dokola) chůze pokračuje tam, kde přestala.
var _path_i: Dictionary = {}
## Přepisy `tune_*` zombie z příkazové řádky (`--tune=jméno=hodnota`), přebíjí `start.zombie_tune`.
var _tune: Dictionary = {}
## Drží bot útok (nápřah)? Konec pokusu ho pustí.
var _attack_held: bool = false


func _initialize() -> void:
	var out := "user://runs_bots"
	var scenario_name := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--scenario="):
			scenario_name = arg.trim_prefix("--scenario=")
		elif arg.begins_with("--repeat="):
			_repeat = maxi(1, arg.trim_prefix("--repeat=").to_int())
		elif arg.begins_with("--seed="):
			_base_seed = arg.trim_prefix("--seed=").to_int()
		elif arg.begins_with("--tune="):
			var tune := BotPlan.parse_tune_arg(arg.trim_prefix("--tune="))
			if tune.is_empty():
				printerr("[bot] neplatný přepis %s (čekám --tune=tune_jméno=číslo)" % arg)
				quit(2)
				return
			_tune.merge(tune, true)
	var scenarios := BotPlan.load_scenarios(FileAccess.get_file_as_string(BotPlan.SCENARIOS_FILE))
	_scenario = BotPlan.find(scenarios, scenario_name)
	var errors := BotPlan.validate(_scenario) if not _scenario.is_empty() else PackedStringArray(
		["neznámý scénář '%s'" % scenario_name])
	if not errors.is_empty():
		printerr("[bot] %s" % "\n".join(errors))
		quit(2)
		return
	_scene = (load(SCENE) as PackedScene).instantiate()
	_recorder = _scene.get_node("RunRecorder")
	_recorder.set("output_dir", out)
	_scenario_node = _scene.get_node("TurnScenario")
	_scenario_node.set("save_machine_lines", false)
	root.add_child(_scene)
	current_scene = _scene
	_arena = _scene.get_node("Arena")
	_player = _scene.get_node("Player") as Node3D
	print("[bot] %s (%s) × %d, záznam do %s" % [_scenario["name"], _scenario["id"], _repeat,
		ProjectSettings.globalize_path(out)])
	if not _tune.is_empty():
		print("[bot] přepis zombie: %s" % _tune)


func _physics_process(delta: float) -> bool:
	if _scene == null:
		return false
	_clock += delta
	if not _running:
		if _clock >= BOOT_TIME:
			_start_rep()
		return false
	_t += delta
	_step_t += delta
	var outcome := int(_scenario_node.get("outcome"))
	var grapple := _player.get("grapple") as Node
	if outcome != 0 and bool(_scenario.get("end_on_outcome", true)):
		_end_rep("outcome")
	elif bool(_scenario.get("end_on_grapple", false)) and grapple != null and int(grapple.get("finished_count")) > 0:
		# Rvačka (0.0.3e+): G1* končí s první rvačkou, důvod = její výsledek.
		_end_rep(String(NB.Outcome.keys()[int(grapple.get("last_outcome"))]))
	elif _t >= float(_scenario["limit"]):
		_end_rep("timeout")
	else:
		_run_steps(delta)
	return false


## Start loot scénářů: `give` = předměty položené hráči k nohám (bot je zvedne krokem `pickup`),
## `wounded` = hráč začíná zraněný (kritérium 4).
func _apply_loot_start(start: Dictionary) -> void:
	if bool(start.get("wounded", false)):
		var grapple := _player.get("grapple") as Node
		if grapple != null:
			grapple.set("wounded", true)
	var scene: PackedScene = load("res://scenes/items/pickup_item.tscn")
	var give: Array = start.get("give", [])
	for i in give.size():
		var data := load("res://data/items/%s.tres" % String(give[i])) as Resource
		if data == null or scene == null:
			continue
		var item := scene.instantiate()
		item.set("data", data)
		_scene.add_child(item)
		(item as Node3D).global_position = _player.global_position + Vector3(0.0, 0.0, 0.5 + 0.4 * i)
		if i == 0 and bool(start.get("give_in_hand", false)):
			(_player.get("melee") as Node).call("give_in_hand", item)


# --- Opakování ---------------------------------------------------------------

func _start_rep() -> void:
	_rep += 1
	var seed_value := _base_seed + _rep
	_rng.seed = seed_value * 7919 + 17
	_release_all()
	_recorder.set("attempt_tags", {"scenario": _scenario["name"], "sid": _scenario["id"], "seed": seed_value,
		"rep": _rep})
	_arena.call("remove_debug_zombie")
	var start: Dictionary = _scenario.get("start", {})
	var default_start: Vector3 = Vector3(8.0, 0.1, 12.0)
	var p := _xz(start.get("player", [default_start.x, default_start.z]))
	var j := float(_scenario.get("jitter", DEFAULT_JITTER))
	p += Vector2(_rng.randf_range(-j, j), _rng.randf_range(-j, j))
	_scenario_node.set("player_start", Vector3(p.x, 0.1, p.y))
	# Co udělá chycení (rvačka, pravidlo 26): bez klíče 0 = drží do resetu a ukončí pokus (obrana 12.5,
	# stávající scénáře), 1 = rvačka, 2 = chycení z 0.0.3 (hledání po chycení, BUG-23).
	_scenario_node.set("grab_mode", int(_scenario.get("grab_mode", 0)))
	_scenario_node.call("restart", bool(_scenario.get("quick", true)))
	var zombie := _main_zombie()
	if zombie != null:
		if start.has("zombie"):
			var zp := _xz(start["zombie"])
			var face := atan2(-(p.x - zp.x), -(p.y - zp.y))
			if String(start.get("zombie_face", "player")) == "away":
				face += PI
			if start.has("zombie_yaw"):
				face = deg_to_rad(float(start["zombie_yaw"]))
			zombie.call("activate", Vector3(zp.x, 0.1, zp.y), face, 0.0)
			# Periferie P6: `activate` ladicí příznaky nuluje (`_reset_brain`), proto až po něm.
			zombie.set("debug_deaf", bool(start.get("zombie_deaf", false)))
			var zombie_state := String(start.get("zombie_state", "chase"))
			if zombie_state == "chase":
				zombie.call("start_chase", _player)
			elif _state_name(zombie) != "WANDER":
				# Vstání po `activate` pošle sousedovu zombii honit, když je hráč blízko jeho domova.
				printerr("[bot] %s: zombie po startu není ve WANDER, ale %s (hráč blízko domova souseda?)" % [
					_scenario["name"], _state_name(zombie)])
			elif zombie_state == "hold":
				zombie.set("debug_hold", true)
		var tune: Dictionary = (start.get("zombie_tune", {}) as Dictionary).duplicate()
		tune.merge(_tune, true)
		for key: String in tune:
			zombie.set(key, float(tune[key]))
		_seed_zombie(zombie, seed_value)
	_apply_loot_start(start)
	# Přepis z příkazové řádky platí i pro boj hráče (`Melee`, např. `tune_kick_recovery`, sekce 14).
	var melee := _player.get("melee") as Node
	if melee != null:
		for key: String in _tune:
			if key in melee:
				melee.set(key, float(_tune[key]))
	for node_name: String in ["inventory", "needs"]:
		var target := _player.get(node_name) as Node
		if target != null:
			for key: String in _tune:
				if key in target:
					target.set(key, float(_tune[key]))
	_running = true
	_t = 0.0
	_step_i = 0
	_step_t = 0.0
	_st = {}
	_path_i = {}


func _end_rep(reason: String) -> void:
	_release_all()
	_recorder.call("log_event", "bot_end", {"reason": reason, "rep": _rep, "dur": snappedf(_t, 0.01)})
	print("[bot] %s %d/%d: %s za %.1f s" % [_scenario["name"], _rep, _repeat,
		reason if reason != "outcome" else String(NB.Outcome.keys()[int(_scenario_node.get("outcome"))]), _t])
	_running = false
	if _rep >= _repeat:
		_arena.call("remove_debug_zombie")
		_scene.queue_free()
		_scene = null
		quit(0)
		return
	_start_rep()


## Semínko náhody zombie (procházení, rozhlížení, chyba sluchu). Zombie ho bere v `_ready`
## z `randomize()`; bot ho přepíše, ať jde pokus zopakovat. Bez `_rng` (jiná verze zombie) nic.
func _seed_zombie(zombie: Node, seed_value: int) -> void:
	var zrng: Variant = zombie.get("_rng")
	if zrng is RandomNumberGenerator:
		(zrng as RandomNumberGenerator).seed = seed_value


func _main_zombie() -> Node3D:
	var neighbour := _scene.get_node_or_null("Neighbour")
	return neighbour.get("zombie") as Node3D if neighbour != null else null


# --- Kroky -------------------------------------------------------------------

func _run_steps(delta: float) -> void:
	var steps: Array = _scenario["steps"]
	if _step_i >= steps.size() and bool(_scenario.get("repeat_steps", false)):
		_step_i = 0
	if _step_i >= steps.size():
		_release_moves()
		if bool(_scenario.get("end_on_steps", false)):
			# Loot (0.0.6): kroky dojely (doma) = pokus uspěl, než ho stihla zombie chytit.
			_end_rep("done")
		return
	var step: Dictionary = steps[_step_i]
	var done := false
	match String(step["do"]):
		"goto":
			done = _step_goto(step)
		"dance":
			_step_dance(step)
		"stand":
			done = _step_stand(step)
		"pickup":
			done = _step_pickup(step)
		"loot":
			done = _step_loot(step)
		"fight":
			done = _step_fight(step, delta)
		"approach":
			done = _step_approach(step)
		"spawn_second":
			_arena.call("spawn_debug_zombie")
			var second := _arena.get("_debug_zombie") as Node3D
			if second != null:
				_seed_zombie(second, _base_seed + _rep + 500)
				if step.has("at"):
					# Rvačka G2: druhá zombie na daném místě a hned honí hráče.
					var at := _xz(step["at"])
					var pp := _flat(_player.global_position)
					second.call("activate", Vector3(at.x, 0.1, at.y), atan2(-(pp.x - at.x), -(pp.y - at.y)), 0.0)
					for key: String in _tune:
						second.set(key, float(_tune[key]))
					second.call("start_chase", _player)
			done = true
		"grapple":
			done = _step_grapple(step)
	if step.has("time") and _step_t >= float(step["time"]):
		done = true
	if done:
		_release_moves()
		_step_i += 1
		_step_t = 0.0
		_st = {}


## Rvačka (0.0.3e+): stojí, dokud ho zombie nechytí; pak po `reaction` s hraje `method` (rmb = jeden
## stisk vytrhávání, lmb = drží LMB, combo = obojí, none = nic). `stamina` = výdrž hráče na začátku rvačky.
## Hotovo, když rvačka skončí.
func _step_grapple(step: Dictionary) -> bool:
	var grapple := _player.get("grapple") as Node
	if grapple == null:
		return true
	var active := bool(grapple.call("is_active"))
	if not _st.has("t0"):
		_release_moves()
		if not active:
			return false
		_st["t0"] = _step_t
		if step.has("stamina"):
			var stamina: Dictionary = (_player.get("stamina_state") as Dictionary).duplicate()
			stamina["value"] = float(step["stamina"])
			_player.set("stamina_state", stamina)
	if not active:
		if _attack_held:
			_attack_event(false)
		return true
	if not bool(_st.get("acted", false)) and _step_t - float(_st["t0"]) >= float(step.get("reaction", 0.4)):
		_st["acted"] = true
		var method := String(step.get("method", "rmb"))
		if method == "rmb" or method == "combo":
			_press("kick")
		if method == "lmb" or method == "combo":
			_attack_event(true)
	return false


func _step_goto(step: Dictionary) -> bool:
	# `drop_cargo_within` (m): pustí náklad (G), když je zombie blíž (L3p, loot kritérium 4).
	if step.has("drop_cargo_within"):
		var melee := _player.get("melee") as Node
		var z := _nearest_zombie()
		if melee != null and melee.get("carried") != null and z != null \
				and _flat(z.global_position).distance_to(_flat(_player.global_position)) < float(step["drop_cargo_within"]):
			_press("drop")
	var path: Array = step["path"]
	var i: int = _path_i.get(_step_i, 0)
	if _steer(_xz(path[i]), float(step.get("stop", 0.5)), String(step.get("mode", "walk"))):
		i += 1
		if i >= path.size():
			if not bool(step.get("loop", false)):
				_path_i.erase(_step_i)
				return true
			i = 0
		_path_i[_step_i] = i
	return false


func _step_dance(step: Dictionary) -> void:
	var z := _nearest_zombie()
	if z == null:
		_release_moves()
		return
	var radius: Variant = step["radius"]
	var radii := _xz(radius) if radius is Array else Vector2(float(radius), float(radius))
	var target: Variant = BotPlan.dance_target(_xz(step["center"]), radii, _flat(_player.global_position),
		_flat(z.global_position), DANCE_STEP, DANCE_DEADZONE)
	if target == null:
		_release_moves()
	else:
		_steer(target as Vector2, 0.05, String(step.get("mode", "walk")))


## Stání; se `spin` (rad/s) se hráč točí na místě přes `Player.face_now` (periferie P6c: otáčení
## bez pohybu zombie nezahlédne, pilíř 2).
func _step_stand(step: Dictionary) -> bool:
	_release_moves()
	if bool(step.get("sneak", false)):
		Input.action_press("sneak")
	if step.has("spin"):
		if not _st.has("yaw0"):
			_st["yaw0"] = float(_player.get("facing_yaw"))
		_player.call("face_now", wrapf(float(_st["yaw0"]) + float(step["spin"]) * _step_t, -PI, PI))
	if not step.has("until"):
		return false
	var zombies := _zombies()
	match String(step["until"]):
		"search":
			return zombies.any(func(z: Node) -> bool: return _state_name(z) == "SEARCH")
		"wander":
			return zombies.all(func(z: Node) -> bool: return _state_name(z) == "WANDER")
		"chase":
			return zombies.any(func(z: Node) -> bool: return _state_name(z) == "CHASE")
		"lost":
			return zombies.all(func(z: Node) -> bool: return not bool(z.get("sees_target")))
	return false


func _step_pickup(step: Dictionary) -> bool:
	var melee := _player.get("melee") as Node
	if melee == null:
		return true
	var wanted := String(step["item"])
	if _held_id(melee) == wanted or _carried_id(melee) == wanted:
		return true
	var item := _find_item(wanted)
	if item == null or int(_st.get("tries", 0)) >= PICKUP_TRIES:
		return true
	if not _steer(_flat(item.global_position), PICKUP_STOP, String(step.get("mode", "walk"))):
		return false
	if bool(melee.call("is_picking_up")):
		return false
	if float(_st.get("next_try", 0.0)) <= _step_t:
		_press("interact")
		_st["tries"] = int(_st.get("tries", 0)) + 1
		_st["next_try"] = _step_t + 0.8
	return false


## Připlížení k nejbližší zombii: míří na bod `dist` m (výchozí 1) za jejími zády; hotovo, když je
## u něj, nebo když je od zombie blíž než `dist` (otočila se).
func _step_approach(step: Dictionary) -> bool:
	var z := _nearest_zombie()
	if z == null:
		return true
	var dist := float(step.get("dist", 1.0))
	var zpos := _flat(z.global_position)
	if zpos.distance_to(_flat(_player.global_position)) <= dist:
		return true
	var target := BotPlan.behind_point(zpos, float(z.get("facing_yaw")), dist)
	return _steer(target, 0.3, String(step.get("mode", "walk")))


## Boj jako QA: nechá zombii přijít (když se blíží, stojí), mávne s předstihem, aby byla v dosahu
## ve chvíli zásahu (`BotPlan.should_swing`), po reakční době klikne na její tehdejší pozici
## s chybou kurzoru σ. Když se nepřibližuje (odhoz, zapotácení), dojde k ní. Během úderu stojí.
## S `click_dist` [min, max] (sekce 12.3 obrany) klikne bez předstihu, jakmile je zombie blíž než
## vzdálenost vylosovaná pro každý úder z rozmezí (jako člověk v playtestu 3).
## S `"mode": "sneak"` drží plížení i ve stoje a během úderu jako opatrný hráč (BUG-25: puštěný Ctrl
## při zastavení zvětšil blízký smysl na `tune_sense_radius` a zombie hráče zezadu hned ucítila).
func _step_fight(step: Dictionary, delta: float) -> bool:
	var done := _fight_tick(step, delta)
	if String(step.get("mode", "walk")) == "sneak":
		Input.action_press("sneak")
	return done


func _fight_tick(step: Dictionary, _delta: float) -> bool:
	var melee := _player.get("melee") as Node
	var z := _nearest_zombie()
	var max_swings := int(step.get("swings", -1))
	var done_swings: int = _st.get("swings", 0)
	if melee == null or z == null:
		return true
	if bool(step.get("until_down", false)) and bool(z.call("is_down")):
		_release_all()
		return true
	if bool(melee.call("is_move_slowed")):
		# Švih do zásahu, odraz a minutí drží bota na místě; po odrazu je pohyb volný (pravidlo 104), takže
		# jde za zombií a klik si uloží do paměti (108), jako hráč.
		_release_moves()
		return false
	if max_swings >= 0 and done_swings >= max_swings and not _attack_held:
		return true
	if step.has("react"):
		return _react_tick(step, z)
	if String(step.get("aim", "")) == "kick":
		return _kick_tick(step, melee, z)
	# Ležící zombii dorazí taktika „heavy“ rychlými ranami (do hlavy, pravidlo 110), pokud zrovna nedrží nápřah.
	if step.has("aim") and (_attack_held or not bool(z.call("is_down"))):
		return _aim_tick(step, melee, z)
	var reaction: Array = step.get("reaction", DEFAULT_REACTION)
	if not _st.has("reaction"):
		_st["reaction"] = _rng.randf_range(float(reaction[0]), float(reaction[1]))
		_st["click_d"] = BotPlan.click_distance(step, _rng)
	if _st.has("click_at"):
		_release_moves()
		if _step_t >= float(_st["click_at"]):
			var sigma := float(step.get("sigma", _scenario.get("sigma", DEFAULT_SIGMA)))
			var aim := BotPlan.aim_point(_flat(z.global_position), sigma, _rng)
			var here := _flat(_player.global_position)
			_player.call("face_now", atan2(-(aim.x - here.x), -(aim.y - here.y)))
			_press("attack")
			_st.erase("click_at")
			_st.erase("reaction")
			_st.erase("click_d")
			_st["swings"] = done_swings + 1
		return false
	var stats: Dictionary = melee.call("current_stats")
	var reach := float(stats["reach"])
	var me := _flat(_player.global_position)
	var to_me := me - _flat(z.global_position)
	var dist := to_me.length()
	var zv: Vector3 = z.get("velocity")
	var closing := Vector2(zv.x, zv.z).dot(to_me.normalized()) if dist > 0.01 else 0.0
	var click_d := float(_st["click_d"])
	if click_d >= 0.0:
		if dist <= click_d:
			_st["click_at"] = _step_t
			_release_moves()
		elif closing > APPROACH_WAIT_SPEED:
			_release_moves()
		else:
			_steer(_flat(z.global_position), minf(click_d, reach * 0.8), String(step.get("mode", "walk")))
	elif BotPlan.should_swing(dist, closing, float(_st["reaction"]) + float(stats["hit_time"]), reach):
		_st["click_at"] = _step_t + float(_st["reaction"])
		_release_moves()
	elif closing > APPROACH_WAIT_SPEED:
		_release_moves()
	else:
		_steer(_flat(z.global_position), reach * 0.8, String(step.get("mode", "walk")))
	return false


## Sekce 14 (pravidlo 111, O1z a V1z): nápřah do hlavy nebo kopnutí. Když je zombie blíž než dosah
## + `AIM_START_EXTRA` (nebo v něm bude do `AIM_START_LEAD` s) a úder neběží, bot stiskne útok a drží.
## Co dál, rozhodne `BotPlan.heavy_step`: plný nápřah pustí (chyba načasování |N(0, `aim_sigma`)| s),
## ležící dorazí. Zombie daleko a nepřibližuje se: jde k ní. Dojde-li zombie na dosah kopnutí dřív,
## než se nápřah nabije, bot kopne: před nápřahem (`BotPlan.kick_first`, `_kick_tick`), nebo z drženého
## nápřahu (`HeavyStep.KICK`; RMB nápřah zruší a kopne, pravidlo 92), LMB pak pustí o snímek později.
func _aim_tick(step: Dictionary, melee: Node, z: Node3D) -> bool:
	var stats: Dictionary = melee.call("current_stats")
	var reach := float(stats["reach"])
	var me := _flat(_player.global_position)
	var to_me := me - _flat(z.global_position)
	var dist := to_me.length()
	var zv: Vector3 = z.get("velocity")
	var closing := Vector2(zv.x, zv.z).dot(to_me.normalized()) if dist > 0.01 else 0.0
	var down := bool(z.call("is_down"))
	var mode := String(step.get("mode", "walk"))
	var kick_reach := float(melee.get("tune_kick_range")) + float(melee.get("tune_reach_tolerance"))
	if _st.get("drop_attack", false):
		# Kop zrušil nápřah (pravidlo 92): puštění LMB až po něm, v jiném snímku, nic neudeří.
		_attack_event(false)
		_st.erase("drop_attack")
		_st["next_press"] = _step_t + AIM_PRESS_GAP
		return false
	if not _attack_held and (_st.has("kick_at") or BotPlan.kick_first(dist, closing, down,
			float(melee.call("charge_time")), kick_reach * 0.9)):
		return _kick_tick(step, melee, z)
	if not _attack_held:
		var idle := int((melee.get("_swing") as Dictionary)["phase"]) == 0
		# Hra čte stisk a puštění až v dalším snímku; dvě události v jednom snímku by byly rychlý klik.
		idle = idle and _step_t >= float(_st.get("next_press", 0.0))
		if idle and (dist <= reach + AIM_START_EXTRA or BotPlan.should_swing(dist, closing, AIM_START_LEAD, reach)):
			_st["aim_start"] = _step_t
			_release_moves()
			_attack_event(true)
		elif closing > APPROACH_WAIT_SPEED:
			_release_moves()
		else:
			_steer(_flat(z.global_position), reach * 0.8, mode)
		return false
	if not bool(melee.call("is_aiming")) and _step_t - float(_st.get("aim_start", 0.0)) > 0.1:
		# Nápřah zrušilo chycení nebo E/G: pustit a začít znovu.
		_attack_event(false)
		_st["next_press"] = _step_t + AIM_PRESS_GAP
		_st.erase("release_at")
		return false
	if dist > reach * 0.8 and closing <= APPROACH_WAIT_SPEED:
		_steer(_flat(z.global_position), reach * 0.8, mode)
	else:
		_release_moves()
	if _st.has("release_at"):
		if _step_t >= float(_st["release_at"]):
			_face_zombie(step, z)
			_release_moves()
			_attack_event(false)
			_st["next_press"] = _step_t + AIM_PRESS_GAP
			_st.erase("release_at")
			_st["swings"] = int(_st.get("swings", 0)) + 1
		return false
	var sigma := float(step.get("aim_sigma", DEFAULT_AIM_SIGMA))
	if _st.has("aim_kick_at"):
		if _step_t >= float(_st["aim_kick_at"]):
			_st.erase("aim_kick_at")
			_kick(step, z)
			_st["drop_attack"] = true
		return false
	var choice := BotPlan.heavy_step(float(melee.call("charge_fraction")), dist, closing, down,
		reach + float(melee.get("tune_reach_tolerance")) * 0.5, float(stats["hit_time"]), kick_reach * 0.9,
		float(melee.get("tune_kick_windup")) + KICK_PLAN_LEAD)
	match choice:
		BotPlan.HeavyStep.RELEASE:
			_st["release_at"] = _step_t + absf(_rng.randfn(0.0, sigma))
		BotPlan.HeavyStep.KICK:
			_st["aim_kick_at"] = _step_t + maxf(0.0, KICK_PLAN_LEAD + _rng.randfn(0.0, sigma))
	return false


## Sekce 14 (pravidlo 111, K1): jen kopání. Nechá zombii přijít a kopne, aby byla při zásahu v dosahu
## kopnutí, se stejnou chybou načasování jako taktika „heavy“; když se nepřibližuje, dojde k ní.
## Boj jako volba, pravidlo 114 (boti O1v a O1vk): bot stojí a nechá zombii přijít. Jakmile začne nápřah výpadu
## (`lunge_time_left` > 0), po reakční době klikne (`react: click`) nebo kopne (`react: kick`) na ni, jednou.
func _react_tick(step: Dictionary, z: Node3D) -> bool:
	_release_moves()
	if _st.has("react_done"):
		return false
	if float(z.call("lunge_time_left")) <= 0.0:
		return false
	if not _st.has("react_at"):
		var reaction: Array = step.get("reaction", DEFAULT_REACTION)
		_st["react_at"] = _step_t + _rng.randf_range(float(reaction[0]), float(reaction[1]))
	if _step_t < float(_st["react_at"]):
		return false
	_face_zombie(step, z)
	if String(step["react"]) == "kick":
		_press("kick")
	else:
		_press("attack")
	_st["react_done"] = true
	_st["swings"] = int(_st.get("swings", 0)) + 1
	return false


func _kick_tick(step: Dictionary, melee: Node, z: Node3D) -> bool:
	if _st.has("kick_at"):
		_release_moves()
		if _step_t >= float(_st["kick_at"]):
			_kick(step, z)
			_st.erase("kick_at")
		return false
	var kick_reach := (float(melee.get("tune_kick_range")) + float(melee.get("tune_reach_tolerance"))) * 0.9
	var me := _flat(_player.global_position)
	var to_me := me - _flat(z.global_position)
	var dist := to_me.length()
	var zv: Vector3 = z.get("velocity")
	var closing := Vector2(zv.x, zv.z).dot(to_me.normalized()) if dist > 0.01 else 0.0
	var lead := float(melee.get("tune_kick_windup")) + KICK_PLAN_LEAD
	if BotPlan.should_swing(dist, closing, lead, kick_reach):
		var sigma := float(step.get("aim_sigma", DEFAULT_AIM_SIGMA))
		_st["kick_at"] = _step_t + maxf(0.0, KICK_PLAN_LEAD + _rng.randfn(0.0, sigma))
		_release_moves()
	elif closing > APPROACH_WAIT_SPEED:
		_release_moves()
	else:
		_steer(_flat(z.global_position), kick_reach * 0.8, String(step.get("mode", "walk")))
	return false


## Natočí hráče k zombii s chybou kurzoru σ (jako člověk) a kopne (pravé tlačítko).
func _kick(step: Dictionary, z: Node3D) -> void:
	_face_zombie(step, z)
	_release_moves()
	_press("kick")
	_st["swings"] = int(_st.get("swings", 0)) + 1


## Natočí hráče k pozici zombie s chybou kurzoru σ (`sigma` kroku nebo scénáře).
func _face_zombie(step: Dictionary, z: Node3D) -> void:
	var sigma := float(step.get("sigma", _scenario.get("sigma", DEFAULT_SIGMA)))
	var aim := BotPlan.aim_point(_flat(z.global_position), sigma, _rng)
	var me := _flat(_player.global_position)
	_player.call("face_now", atan2(-(aim.x - me.x), -(aim.y - me.y)))


# --- Vstupy ------------------------------------------------------------------

## Nastaví vstup pohybu k `target` (x, z); vrací true, když je blíž než `stop` (pak stojí).
func _steer(target: Vector2, stop: float, mode: String) -> bool:
	var d := target - _flat(_player.global_position)
	if d.length() <= stop:
		_release_moves()
		return true
	var input := BotPlan.move_input(d, float(_player.get("camera_yaw")))
	_set_axis("move_right", "move_left", input.x)
	_set_axis("move_back", "move_forward", input.y)
	_set_run_toggle(mode == "run")
	_hold("sprint", mode == "sprint")
	_hold("sneak", mode == "sneak")
	return false


## Běh (Tělo a útěk): bot nastaví přepínač běhu hráče přímo, ne ťukem Shiftu (varianta A by krátký
## stisk sprintu bota, třeba na konci kroku, vyložila jako ťuk a nechala běh zapnutý).
func _set_run_toggle(on: bool) -> void:
	var sprint_input: Variant = _player.get("sprint_input")
	if sprint_input is Dictionary:
		(sprint_input as Dictionary)["toggle"] = on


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
	for a in ["move_left", "move_right", "move_forward", "move_back", "sprint", "sneak"]:
		Input.action_release(a)


func _release_all() -> void:
	_release_moves()
	if _attack_held:
		_attack_event(false)


## Stisk nebo puštění útoku zvlášť (nápřah, sekce 14): stisk nabíjí, puštění udeří.
func _attack_event(pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = "attack"
	ev.pressed = pressed
	Input.parse_input_event(ev)
	_attack_held = pressed


## Stisk a puštění akce jako událost (`_unhandled_input` ve hře), ne držení.
func _press(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)


# --- Pomocné -----------------------------------------------------------------

func _zombies() -> Array[Node]:
	return get_nodes_in_group("zombie")


func _nearest_zombie() -> Node3D:
	var best: Node3D = null
	var me := _flat(_player.global_position)
	for node in _zombies():
		var z := node as Node3D
		if z == null or bool(z.get("dead")):
			continue
		if best == null or _flat(z.global_position).distance_to(me) < _flat(best.global_position).distance_to(me):
			best = z
	return best


func _state_name(zombie: Node) -> String:
	var brain: Script = load("res://scripts/zombie/zombie_brain.gd")
	return String(brain.get_script_constant_map()["State"].find_key(int(zombie.get("state"))))


func _find_item(item_id: String) -> Node3D:
	for node in get_nodes_in_group("item"):
		var data: Variant = node.get("data")
		if data != null and String((data as Resource).get("id")) == item_id:
			return node as Node3D
	return null


## Loot (0.0.6): dojde ke kontejneru `container`, drží E, dokud se neprohledá (nejdéle `max_search` s), a pak
## sebere vysypané předměty u něj (nejvýš `take`, výchozí 3; každý nejvýš PICKUP_TRIES pokusů).
## Při chycení nebo rvačce krok skončí (bot se loot neučí zachraňovat, scénář ho ukončí).
func _step_loot(step: Dictionary) -> bool:
	var container: Node3D = null
	for node in get_nodes_in_group("container"):
		if String(node.get("container_id")) == String(step["container"]):
			container = node as Node3D
	var melee := _player.get("melee") as Node
	if container == null or melee == null:
		return true
	var phase := String(_st.get("phase", "go"))
	var mode := String(step.get("mode", "walk"))
	if phase == "go":
		if not bool(container.call("is_searchable")):
			_st["phase"] = "gather"
			return false
		if float(container.call("edge_distance", _player.global_position)) > 0.9:
			_steer(_flat(container.global_position), 0.0, mode)
			return _step_t > float(step.get("max_walk", 40.0))
		_release_moves()
		_st["phase"] = "search"
		_st["t_search"] = _step_t
		return false
	if phase == "search":
		if bool(container.get("searched")) or _step_t - float(_st["t_search"]) > float(step.get("max_search", 8.0)):
			_hold("interact", false)
			_st["phase"] = "gather"
			_st["picked"] = 0
			return false
		_hold("interact", true)
		return false
	# gather
	var target: Node3D = null
	var best := 3.5
	for node in get_nodes_in_group("item"):
		var it := node as Node3D
		if it == null or not it.has_meta("spilled") or not bool(it.call("is_available")):
			continue
		var d := _flat(it.global_position).distance_to(_flat(container.global_position))
		if d < best:
			best = d
			target = it
	if target == null or int(_st.get("picked", 0)) >= int(step.get("take", 3)) or int(_st.get("tries", 0)) >= PICKUP_TRIES * 3:
		return true
	if not _steer(_flat(target.global_position), PICKUP_STOP, mode):
		return false
	if bool(melee.call("is_picking_up")):
		return false
	if float(_st.get("next_try", 0.0)) <= _step_t:
		_press("interact")
		_st["tries"] = int(_st.get("tries", 0)) + 1
		_st["next_try"] = _step_t + 0.9
		if _st["tries"] % PICKUP_TRIES == 0:
			_st["picked"] = int(_st.get("picked", 0)) + 1
	return false


func _carried_id(melee: Node) -> String:
	var carried: Variant = melee.get("carried")
	if carried == null:
		return ""
	var data: Variant = (carried as Node).get("data")
	return String((data as Resource).get("id")) if data != null else ""


func _held_id(melee: Node) -> String:
	var held: Variant = melee.get("held")
	if held == null:
		return ""
	var data: Variant = (held as Node).get("data")
	return String((data as Resource).get("id")) if data != null else ""


static func _xz(a: Variant) -> Vector2:
	var arr: Array = a
	return Vector2(float(arr[0]), float(arr[1]))


static func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)
