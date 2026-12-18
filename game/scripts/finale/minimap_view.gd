class_name MinimapView
extends CanvasLayer
## Minimapa v rohu (start_a_finale.md D, pravidlo 18a): okolí hráče v okruhu `tune_minimap_radius`,
## ulice, obrysy budov, hráč se směrem, domov a ohlášená místa (uvnitř okruhu značka, mimo okraj).
## Sever je „nahoře na obrazovce“ (otáčí se s kamerou). Nikdy zombie, zóny, fronta, čas ani civilisté.
## Podklad se přepočítá jen při posunu o `tune_minimap_step_m` nebo natočení kamery, mezi tím se jen kreslí.

@export_range(30.0, 150.0, 5.0) var tune_minimap_radius: float = 60.0
@export_range(100.0, 320.0, 10.0) var tune_minimap_size_px: float = 180.0
@export_range(0.5, 10.0, 0.5) var tune_minimap_step_m: float = 2.0

## Uzel úrovně s vlastností `plan` (ulice, budovy, domov).
var level: Node

var _announced: Dictionary = {}
var _mask: Control
var _content: Control
var _player: Node3D
var _plan_ref: Dictionary = {}
var _street_boxes: Array[Rect2] = []
var _building_boxes: Array[Rect2] = []
var _last_pos: Vector2 = Vector2(INF, INF)
var _last_yaw: float = 0.0
var _heading: Vector2 = Vector2(0, -1)
## Přepočtený podklad v px minimapy.
var _streets: Array = []
var _buildings: Array[PackedVector2Array] = []
var _marks: Array = []
var _center_px: Vector2 = Vector2.ZERO


func _ready() -> void:
	add_to_group("tunable")
	layer = 10
	_mask = Control.new()
	_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mask.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_mask.draw.connect(_draw_mask)
	add_child(_mask)
	_content = Control.new()
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.draw.connect(_draw_content)
	_mask.add_child(_content)
	_layout()
	Events.place_announced.connect(func(kind: String, label: String, pos: Vector2) -> void:
		_announced[kind] = {"label": label, "pos": pos}
		_last_pos = Vector2(INF, INF))
	Events.attempt_started.connect(func(_i: int, _q: bool) -> void:
		_announced.clear()
		_last_pos = Vector2(INF, INF))
	Events.map_toggled.connect(func(open: bool) -> void: visible = not open)


func _layout() -> void:
	var s := Vector2(tune_minimap_size_px, tune_minimap_size_px)
	_mask.size = s
	_mask.position = Vector2(get_viewport().get_visible_rect().size.x - s.x - 16.0, 16.0)
	_content.size = s
	_mask.queue_redraw()


func _process(_delta: float) -> void:
	var plan: Dictionary = level.get("plan") if level != null else {}
	if plan.is_empty():
		_mask.visible = false
		return
	if _player == null or not is_instance_valid(_player):
		var players := get_tree().get_nodes_in_group("player")
		_player = players[0] as Node3D if not players.is_empty() else null
	var cam := get_viewport().get_camera_3d()
	if _player == null or cam == null:
		_mask.visible = false
		return
	_mask.visible = true
	if not is_same(plan, _plan_ref):
		_index_plan(plan)
	var pos := Vector2(_player.global_position.x, _player.global_position.z)
	var yaw := cam.global_rotation.y
	var heading := MinimapLogic.heading(float(_player.get("facing_yaw")), yaw)
	var moved := MinimapLogic.needs_redraw(_last_pos, _last_yaw, pos, yaw, tune_minimap_step_m, 0.05)
	if moved:
		_last_pos = pos
		_last_yaw = yaw
		_layout()
		_rebuild(plan, pos, yaw)
	if moved or heading.distance_to(_heading) > 0.05:
		_heading = heading
		_content.queue_redraw()


