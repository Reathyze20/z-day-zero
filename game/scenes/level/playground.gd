extends Node3D
## Hřiště (2026-12-16, režisér): aréna s greybox kryty a `tune_zombie_count` zombiemi, které od startu
## bloudí (WANDER z 0.0.3b). Bez souseda a proměny, hráč hned hraje. Každý pokus postaví zombie
## na náhodná místa (`playground_spawn.gd`): aspoň `tune_spawn_min_distance` od startu hráče, od sebe
## a mimo zdi a kryty, zády k hráči.
## F4 = nové rozestavení a reset hráče i předmětů, Shift+F4 = stejné rozestavení znovu. Chycení spustí
## rvačku (0.0.3e+, pravidlo 29): smrt ukončí pokus (DEAD), zranění a vyproštění pokus neukončí, jen
## přebijí výsledek (pravidlo 27). V `Player.grab_mode` 0 chycení drží jako v obraně 12.5
## („CHYCEN – F4 / Shift+F4“) a ukončí pokus (CAUGHT); smrt všech zombií = KILLED.
## První zombie je v panelu F1 (`Zombie.*` jako ve scénáři, sdílí preset), ostatní od ní každý krok
## přebírají `tune_*`. Záznam pokusů: řádek `attempt` nese `mode: "playground"` a `layout_seed`.

const Spawn := preload("res://scripts/level/playground_spawn.gd")
const ArenaScript := preload("res://scenes/level/zombie_arena.gd")
const TurnScenario := preload("res://scenes/neighbour/turn_scenario.gd")
const Brain := preload("res://scripts/neighbour/neighbour_brain.gd")
const ZombieScene := preload("res://scenes/zombie/zombie.tscn")
const Floor := preload("res://scripts/level/floor_pattern.gd")

## Nejmenší rozestup zombií od sebe a odstup od zdí a krytů (poloměr navmesh agenta 0,5 m + rezerva), m.
const MIN_SPACING: float = 4.0
const CLEARANCE: float = 0.6
## Výška, ve které zombie startuje (jako ve scénáři), m.
const SPAWN_Y: float = 0.1

## Uzel arény (zdi a kryty pro výběr míst).
@export var arena_path: NodePath
## Záznam pokusů (značka `mode` a `layout_seed` do řádku `attempt`).
@export var recorder_path: NodePath
## Kam F4 vrátí hráče (stejný start jako ve scénáři).
@export var player_start: Vector3 = Vector3(8.0, 0.1, 12.0)
## Kolik zombií bloudí na hřišti. Změna v F1 platí od dalšího F4.
@export_range(1, 10, 1) var tune_zombie_count: int = 3
## Jak daleko od startu hráče nejméně zombie stojí (dosah zraku je 14 m), m.
@export_range(6.0, 25.0, 0.5) var tune_spawn_min_distance: float = 12.0

var zombies: Array[Node3D] = []
var layout_seed: int = 0
var attempt_index: int = 0
var outcome: Brain.Outcome = Brain.Outcome.RUNNING
var caught_total: int = 0
var killed_total: int = 0
## Nejhorší výsledek rvaček v pokusu (RUNNING = žádná).
var grapple_worst: Brain.Outcome = Brain.Outcome.RUNNING

var _arena: Node
var _recorder: Node
var _rng := RandomNumberGenerator.new()
var _tune_names: PackedStringArray = []
var _caught_label: Label
var _enabled: bool = false
var _layer: CanvasLayer
var _label: Label


func _ready() -> void:
	add_to_group("tunable")
	_rng.randomize()
	_arena = get_node_or_null(arena_path)
	_recorder = get_node_or_null(recorder_path)
	Events.player_grabbed.connect(_on_player_grabbed)
	Events.zombie_killed.connect(_on_zombie_killed)
	Events.grapple_ended.connect(_on_grapple_ended)
	_caught_label = TurnScenario.make_caught_label(self)
	# Dlaždice 1 × 1 m a sloupky po 6 m, ať jde rychlost vidět (pravidlo 74).
	var side := 2.0 * ArenaScript.HALF
	Floor.build(self, Vector3.ZERO, Vector2(side, side), ArenaScript.HALF, ArenaScript.WORLD_LAYER)
	_build_ui()
	restart(false)


func _unhandled_input(event: InputEvent) -> void:
	# Shift+F4 odpovídá i akci F4 (modifikátory navíc nevadí), proto se ptá jako první.
	if event.is_action_pressed("scenario_quick_restart"):
		restart(true)
	elif event.is_action_pressed("scenario_restart"):
		restart(false)
	elif event.is_action_pressed("debug_overlay"):
		_enabled = not _enabled
		_layer.visible = _enabled


## Ostatní zombie mají `tune_*` první (F1 ladí jen ji), ať se celé hřiště chová stejně.
func _physics_process(_delta: float) -> void:
	if zombies.size() < 2 or not is_instance_valid(zombies[0]):
		return
	var leader := zombies[0]
	for prop_name in _tune_names:
		var value: Variant = leader.get(prop_name)
		for i in range(1, zombies.size()):
			zombies[i].set(prop_name, value)


func _process(_delta: float) -> void:
	if _enabled:
		_label.text = summary_text()


