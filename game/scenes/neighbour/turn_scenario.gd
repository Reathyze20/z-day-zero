extends Node
## Pokusy proměny (0.0.3c, pravidla 16–20 v docs/design/promena_a_utek.md). Jedno spuštění
## scény = série pokusů. Pokus začíná startem nebo resetem (F4, jen debug build) a končí
## CAUGHT / ESCAPED / UNNOTICED; hra ho sama nerestartuje. Výsledek se týká kterékoli zombie
## (kousač po vyrušení i zombie z proměny). Měří vzdálenosti hráče od souseda při kousnutí,
## na začátku ztuhnutí a při proměně, „viděl kousnutí“, „sledoval proměnu“, „utíkal předem“,
## „vyrušil kousače“ (a čím), „proplížil se“ a čas od proměny do výsledku. Souhrn ukazuje F3.
## Obrana (0.0.3d, pravidla 27–29): výsledek KILLED, F4 vrací předměty (skupina `item`),
## měří boj (údery, zásahy, předměty, rozbití, největší hluk zásahu, úder a útěk).
## Shift+F4 = rychlý reset do boje: vše jako F4, ale zombie je hned proměněná a honí hráče;
## pokus má příznak `quick` (v [auto] řádku „(quick)“), kousnutí a proměnu neměří.
## Obrana 12.5: chycení ukončí pokus, zombie drží hráče až do F4 / Shift+F4 a HUD ukáže
## „CHYCEN – F4 / Shift+F4“ (i mimo debug build), jen v `grab_mode` 0.
## Rvačka při chycení (0.0.3e+, docs/design/rvacka_pri_chyceni.md, pravidla 26 a 27): v `grab_mode` 1
## chycení pokus neukončí, výsledek je nejhorší stav rvaček (DEAD > WOUNDED > ESCAPED_GRAB > ostatní),
## smrt pokus ukončí hned.
## F6 = menu scénářů (`scenes/debug/scenario_menu.gd`), F4 pak opakuje zvolený scénář.

const Brain := preload("res://scripts/neighbour/neighbour_brain.gd")
const ZombieBrain := preload("res://scripts/zombie/zombie_brain.gd")
const NeighbourScript := preload("res://scenes/neighbour/neighbour.gd")
const ZombieScript := preload("res://scenes/zombie/zombie.gd")
const ScenarioMenu := preload("res://scenes/debug/scenario_menu.gd")
const PlaytestNotes := preload("res://scripts/debug/playtest_notes.gd")
const MoveMetrics := preload("res://scripts/player/move_metrics.gd")

## O kolik metrů se hráč během krmení a křečí vzdálí, aby to bylo „utíkal předem“ (pravidlo 19).
const FLED_THRESHOLD: float = 3.0
## Názvy příčin vyrušení kousače (`Events.biter_disturbed`, cause 0-2).
const DISTURB_NAMES: PackedStringArray = ["blízkost", "zrak", "hluk"]

## Soused, jehož proměnu pokus sleduje.
@export var neighbour_path: NodePath
## Kam F4 vrátí hráče (start v docs/levels/zombie_arena.json).
@export var player_start: Vector3 = Vector3(8.0, 0.1, 12.0)
## Co udělá chycení (přepínač scénáře, ne `tune_*`, rvačka pravidlo 26): 0 = drží do resetu a ukončí
## pokus (obrana 12.5, regresní boti), 1 = rvačka, 2 = chycení z 0.0.3 (pustí po 2 s, omámení, hledání).
## Nastaví se hráčům na začátku každého pokusu (`Player.grab_mode`).
@export_range(0, 2) var grab_mode: int = 1
## Zapisovat strojový řádek výsledku do F2 poznámek (bot `tests/bot_runner.gd` ho vypne, ať nemíchá
## své pokusy do poznámek režiséra).
@export var save_machine_lines: bool = true