## Rámce ulic a budov se spočítají jednou za plán (rychlé vyřazení všeho mimo okruh).
func _index_plan(plan: Dictionary) -> void:
	_plan_ref = plan
	_street_boxes.clear()
	_building_boxes.clear()
	for s: Dictionary in plan.get("streets", []):
		_street_boxes.append(_bounds(s["pts"]))
	for b: Dictionary in plan.get("buildings", []):
		_building_boxes.append(_bounds(b["ring"]))
	_last_pos = Vector2(INF, INF)


static func _bounds(pts: PackedVector2Array) -> Rect2:
	if pts.is_empty():
		return Rect2()
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	return r


func _rebuild(plan: Dictionary, pos: Vector2, yaw: float) -> void:
	var size_px := tune_minimap_size_px
	var reach := Rect2(pos, Vector2.ZERO).grow(tune_minimap_radius * 1.5)
	_center_px = Vector2(size_px, size_px) * 0.5
	var px_per_m := size_px * 0.5 / tune_minimap_radius
	_streets.clear()
	var streets: Array = plan.get("streets", [])
	for i in streets.size():
		if not reach.intersects(_street_boxes[i]):
			continue
		var s: Dictionary = streets[i]
		var out := PackedVector2Array()
		for p: Vector2 in s["pts"]:
			out.append(MinimapLogic.to_minimap(p, pos, yaw, tune_minimap_radius, size_px))
		_streets.append({"pts": out, "w": maxf(1.5, float(s["w"]) * px_per_m)})
	_buildings.clear()
	var buildings: Array = plan.get("buildings", [])
	for i in buildings.size():
		if not reach.intersects(_building_boxes[i]):
			continue
		var ring := PackedVector2Array()
		for p: Vector2 in buildings[i]["ring"]:
			ring.append(MinimapLogic.to_minimap(p, pos, yaw, tune_minimap_radius, size_px))
		if ring.size() >= 3:
			_buildings.append(ring)
	_marks.clear()
	for m: Dictionary in MapLogic.markers(plan.has("home"), plan.get("home", Vector2.ZERO), _announced):
		var inside := MinimapLogic.to_minimap(m["pos"], pos, yaw, tune_minimap_radius, size_px)
		var is_in := MinimapLogic.in_circle(inside, size_px)
		var at := inside if is_in else MinimapLogic.edge_point(m["pos"], pos, yaw, size_px, 8.0)
		_marks.append({"kind": String(m["kind"]), "at": at, "in": is_in})


func _draw_mask() -> void:
	var r := tune_minimap_size_px * 0.5
	_mask.draw_circle(Vector2(r, r), r, Color(0.9, 0.85, 0.7, 0.85))


func _draw_content() -> void:
	for s: Dictionary in _streets:
		if (s["pts"] as PackedVector2Array).size() >= 2:
			_content.draw_polyline(s["pts"], Color(0.62, 0.58, 0.5), float(s["w"]))
	for ring in _buildings:
		_content.draw_colored_polygon(ring, Color(0.45, 0.4, 0.35))
	for m: Dictionary in _marks:
		var at: Vector2 = m["at"]
		if m["kind"] == "domov":
			_content.draw_arc(at, 8.0 if m["in"] else 6.0, 0.0, TAU, 20, Color(0.75, 0.1, 0.1), 2.5)
		else:
			var c := Color(0.1, 0.1, 0.6)
			_content.draw_line(at + Vector2(-5, -5), at + Vector2(5, 5), c, 2.5)
			_content.draw_line(at + Vector2(-5, 5), at + Vector2(5, -5), c, 2.5)
	# Hráč: trojúhelník ve směru pohledu.
	var h := _heading
	var side := Vector2(-h.y, h.x)
	var c := _center_px
	_content.draw_colored_polygon(PackedVector2Array([c + h * 9.0, c - h * 6.0 + side * 5.5, c - h * 6.0 - side * 5.5]), Color(0.1, 0.45, 0.15))
	_content.draw_arc(c, tune_minimap_size_px * 0.5 - 1.0, 0.0, TAU, 48, Color(0.2, 0.17, 0.12), 2.0)
