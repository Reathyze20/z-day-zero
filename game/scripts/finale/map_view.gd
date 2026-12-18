class_name MapView
extends CanvasLayer
## Papírová mapa (0.0.10, start_a_finale.md D). Greybox: ulice a obrysy budov z plánu úrovně,
## zakroužkovaný domov, ručně psané značky míst až po hlášení, poloha a směr hráče, názvy ulic
## (pravidlo 18, změna režiséra 2026-12-18). Nikdy zóny, zombie, fronta, čas ani civilisté.

@export_range(10.0, 120.0, 5.0) var tune_map_margin: float = 60.0

## Uzel úrovně s vlastností `plan` (výřez, ulice, budovy, domov).
var level: Node
var _announced: Dictionary = {}
var _canvas: Control
var _open: bool = false
var _player: Node3D


func _ready() -> void:
	add_to_group("tunable")
	layer = 20
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.visible = false
	_canvas.draw.connect(_draw_map)
	add_child(_canvas)
	Events.place_announced.connect(func(kind: String, label: String, pos: Vector2) -> void:
		_announced[kind] = {"label": label, "pos": pos})
	Events.player_grabbed.connect(func(_p: Node3D, _z: Node3D) -> void: _set_open(false))
	Events.attempt_started.connect(func(_i: int, _q: bool) -> void:
		_announced.clear()
		_set_open(false))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("map"):
		_set_open(not _open)
		get_viewport().set_input_as_handled()


func is_open() -> bool:
	return _open


func _set_open(open: bool) -> void:
	if open == _open:
		return
	_open = open
	_canvas.visible = open
	if open:
		_canvas.queue_redraw()
	Events.map_toggled.emit(open)


func _draw_map() -> void:
	var plan: Dictionary = level.get("plan") if level != null else {}
	if plan.is_empty():
		return
	var area := _canvas.size
	_canvas.draw_rect(Rect2(Vector2.ZERO, area), Color(0.0, 0.0, 0.0, 0.45))
	var slice: Rect2 = plan["slice"]
	var f := MapLogic.fit(slice, area, tune_map_margin)
	var tl := MapLogic.to_screen(slice.position, f)
	_canvas.draw_rect(Rect2(tl, slice.size * float(f["scale"])), Color(0.9, 0.85, 0.7))
	for s: Dictionary in plan.get("streets", []):
		var pts: PackedVector2Array = s["pts"]
		var out := PackedVector2Array()
		for p in pts:
			out.append(MapLogic.to_screen(p, f))
		if out.size() >= 2:
			_canvas.draw_polyline(out, Color(0.62, 0.58, 0.5), maxf(2.0, float(s["w"]) * float(f["scale"])))
	for b: Dictionary in plan.get("buildings", []):
		var ring := PackedVector2Array()
		for p: Vector2 in b["ring"]:
			ring.append(MapLogic.to_screen(p, f))
		if ring.size() >= 3:
			_canvas.draw_colored_polygon(ring, Color(0.45, 0.4, 0.35))
	var font := ThemeDB.fallback_font
	for l: Dictionary in MapLogic.street_labels(plan.get("streets", [])):
		var at := MapLogic.to_screen(l["pos"], f)
		_canvas.draw_set_transform(at, float(l["angle"]), Vector2.ONE)
		_canvas.draw_string(font, Vector2(-40, -6), String(l["name"]), HORIZONTAL_ALIGNMENT_CENTER, 80, 16, Color(0.3, 0.27, 0.22))
		_canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for m: Dictionary in MapLogic.markers(plan.has("home"), plan.get("home", Vector2.ZERO), _announced):
		var at := MapLogic.to_screen(m["pos"], f)
		if m["kind"] == "domov":
			_canvas.draw_arc(at, 22.0, 0.0, TAU, 32, Color(0.75, 0.1, 0.1), 3.0)
		else:
			_canvas.draw_line(at + Vector2(-10, -10), at + Vector2(10, 10), Color(0.1, 0.1, 0.6), 3.0)
			_canvas.draw_line(at + Vector2(-10, 10), at + Vector2(10, -10), Color(0.1, 0.1, 0.6), 3.0)
		_canvas.draw_string(font, at + Vector2(26, 6), String(m["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.1, 0.1, 0.4))
	_draw_player(f)


## Poloha a směr hráče (trojúhelník ve směru pohledu, sever nahoře jako zbytek mapy).
func _draw_player(f: Dictionary) -> void:
	if _player == null or not is_instance_valid(_player):
		var players := get_tree().get_nodes_in_group("player")
		_player = players[0] as Node3D if not players.is_empty() else null
	if _player == null:
		return
	var at := MapLogic.to_screen(Vector2(_player.global_position.x, _player.global_position.z), f)
	var h := MapLogic.heading_world(float(_player.get("facing_yaw")))
	var side := Vector2(-h.y, h.x)
	_canvas.draw_colored_polygon(PackedVector2Array([at + h * 18.0, at - h * 12.0 + side * 11.0, at - h * 12.0 - side * 11.0]), Color(0.1, 0.45, 0.15))
