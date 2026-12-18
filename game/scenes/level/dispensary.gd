extends Node3D
## Výdejna civilní obrany (0.0.10, docs/design/start_a_finale.md, pravidla 20–24). Zónu a budovu vybere
## `FinaleLogic.choose_dispensary` z předpovědi šíření (stejný seed jako živý běh), místo se zapíše do
## rozhlasu a mapy (`SpreadDirector.set_place`). Pulty (`vydej_co`, greybox před dveřmi) vzniknou až po
## hlášení `vydej` a zmizí po pádu zóny výdejny, jakmile je nikdo nevidí. Zombie tu v době okna nevznikají.

const Fl := preload("res://scripts/finale/finale_logic.gd")
const Rules := preload("res://scripts/loot/loot_rules.gd")
const Model := preload("res://scripts/spread/spread_model.gd")

## Délka předpovědi, min (musí pokrýt `tune_opportunity_close_target_s` s rezervou).
const PREDICT_MIN: float = 25.0
const COUNTER_GAP: float = 1.8
const COUNTER_OUT: float = 1.0
const KIND: StringName = &"vydej_co"

@export var level_path: NodePath
@export var director_path: NodePath
## Cílový čas pádu zóny výdejny (s na ose); později = delší a bezpečnější výprava (pravidlo 20).
@export_range(360.0, 780.0, 10.0) var tune_opportunity_close_target_s: float = 570.0
## Nejvýš tak daleko po trase od domova může být výdejna, m (pravidlo 20).
@export_range(150.0, 350.0, 10.0) var tune_opportunity_max_dist: float = 250.0

## Vybraná budova (id z plánu), její zóna a údaje o ní; `building` < 0 = výdejna není.
var building: int = -1
var zone: StringName = &""
var announced: bool = false
var close_pending: bool = false
var closed: bool = false
var _info: Dictionary = {}
var _level: Node = null
var _director: Node = null
var _key: Array = []
var _counters: Array[LootContainer] = []
var _rubble: MeshInstance3D = null


func _ready() -> void:
	add_to_group("tunable")
	_level = get_node_or_null(level_path)
	_director = get_node_or_null(director_path)
	Events.zone_state_changed.connect(_on_zone_state)
	Events.place_announced.connect(_on_place_announced)
	Events.attempt_started.connect(_on_attempt_started)


func _physics_process(_delta: float) -> void:
	if _director == null or _level == null or not bool(_level.call("is_built")):
		return
	var key: Array = [int(_director.get("seed_value")), _director.get("start_zone"), (_level.get("plan") as Dictionary).get("center")]
	if key != _key and _director.get("start_zone") != &"":
		_key = key
		_select()
	if close_pending and not closed:
		_try_close()


## Pravidlo 20: výběr z předpovědi, zápis místa pro rozhlas a mapu.
func _select() -> void:
	_reset_window()
	building = -1
	zone = &""
	_info = {}
	var graph: Dictionary = _director.get("graph")
	if graph.is_empty() or _director.get("model").is_empty():
		return
	var run: Dictionary = SpreadSim.run(graph, int(_director.get("seed_value")), _director.get("start_zone"),
		_director.call("params"), PREDICT_MIN, (_director.get("model") as Dictionary)["source"], _director.get("home_zone"))
	var times: Dictionary = Fl.fall_times(run["events"], Model.ZoneState.FALLEN)
	var cands: Array = _level.call("dispensary_candidates")
	var pick: Dictionary = Fl.choose_dispensary(times, cands, _director.get("start_zone"), _director.get("home_zone"),
		tune_opportunity_close_target_s, tune_opportunity_max_dist)
	if pick.is_empty():
		push_warning("Výdejna: pro seed %s se nenašla zóna ani budova" % String(_level.get("code")))
		return
	if bool(pick["fallback"]):
		push_warning("Výdejna: v zóně %s není budova do %.0f m, vzata nejbližší jinde" % [pick["zone"], tune_opportunity_max_dist])
	building = int(pick["id"])
	zone = pick["zone"]
	for c: Dictionary in cands:
		if int(c["id"]) == building:
			_info = c
	var label: String = Fl.place_label(String(_info.get("name", "")), String(_info.get("street", "")))
	var at: Vector2 = _info["pos"]
	_director.call("set_place", "vydejna", label, at)
	print("[výdejna] %s, zóna %s (pád %.0f s), budova %d" % [label, zone, float(times.get(zone, -1.0)), building])