## Nový pokus: předměty a hráči na start, zombie na náhodná místa. `same_layout` (Shift+F4) =
## stejné místa a natočení jako minule (stejný `layout_seed`).
func restart(same_layout: bool) -> void:
	if not same_layout or layout_seed == 0:
		layout_seed = _rng.randi_range(1, 2147483646)
	attempt_index += 1
	outcome = Brain.Outcome.RUNNING
	grapple_worst = Brain.Outcome.RUNNING
	_caught_label.visible = false
	for node in get_tree().get_nodes_in_group("item"):
		if node.has_method("reset"):
			node.call("reset")
	var offset := 0.0
	for node in get_tree().get_nodes_in_group("player"):
		if node.has_method("reset_to"):
			# Víc hráčů (co-op) vedle sebe, ať nestojí v sobě.
			node.call("reset_to", player_start + Vector3(offset, 0.0, 0.0))
			offset += 1.0
	_ensure_zombies()
	_layout()
	if _recorder != null and "attempt_tags" in _recorder:
		_recorder.set("attempt_tags", {"mode": "playground", "layout_seed": layout_seed})
	print("[hřiště %d] rozestavení %d, zombie %d" % [attempt_index, layout_seed, zombies.size()])
	Events.attempt_started.emit(attempt_index, false)


func summary_text() -> String:
	var alive := 0
	for z in zombies:
		if z.is_in_group("zombie"):
			alive += 1
	var status: String = "běží" if outcome == Brain.Outcome.RUNNING else Brain.Outcome.keys()[outcome]
	return "Hřiště, pokus %d: %s   rozestavení %d, zombie živé %d / %d\n" % [attempt_index, status,
		layout_seed, alive, zombies.size()] \
		+ "F4 nové rozestavení, Shift+F4 stejné znovu, F5 další zombie, F7 scénář proměny\n" \
		+ "chycen %d×, zabitých zombií %d" % [caught_total, killed_total]


# --- Zombie --------------------------------------------------------------------

## Doplní nebo ubere zombie na `tune_zombie_count`. Uzly se znovu nevytvářejí (zůstanou hodnoty z F1).
func _ensure_zombies() -> void:
	var count := maxi(tune_zombie_count, 1)
	while zombies.size() > count:
		var extra: Node3D = zombies.pop_back()
		remove_child(extra)
		extra.queue_free()
	while zombies.size() < count:
		var zombie := ZombieScene.instantiate() as Node3D
		var first := zombies.is_empty()
		# První se jmenuje jako zombie scénáře, ať platí preset F1 (`Zombie.tune_*`).
		zombie.name = "Zombie" if first else "Zombie%d" % (zombies.size() + 1)
		zombie.set("start_active", false)
		# Domov = střed arény s dosahem 20 m: bloudí po celé aréně jako zombie scénáře.
		zombie.set("fixed_wander_home", true)
		zombie.set("wander_home", Vector3.ZERO)
		add_child(zombie)
		if first:
			_tune_names.clear()
			for prop in zombie.get_property_list():
				var prop_name: String = prop["name"]
				if prop_name.begins_with("tune_"):
					_tune_names.append(prop_name)
		else:
			zombie.remove_from_group("tunable")
		zombies.append(zombie)


func _layout() -> void:
	var walls: Array = _arena.call("level_walls") if _arena != null else ArenaScript.WALLS
	var points := Spawn.pick_spawn_points(layout_seed, zombies.size(), player_start, tune_spawn_min_distance,
		MIN_SPACING, walls, ArenaScript.HALF, CLEARANCE)
	if points.size() < zombies.size():
		push_warning("Hřiště: místo jen pro %d z %d zombií (tune_spawn_min_distance %s m)" % [points.size(),
			zombies.size(), tune_spawn_min_distance])
	var yaw_rng := RandomNumberGenerator.new()
	yaw_rng.seed = layout_seed
	for i in zombies.size():
		var zombie := zombies[i]
		zombie.call("deactivate")
		if i >= points.size():
			continue
		var at := Vector3(points[i].x, SPAWN_Y, points[i].z)
		zombie.call("activate", at, Spawn.spawn_yaw(at, player_start, yaw_rng.randf_range(-1.0, 1.0)), 0.0)


# --- Pokus ---------------------------------------------------------------------

## Obrana 12.5: drží kterákoli zombie (i F5), pokus končí, hráč čeká na F4 / Shift+F4.
func _on_player_grabbed(player: Node3D, zombie: Node3D) -> void:
	if int(player.get("grab_mode")) == Player.GRAB_GRAPPLE:
		# Rvačka: výsledek přijde s `grapple_ended`.
		if outcome == Brain.Outcome.RUNNING:
			caught_total += 1
		return
	zombie.call("hold_grab")
	player.call("hold_grab")
	_caught_label.visible = true
	if outcome == Brain.Outcome.RUNNING:
		caught_total += 1
		_finish(Brain.Outcome.CAUGHT)


func _on_zombie_killed(_zombie: Node3D, _attacker: Node3D) -> void:
	killed_total += 1
	if outcome == Brain.Outcome.RUNNING and get_tree().get_nodes_in_group("zombie").is_empty():
		_finish(Brain.attempt_outcome(Brain.Outcome.KILLED, grapple_worst))


func _on_grapple_ended(_player: Node3D, _zombie: Node3D, result: int, _info: Dictionary) -> void:
	if outcome != Brain.Outcome.RUNNING:
		return
	grapple_worst = Brain.worse_grapple(grapple_worst, result as Brain.Outcome)
	if grapple_worst == Brain.Outcome.DEAD:
		_finish(Brain.Outcome.DEAD)


func _finish(result: Brain.Outcome) -> void:
	outcome = result
	print("[hřiště %d] %s" % [attempt_index, Brain.Outcome.keys()[result]])
	Events.attempt_finished.emit(attempt_index, result)


# --- F3 --------------------------------------------------------------------------

func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "PlaygroundLayer"
	add_child(_layer)
	_label = Label.new()
	_label.position = Vector2(16, 16)
	_label.add_theme_color_override("font_color", Color.WHITE)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 6)
	_layer.add_child(_label)
	_layer.visible = false