## Dokončené pokusy (Dictionary: outcome, dist_bite, dist_down, dist_collapse, dist_turn, saw_bite,
## watched_turn, fled_early, disturbed, disturb_cause, feed_min_dist, sneaked, time_to_outcome).
var attempts: Array[Dictionary] = []
var attempt_index: int = 1
var current: Dictionary = {}
var outcome: Brain.Outcome = Brain.Outcome.RUNNING

var _neighbour: NeighbourScript
var _bitten: bool = false
var _turned: bool = false
## Zombie ze souseda dovstávala (`risen`); do té doby může pokus skončit jen chycením (BUG-13).
var _risen: bool = false
var _caught: bool = false
## Nejhorší výsledek rvaček v pokusu (RUNNING = žádná), rvačka pravidlo 27.
var _grapple_worst: Brain.Outcome = Brain.Outcome.RUNNING
var _killed: bool = false
var _was_chase: bool = false
var _since_turn: float = 0.0
## Nejmenší vzdálenost hráče od žeroucího kousače (m), pro „proplížil se“.
var _feed_min_dist: float = INF
var _enabled: bool = false
var _layer: CanvasLayer
var _label: Label
var _caught_label: Label
## Menu scénářů F6 (jen debug build); F4 přes něj opakuje zvolený scénář.
var _menu: ScenarioMenu


func _ready() -> void:
	_neighbour = get_node_or_null(neighbour_path) as NeighbourScript
	Events.neighbour_bitten.connect(_on_bitten)
	Events.neighbour_state_changed.connect(_on_state_changed)
	Events.neighbour_turned.connect(_on_turned)
	Events.player_grabbed.connect(_on_player_grabbed)
	Events.grapple_ended.connect(_on_grapple_ended)
	Events.biter_disturbed.connect(_on_biter_disturbed)
	Events.zombie_killed.connect(_on_zombie_killed)
	Events.melee_swing_started.connect(_on_melee_swing_started)
	Events.melee_swing.connect(_on_melee_swing)
	Events.zombie_hit.connect(_on_zombie_hit)
	Events.melee_swing_interrupted.connect(_on_melee_swing_interrupted)
	Events.item_broken.connect(_on_item_broken)
	Events.zombie_state_changed.connect(_on_zombie_state_changed)
	Events.zombie_track_started.connect(_on_zombie_track_started)
	Events.zombie_burst_started.connect(_on_zombie_burst_started)
	Events.zombie_burst_ended.connect(_on_zombie_burst_ended)
	Events.zombie_climbed.connect(_on_zombie_climbed)
	Events.player_vaulted.connect(_on_player_vaulted)
	_build_caught_label()
	_begin_attempt()
	Events.attempt_started.emit(attempt_index, false)
	if OS.is_debug_build():
		_build_ui()
		_set_enabled(false)
		_menu = ScenarioMenu.new()
		_menu.name = "ScenarioMenu"
		_menu.turn_scenario = self
		add_child(_menu)
	else:
		set_process_unhandled_input(false)


func _unhandled_input(event: InputEvent) -> void:
	# Shift+F4 odpovídá i akci F4 (modifikátory navíc nevadí), proto se ptá jako první.
	if event.is_action_pressed("scenario_quick_restart"):
		restart(true)
	elif event.is_action_pressed("scenario_restart"):
		if _menu != null:
			_menu.replay()
		else:
			restart()
	elif event.is_action_pressed("debug_overlay"):
		_set_enabled(not _enabled)