## Pravidlo 21: okno se otevře hlášením `vydej`, pokud zóna ještě nepadla.
func _on_place_announced(kind: String, _label: String, _pos: Vector2) -> void:
	if kind != "vydejna" or building < 0 or announced:
		return
	announced = true
	var state: int = int(((_director.get("model") as Dictionary)["state"] as Dictionary).get(zone, 0))
	if Fl.dispensary_open(true, state, Model.ZoneState.FALLEN):
		_open_window()


## Pravidlo 21: pád zóny výdejny zavírá okno a rozhlas to oznámí; pulty zmizí až neviděné (pravidlo 24).
func _on_zone_state(zone_id: StringName, state: int) -> void:
	if building < 0 or zone_id != zone or state != Model.ZoneState.FALLEN or not announced or closed or close_pending:
		return
	if _counters.is_empty():
		return
	close_pending = true
	_director.call("announce", "vydej_konec")


func _open_window() -> void:
	(_director.get("blocked_spawn_buildings") as Dictionary)[building] = true
	var door: Vector2 = _info["pos"]
	var out: Vector2 = (door - (_info["center"] as Vector2)).normalized()
	var side: Vector2 = out.orthogonal()
	var count: int = Rules.fixed_counter_count(KIND)
	for i in count:
		var c := LootContainer.new()
		c.setup("vydej_%d_%d" % [building, i], KIND, 0, null)
		c.fixed_items = Rules.fixed_contents(KIND, i)
		var p: Vector2 = door + out * COUNTER_OUT + side * (float(i) - float(count - 1) * 0.5) * COUNTER_GAP
		c.position = Vector3(p.x, 0.0, p.y)
		c.rotation.y = atan2(out.x, out.y)
		add_child(c)
		_counters.append(c)


## Pravidlo 24: hráč není v budově a pulty nejsou v záběru.
func _try_close() -> void:
	var rect: Rect2 = _info["rect"]
	var inside: bool = false
	for node in get_tree().get_nodes_in_group("player"):
		var pl := node as Node3D
		if pl != null and rect.has_point(Vector2(pl.global_position.x, pl.global_position.z)):
			inside = true
	var cam := get_viewport().get_camera_3d()
	var in_view: bool = false
	for c in _counters:
		if cam == null or cam.is_position_in_frustum(c.global_position + Vector3(0.0, 0.5, 0.0)):
			in_view = true
	if not Fl.can_close(inside, in_view):
		return
	_clear_counters()
	_show_broken_door()
	closed = true
	close_pending = false
	(_director.get("blocked_spawn_buildings") as Dictionary).erase(building)


func _show_broken_door() -> void:
	var door: Vector2 = _info["pos"]
	_rubble = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.1, 0.12, 0.9)
	_rubble.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.25, 0.15, 0.12)
	_rubble.material_override = material
	_rubble.position = Vector3(door.x, 0.06, door.y)
	add_child(_rubble)


func _clear_counters() -> void:
	for c in _counters:
		if is_instance_valid(c):
			remove_child(c)
			c.queue_free()
	_counters.clear()


func _reset_window() -> void:
	_clear_counters()
	if _rubble != null:
		_rubble.queue_free()
		_rubble = null
	if _director != null and building >= 0:
		(_director.get("blocked_spawn_buildings") as Dictionary).erase(building)
	announced = false
	close_pending = false
	closed = false


func _on_attempt_started(_index: int, _quick: bool) -> void:
	_reset_window()
