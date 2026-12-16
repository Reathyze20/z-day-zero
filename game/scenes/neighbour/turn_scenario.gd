extends Node
## Pokusy proměny (0.0.3c, pravidla 16–20 v docs/design/promena_a_utek.md). Jedno spuštění
## scény = série pokusů. Pokus začíná startem nebo resetem (F4, jen debug build) a končí
## CAUGHT / ESCAPED / UNNOTICED; hra ho sama nerestartuje. Výsledek se týká kterékoli zombie
## (kousač po vyrušení i zombie z proměny). Měří vzdálenosti hráče od souseda při kousnutí,
## na začátku ztuhnutí a při proměně, „viděl kousnutí“, „sledoval proměnu“, „utíkal předem“,
## „vyrušil kousače“ (a čím), „proplížil se“ a čas od proměny do výsledku. Souhrn ukazuje F3.

const Brain := preload("res://scripts/neighbour/neighbour_brain.gd")
const ZombieBrain := preload("res://scripts/zombie/zombie_brain.gd")
const NeighbourScript := preload("res://scenes/neighbour/neighbour.gd")
const ZombieScript := preload("res://scenes/zombie/zombie.gd")
const ScenarioMenu := preload("res://scenes/debug/scenario_menu.gd")

## O kolik metrů se hráč během krmení a křečí vzdálí, aby to bylo „utíkal předem“ (pravidlo 19).
const FLED_THRESHOLD: float = 3.0
## Názvy příčin vyrušení kousače (`Events.biter_disturbed`, cause 0-2).
const DISTURB_NAMES: PackedStringArray = ["blízkost", "zrak", "hluk"]

## Soused, jehož proměnu pokus sleduje.
@export var neighbour_path: NodePath
## Kam F4 vrátí hráče (start v docs/levels/zombie_arena.json).
@export var player_start: Vector3 = Vector3(8.0, 0.1, 12.0)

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
var _was_chase: bool = false
var _since_turn: float = 0.0
## Nejmenší vzdálenost hráče od žeroucího kousače (m), pro „proplížil se“.
var _feed_min_dist: float = INF
var _enabled: bool = false
var _layer: CanvasLayer
var _label: Label
## Menu scénářů F6 (jen debug build); F4 přes něj opakuje zvolený scénář.
var _menu: ScenarioMenu


func _ready() -> void:
	_neighbour = get_node_or_null(neighbour_path) as NeighbourScript
	Events.neighbour_bitten.connect(_on_bitten)
	Events.neighbour_state_changed.connect(_on_state_changed)
	Events.neighbour_turned.connect(_on_turned)
	Events.player_grabbed.connect(_on_player_grabbed)
	Events.biter_disturbed.connect(_on_biter_disturbed)
	_begin_attempt()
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
	if event.is_action_pressed("scenario_restart"):
		if _menu != null:
			_menu.replay()
		else:
			restart()
	elif event.is_action_pressed("debug_overlay"):
		_set_enabled(not _enabled)


func _physics_process(delta: float) -> void:
	if not _bitten or outcome != Brain.Outcome.RUNNING or _neighbour == null:
		return
	_track_feeding()
	var all_calm := true
	for z in _zombies():
		if z.state == ZombieBrain.State.CHASE:
			_was_chase = true
		if z.state != ZombieBrain.State.WANDER or z.scripted:
			all_calm = false
	if _turned:
		_since_turn += delta
	# Před proměnou a během vstávání končí pokus jen chycením; ESCAPED a UNNOTICED se hodnotí
	# až po vstání zombie ze souseda (BUG-13).
	var result := Brain.evaluate_attempt(_caught, _turned and _risen, _was_chase, _was_chase and all_calm,
		_since_turn if _turned else -INF, _neighbour.tune_unnoticed_timeout)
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
func restart() -> void:
	if outcome != Brain.Outcome.RUNNING:
		attempt_index += 1
	else:
		print("[pokus %d] přerušen resetem, nepočítá se" % attempt_index)
	for node in get_tree().get_nodes_in_group("neighbour"):
		if node.has_method("reset"):
			node.call("reset")
	var offset := 0.0
	for node in get_tree().get_nodes_in_group("player"):
		if node.has_method("reset_to"):
			# Víc hráčů (co-op) vedle sebe, ať nestojí v sobě.
			node.call("reset_to", player_start + Vector3(offset, 0.0, 0.0))
			offset += 1.0
	_begin_attempt()


func summary_text() -> String:
	var lines: PackedStringArray = []
	var status: String = "běží" if outcome == Brain.Outcome.RUNNING else Brain.Outcome.keys()[outcome]
	lines.append("Pokus %d: %s   (F4 = nový pokus, F6 = scénáře)" % [attempt_index, status])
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
	lines.append("Souhrn %d: CAUGHT %d / ESCAPED %d / UNNOTICED %d" % [s["total"], s["caught"],
		s["escaped"], s["unnoticed"]])
	lines.append("viděl kousnutí %d, sledoval proměnu %d, utíkal předem %d" % [s["saw_bite"],
		s["watched_turn"], s["fled_early"]])
	lines.append("vyrušil kousače %d, proplížil se %d" % [s["disturbed"], s["sneaked"]])
	return "\n".join(lines)


# --- Měření ----------------------------------------------------------------------

func _begin_attempt() -> void:
	current = {}
	outcome = Brain.Outcome.RUNNING
	_bitten = false
	_turned = false
	_risen = false
	_caught = false
	_was_chase = false
	_since_turn = 0.0
	_feed_min_dist = INF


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


func _on_player_grabbed(_player: Node3D, zombie: Node3D) -> void:
	if _bitten and _neighbour != null and (zombie == _neighbour.zombie or zombie == _neighbour.biter):
		_caught = true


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


static func _num(value: float) -> String:
	if is_inf(value):
		return "-"
	return ("%.1f" % value).replace(".", ",")