func _physics_process(delta: float) -> void:
	# Pokus se měří od kousnutí, rychlý reset (Shift+F4) rovnou od proměny. Chycení před
	# kousnutím (F5 zombie, BUG-27) ukončí pokus hned jako CAUGHT.
	var dead := _grapple_worst == Brain.Outcome.DEAD
	if not Brain.should_evaluate(_bitten or _turned, _caught or dead) or outcome != Brain.Outcome.RUNNING \
			or _neighbour == null:
		return
	_track_feeding()
	var all_calm := true
	var chasing := false
	for z in _zombies():
		if z.state == ZombieBrain.State.CHASE:
			_was_chase = true
			chasing = true
		if z.state != ZombieBrain.State.WANDER or z.scripted:
			all_calm = false
	if chasing:
		current["chase_time"] = float(current["chase_time"]) + delta
	if _turned:
		_since_turn += delta
	# Před proměnou a během vstávání končí pokus jen chycením; ESCAPED a UNNOTICED se hodnotí
	# až po vstání zombie ze souseda (BUG-13).
	var result := Brain.evaluate_attempt(_caught, _turned and _risen, _was_chase, _was_chase and all_calm,
		_since_turn if _turned else -INF, _neighbour.tune_unnoticed_timeout, _killed)
	result = Brain.attempt_outcome(result, _grapple_worst)
	if result != Brain.Outcome.RUNNING:
		_finish(result)


## Aktivní zombie scénáře (kousač a zombie z proměny); spící a mizející se nepočítají.
func _zombies() -> Array[ZombieScript]:
	var result: Array[ZombieScript] = []
	for z: ZombieScript in [_neighbour.biter, _neighbour.zombie]:
		if z != null and z.active:
			result.append(z)
	return result


func _track_feeding(force: bool = false) -> void:
	var b := _neighbour.biter
	if b == null or not (force or b.is_feeding()):
		return
	for node in get_tree().get_nodes_in_group("player"):
		var p := node as Node3D
		if p != null:
			var d := Vector2(p.global_position.x - b.global_position.x,
				p.global_position.z - b.global_position.z).length()
			_feed_min_dist = minf(_feed_min_dist, d)


func _process(_delta: float) -> void:
	if _enabled:
		_label.text = summary_text()


## Reset pokusu (F4): rozběhnutý pokus se nepočítá, soused zdravý, zombie spí, hráči na startu.
## `quick` (Shift+F4): soused rovnou proměněný, zombie u startu hráče hned honí (`quick_reset`).
func restart(quick: bool = false) -> void:
	if outcome != Brain.Outcome.RUNNING:
		attempt_index += 1
	else:
		print("[pokus %d] přerušen resetem, nepočítá se" % attempt_index)
	if not quick:
		for node in get_tree().get_nodes_in_group("neighbour"):
			if node.has_method("reset"):
				node.call("reset")
	# Předměty zpět na místa s plnou výdrží (pravidlo 27), i ty v rukou a rozbité.
	for node in get_tree().get_nodes_in_group("item"):
		if node.has_method("reset"):
			node.call("reset")
	var offset := 0.0
	for node in get_tree().get_nodes_in_group("player"):
		if node.has_method("reset_to"):
			# Víc hráčů (co-op) vedle sebe, ať nestojí v sobě.
			node.call("reset_to", player_start + Vector3(offset, 0.0, 0.0))
			offset += 1.0
	_begin_attempt()
	if quick:
		# Až po hráčích: zombie se staví k jejich startu a honí nejbližšího.
		for node in get_tree().get_nodes_in_group("neighbour"):
			if node.has_method("quick_reset"):
				node.call("quick_reset", player_start)
		current["quick"] = true
		_turned = true
		# Zombie stojí hned (bez vstávání), ESCAPED a UNNOTICED se hodnotí od začátku.
		_risen = true
		print("[pokus %d] rychlý reset do boje" % attempt_index)
	Events.attempt_started.emit(attempt_index, quick)


