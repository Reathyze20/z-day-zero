extends CanvasLayer
## Konečná obrazovka běhu (0.0.10, start_a_finale.md pravidlo 32): Evakuován, Kousnut, Zůstal ve městě.
## Sama si během pokusu zapisuje dobu běhu (bez pauzy), návštěvu výdejny a to, zda hráč přečkal frontu
## doma. Souhrn pošle do záznamu pokusu (`Events.run_summary`), volbu dalšího běhu hlásí úrovni signálem.

const Fl := preload("res://scripts/finale/finale_logic.gd")
const SafeAreas := preload("res://scripts/level/safe_areas.gd")

## Návštěva výdejny = hráč byl tak blízko dveří, kde stojí pulty (m).
const DISPENSARY_RADIUS: float = 4.0
## Obrazovka přijde s krátkým zpožděním, ať je vidět, jak běh skončil (s).
const SHOW_DELAY: float = 1.5

## Hráč chce další běh: `same_seed` = stejný výřez znovu, jinak nový náhodný seed.
signal replay_requested(same_seed: bool)

## Seed běhu (nastaví úroveň před začátkem pokusu).
var seed_code: String = ""
var run_s: float = 0.0
var visited_dispensary: bool = false
var front_at_home: bool = false
var _door: Vector2 = Vector2.INF
var _running: bool = false
var _panel: PanelContainer
var _title: Label
var _lines: Label
var _again: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 31
	_build_ui()
	Events.attempt_started.connect(_on_attempt_started)
	Events.attempt_finished.connect(_on_attempt_finished)
	Events.place_announced.connect(_on_place_announced)
	Events.front_done.connect(_on_front_done)


func _process(delta: float) -> void:
	if not _running or get_tree().paused:
		return
	run_s += delta
	if _door == Vector2.INF or visited_dispensary:
		return
	for node in Actors.players(get_tree()):
		var pl := node as Node3D
		if pl != null and Vector2(pl.global_position.x, pl.global_position.z).distance_to(_door) <= DISPENSARY_RADIUS:
			visited_dispensary = true


func _on_attempt_started(_index: int, _quick: bool) -> void:
	run_s = 0.0
	visited_dispensary = false
	front_at_home = false
	_door = Vector2.INF
	_running = true
	if _panel.visible:
		_close()


func _on_place_announced(kind: String, _label: String, pos: Vector2) -> void:
	if kind == "vydejna":
		_door = pos


## Fronta se rozplynula: přečkal ji hráč doma (obdélník `safe_home`)?
func _on_front_done() -> void:
	var rects: Array = []
	for n in get_tree().get_nodes_in_group(SafeAreas.HOME_GROUP):
		rects.append(n.get_meta("rect", Rect2()))
	for node in Actors.players(get_tree()):
		var pl := node as Node3D
		if pl != null and SafeAreas.point_in(rects, [], Vector2(pl.global_position.x, pl.global_position.z)):
			front_at_home = true


func _on_attempt_finished(_index: int, outcome: int) -> void:
	var title: String = Fl.outcome_title(outcome)
	if title == "" or not _running:
		return
	_running = false
	Events.run_summary.emit({"city_seed": seed_code, "run_s": snappedf(run_s, 0.1),
		"dispensary": visited_dispensary, "front_home": front_at_home})
	_title.text = title
	_lines.text = "\n".join(Fl.end_summary(seed_code, run_s, visited_dispensary, front_at_home))
	get_tree().create_timer(SHOW_DELAY).timeout.connect(_show)


func _show() -> void:
	if _running:
		return
	_panel.visible = true
	get_tree().paused = true
	_again.grab_focus()


func _close() -> void:
	_panel.visible = false
	get_tree().paused = false


func _choose(same_seed: bool) -> void:
	_close()
	replay_requested.emit(same_seed)


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panel.custom_minimum_size = Vector2(380, 0)
	_panel.visible = false
	add_child(_panel)
	var box := VBoxContainer.new()
	_panel.add_child(box)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 30)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_title)
	_lines = Label.new()
	box.add_child(_lines)
	var next := Button.new()
	next.text = "Další seed"
	next.pressed.connect(_choose.bind(false))
	box.add_child(next)
	_again = Button.new()
	_again.text = "Znovu stejný seed"
	_again.pressed.connect(_choose.bind(true))
	box.add_child(_again)