func summary_text() -> String:
	var lines: PackedStringArray = []
	var status: String = "běží" if outcome == Brain.Outcome.RUNNING else Brain.Outcome.keys()[outcome]
	lines.append("Pokus %d%s: %s   (F4 = nový pokus, Shift+F4 = rovnou boj, F6 = scénáře, F7 = hřiště)" % [attempt_index,
		" (quick)" if current.get("quick", false) else "", status])
	if current.has("dist_bite"):
		lines.append("  kousnutí %s m%s" % [_num(current["dist_bite"]), ", viděl" if current["saw_bite"] else ""])
	if _bitten:
		var feed := "  kousač: "
		if current.get("disturbed", false):
			feed += "vyrušen (%s)" % DISTURB_NAMES[int(current["disturb_cause"])]
		else:
			feed += "nevyrušen, nejblíž %s m%s" % [_num(_feed_min_dist), ", proplížil se" if _sneaked() else ""]
		lines.append(feed)
	if current.has("dist_collapse"):
		lines.append("  ztuhnutí %s m%s" % [_num(current["dist_collapse"]),
			", utíkal předem" if current["fled_early"] else ""])
	if current.has("dist_turn"):
		lines.append("  proměna %s m%s, od proměny %s s" % [_num(current["dist_turn"]),
			", sledoval" if current["watched_turn"] else "", _num(_since_turn)])
	var s := Brain.summarize(attempts)
	var used: Array = current.get("items", [])
	lines.append("  boj: %s, údery %d, zásahy %d (%s), přerušeno %d, předměty %s, rozbito %d, max hluk %s m" % [
		"ano" if current.get("fought", false) else "ne", current.get("swings", 0), current.get("hits", 0),
		Brain.hit_ratio_text(int(current.get("swings", 0)), int(current.get("hits", 0))),
		current.get("interrupted", 0),
		", ".join(PackedStringArray(used)) if not used.is_empty() else "-",
		current.get("broken", 0), _num(current.get("max_hit_noise", 0.0))])
	lines.append("  " + Brain.zone_text(current).trim_prefix(", "))
	lines.append("Souhrn %d (rychlý reset %d): CAUGHT %d / ESCAPED %d / KILLED %d / UNNOTICED %d" % [
		s["total"], s["quick"], s["caught"], s["escaped"], s["killed"], s["unnoticed"]])
	lines.append("rvačka (režim %d): VYPROSTIL %d / ZRANĚN %d / MRTEV %d, rvaček v pokusu %d" % [grab_mode,
		s["escaped_grab"], s["wounded"], s["dead"], int(current.get("grapples", 0))])
	lines.append("bojoval %d (zabil %d, chycen %d), vyhnul se %d, úder a útěk %d, předmětů %d" % [
		s["fought"], s["fought_killed"], s["fought_caught"], s["avoided"], s["hit_and_run"], s["items_used"]])
	lines.append("údery %d, zásahy %d (%s), přerušeno %d, rozbito %d, max hluk zásahu %s m" % [s["swings"],
		s["hits"], Brain.hit_ratio_text(int(s["swings"]), int(s["hits"])), s["interrupted"],
		s["broken"], _num(s["max_hit_noise"])])
	lines.append("viděl kousnutí %d, sledoval proměnu %d, utíkal předem %d" % [s["saw_bite"],
		s["watched_turn"], s["fled_early"]])
	lines.append("vyrušil kousače %d, proplížil se %d" % [s["disturbed"], s["sneaked"]])
	return "\n".join(lines)


# --- Měření ----------------------------------------------------------------------

func _begin_attempt() -> void:
	current = {"fought": false, "swings": 0, "hits": 0, "interrupted": 0, "items": [], "broken": 0,
		"max_hit_noise": 0.0, "searches": 0, "found_in_search": 0, "tracks": 0, "caught_tracked": 0,
		"chase_time": 0.0, "bursts": 0, "bursts_missed": 0, "vaults": 0, "climbs": 0, "climb_falls": 0,
		"grapples": 0}
	outcome = Brain.Outcome.RUNNING
	_grapple_worst = Brain.Outcome.RUNNING
	for player in get_tree().get_nodes_in_group("player"):
		if "grab_mode" in player:
			player.set("grab_mode", grab_mode)
	_bitten = false
	_turned = false
	_risen = false
	_caught = false
	_killed = false
	_was_chase = false
	_since_turn = 0.0
	_feed_min_dist = INF
	if _caught_label != null:
		_caught_label.visible = false


func _sneaked() -> bool:
	return Brain.sneaked_past(_feed_min_dist, bool(current.get("disturbed", false)),
		_neighbour.tune_sneak_past_distance)


## Vzdálenost nejbližšího hráče od souseda, zda je mezi nimi zeď a zda je soused v záběru.
func _player_view() -> Dictionary:
	var p := _neighbour.nearest_player() if _neighbour != null else null
	if p == null:
		return {"dist": INF, "wall": true, "in_view": false}
	return {"dist": _neighbour.flat_distance_to(p), "wall": _neighbour.view_blocked(p),
		"in_view": _neighbour.in_camera_view()}


func _on_bitten(neighbour: Node3D, _biter: Node3D) -> void:
	if neighbour != _neighbour or outcome != Brain.Outcome.RUNNING:
		return
	var v := _player_view()
	_bitten = true
	current["dist_bite"] = v["dist"]
	current["saw_bite"] = Brain.watched(v["dist"], v["wall"], v["in_view"], _neighbour.tune_watch_radius)


func _on_state_changed(neighbour: Node3D, _old_state: int, new_state: int) -> void:
	if neighbour != _neighbour or outcome != Brain.Outcome.RUNNING:
		return
	if new_state == Brain.State.DOWN:
		current["dist_down"] = _player_view()["dist"]
	elif new_state == Brain.State.COLLAPSED:
		# „Utíkal předem“ = během krmení a křečí (DOWN + CONVULSING) se vzdálil o 3 m.
		var v := _player_view()
		current["dist_collapse"] = v["dist"]
		current["fled_early"] = Brain.fled_early(float(current.get("dist_down", v["dist"])), v["dist"],
			FLED_THRESHOLD)


func _on_turned(neighbour: Node3D, zombie: Node3D) -> void:
	if neighbour != _neighbour or outcome != Brain.Outcome.RUNNING:
		return
	var z := zombie as ZombieScript
	if z != null:
		if not z.risen.is_connected(_on_zombie_risen):
			z.risen.connect(_on_zombie_risen)
		# Bez vstávání (`tune_rise_time` 0) zombie vstala už při aktivaci.
		_risen = z.rise_time_left() <= 0.0
	var v := _player_view()
	current["dist_turn"] = v["dist"]
	current["watched_turn"] = Brain.watched(v["dist"], v["wall"], v["in_view"], _neighbour.tune_watch_radius)
	_turned = true
	_since_turn = 0.0


func _on_player_grabbed(player: Node3D, zombie: Node3D) -> void:
	var holds := grab_mode == Player.GRAB_HOLD
	if holds:
		# 12.5: drží kterákoli zombie (i F5), pokus končí; další chycení už zombie nevyšle (98).
		zombie.call("hold_grab")
		player.call("hold_grab")
		_caught_label.visible = true
	if grab_mode == Player.GRAB_GRAPPLE:
		# Rvačka: chycení pokus neukončí, výsledek přijde s `grapple_ended`.
		return
	if Brain.grab_counts(_bitten or _turned, _is_scenario_zombie(zombie), holds):
		# zombie_honicka 28: chycení během stopy nebo do 2 s po ní.
		if not _caught and outcome == Brain.Outcome.RUNNING and zombie.has_method("tracked_recently") \
				and bool(zombie.call("tracked_recently")):
			current["caught_tracked"] = int(current["caught_tracked"]) + 1
		_caught = true


## Rvačka (pravidlo 27): pokus si pamatuje nejhorší výsledek rvačky; smrt ho ukončí v `_physics_process`.
func _on_grapple_ended(_player: Node3D, _zombie: Node3D, result: int, _info: Dictionary) -> void:
	if outcome != Brain.Outcome.RUNNING:
		return
	current["grapples"] = int(current.get("grapples", 0)) + 1
	_grapple_worst = Brain.worse_grapple(_grapple_worst, result as Brain.Outcome)


## Zombie scénáře: kousač nebo zombie ze souseda (ne ladicí zombie z F5).
func _is_scenario_zombie(zombie: Node3D) -> bool:
	return _neighbour != null and zombie != null and (zombie == _neighbour.zombie or zombie == _neighbour.biter)


## zombie_honicka 28: kolikrát přešla do hledání a kolikrát hráče při hledání našla.
func _on_zombie_state_changed(zombie: Node3D, old_state: int, new_state: int, _reason: int) -> void:
	if outcome != Brain.Outcome.RUNNING or not _is_scenario_zombie(zombie):
		return
	if new_state == ZombieBrain.State.SEARCH:
		current["searches"] = int(current["searches"]) + 1
	elif old_state == ZombieBrain.State.SEARCH and new_state == ZombieBrain.State.CHASE:
		current["found_in_search"] = int(current["found_in_search"]) + 1


func _on_zombie_track_started(zombie: Node3D, _player: Node3D) -> void:
	if outcome == Brain.Outcome.RUNNING and _is_scenario_zombie(zombie):
		current["tracks"] = int(current["tracks"]) + 1


## 0.0.3e pravidlo 56: výpady, minuté výpady (skončily bez chycení), přelezení a pády zombie scénáře.
func _on_zombie_burst_started(zombie: Node3D) -> void:
	_count_for(zombie, "bursts")


func _on_zombie_burst_ended(zombie: Node3D, missed: bool) -> void:
	if missed:
		_count_for(zombie, "bursts_missed")


func _on_zombie_climbed(zombie: Node3D, fell: bool) -> void:
	_count_for(zombie, "climbs")
	if fell:
		_count_for(zombie, "climb_falls")


func _on_player_vaulted(_player: Node3D, _tired: bool) -> void:
	if outcome == Brain.Outcome.RUNNING:
		current["vaults"] = int(current["vaults"]) + 1


func _count_for(zombie: Node3D, key: String) -> void:
	if outcome == Brain.Outcome.RUNNING and _is_scenario_zombie(zombie):
		current[key] = int(current[key]) + 1


func _on_zombie_risen(_zombie: Node3D) -> void:
	if _turned:
		_risen = true


func _on_biter_disturbed(biter: Node3D, cause: int) -> void:
	if _neighbour == null or biter != _neighbour.biter or outcome != Brain.Outcome.RUNNING:
		return
	if not current.get("disturbed", false):
		_track_feeding(true)
		current["disturbed"] = true
		current["disturb_cause"] = cause


func _on_zombie_killed(zombie: Node3D, _attacker: Node3D) -> void:
	if _turned and _neighbour != null and zombie == _neighbour.zombie:
		_killed = true


## Měření boje (pravidlo 29). Úder se počítá při zahájení, i když ho chycení přeruší (BUG-22).
func _on_melee_swing_started(_player: Node3D, item: Node3D) -> void:
	if outcome != Brain.Outcome.RUNNING:
		return
	current["swings"] = int(current["swings"]) + 1
	if item != null:
		var data := item.get("data") as ItemData
		var items: Array = current["items"]
		if data != null and not items.has(String(data.id)):
			items.append(String(data.id))


func _on_melee_swing_interrupted(_player: Node3D, _item: Node3D) -> void:
	if outcome == Brain.Outcome.RUNNING:
		current["interrupted"] = int(current["interrupted"]) + 1


## Zásah (pravidlo 29). „Bojoval“ = aspoň jeden zásah zombie, která o hráči věděla.
func _on_melee_swing(_player: Node3D, _item: Node3D, target: Node3D, aware: bool, noise: float) -> void:
	if outcome != Brain.Outcome.RUNNING or target == null:
		return
	current["hits"] = int(current["hits"]) + 1
	current["max_hit_noise"] = maxf(float(current["max_hit_noise"]), noise)
	if aware:
		current["fought"] = true


## Kolo 2B (pravidlo 73): zásahy podle zón, podražení / sražení, dorazení a kulhání.
func _on_zombie_hit(_zombie: Node3D, _attacker: Node3D, hit: HitInfo) -> void:
	if outcome == Brain.Outcome.RUNNING:
		Brain.record_zone_hit(current, hit.zone, hit.knocked_down, hit.was_down, hit.limp_after)


func _on_item_broken(_item: Node3D, _at: Vector3) -> void:
	if outcome == Brain.Outcome.RUNNING:
		current["broken"] = int(current["broken"]) + 1


func _finish(result: Brain.Outcome) -> void:
	outcome = result
	current["outcome"] = result
	current["time_to_outcome"] = _since_turn if _turned else -INF
	current["feed_min_dist"] = _feed_min_dist
	current["sneaked"] = _sneaked()
	attempts.append(current.duplicate())
	Events.attempt_finished.emit(attempt_index, result)
	var cause := int(current.get("disturb_cause", -1))
	print("[pokus %d%s] %s za %s s od proměny | kousnutí %s m (viděl %s), kousač %s, nejblíž %s m (proplížil %s), ztuhnutí %s m (utíkal %s), proměna %s m (sledoval %s)" % [
		attempt_index, ", scénář %s" % current["scenario"] if current.has("scenario") else "",
		Brain.Outcome.keys()[result], _num(float(current["time_to_outcome"])),
		_num(current.get("dist_bite", INF)), current.get("saw_bite", false),
		"vyrušen (%s)" % DISTURB_NAMES[cause] if cause >= 0 else "nevyrušen",
		_num(_feed_min_dist), current["sneaked"],
		_num(current.get("dist_collapse", INF)), current.get("fled_early", false),
		_num(current.get("dist_turn", INF)), current.get("watched_turn", false)])
	print("[pokus %d] boj %s, údery %d, zásahy %d, přerušeno %d, předměty %s, rozbito %d, max hluk zásahu %s m" % [
		attempt_index, current["fought"], current["swings"], current["hits"], current["interrupted"], current["items"],
		current["broken"], _num(current["max_hit_noise"])])
	if OS.is_debug_build() and save_machine_lines:
		_save_machine_line()


## P2 0.0.3d: výsledek pokusu jako strojový řádek do F2 poznámek (export do docs/playtests/).
func _save_machine_line() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var position := player.global_position if player != null else Vector3.ZERO
	var version: String = ProjectSettings.get_setting("application/config/version", "?")
	var line := Brain.machine_line(attempt_index, current)
	if player != null and player.has_method("metrics_record"):
		# Pohyb a stisky hráče (pravidlo 89).
		var rec: Dictionary = player.call("metrics_record")
		line += MoveMetrics.auto_text(rec["move"], rec["presses"])
	var note := PlaytestNotes.make_note(line,
		Time.get_ticks_msec() / 1000.0, position, version)
	if not PlaytestNotes.save(note):
		push_warning("Strojový řádek pokusu se nepodařilo uložit do %s" % PlaytestNotes.FILE)


# --- F3 --------------------------------------------------------------------------

func _set_enabled(value: bool) -> void:
	_enabled = value
	_layer.visible = value


func _build_ui() -> void:
	_layer = CanvasLayer.new()
	add_child(_layer)
	_label = Label.new()
	_label.position = Vector2(16, 16)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 6)
	_layer.add_child(_label)


## Obrana 12.5 (pravidlo 97): nápis uprostřed obrazovky, i mimo debug build, nezávislý na F3.
func _build_caught_label() -> void:
	_caught_label = make_caught_label(self)


## Vrstva s nápisem „CHYCEN – F4 / Shift+F4“ (skrytým) pod `parent`. Sdílí ho hřiště (playground.gd).
static func make_caught_label(parent: Node) -> Label:
	var layer := CanvasLayer.new()
	layer.name = "CaughtLayer"
	parent.add_child(layer)
	var label := Label.new()
	label.name = "CaughtLabel"
	label.text = "CHYCEN – F4 / Shift+F4"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 48)
	label.add_theme_color_override("font_color", Color(1.0, 0.25, 0.2))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 10)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.visible = false
	layer.add_child(label)
	return label


static func _num(value: float) -> String:
	if is_inf(value):
		return "-"
	return ("%.1f" % value).replace(".", ",")
