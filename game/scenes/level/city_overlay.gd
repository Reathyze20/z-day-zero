class_name CityOverlay
extends Node3D
## Ladicí vrstva města na F3 (docs/design/mesto.md pravidlo 39): hranice a id zón, POI, trasa
## start → domov (a varianta) a buňky těsné/otevřené barevně přes terén. Staví se až při prvním
## zapnutí (otevřenost stojí asi sekundu), po nové stavbě výřezu se zahodí. Jen v debug buildu.

const SeedReport := preload("res://scripts/city/seed_report.gd")
const CityMetrics := preload("res://scripts/city/city_metrics.gd")

## Výška vrstvy nad terénem, m.
const LIFT: float = 0.06
## Buňka vrstvy otevřenosti, m (jako v náhledu seedu).
const CELL: float = SeedReport.OVERLAY_CELL
const ZONE_COLOR := Color(0.2, 0.45, 1.0)
const POI_COLOR := Color(1.0, 0.85, 0.1)
const ROUTE_COLORS: Array[Color] = [Color(0.12, 0.37, 0.82), Color(0.6, 0.25, 0.75)]
const TIGHT_COLOR := Color(0.85, 0.33, 0.31, 0.45)
const OPEN_COLOR := Color(0.5, 0.75, 0.5, 0.35)

var enabled: bool = false
var _plan: Dictionary = {}
var _ctx: Dictionary = {}
var _open_radius: float = 5.0
var _built: bool = false


func _ready() -> void:
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_overlay") and OS.is_debug_build():
		set_enabled(not enabled)


## Nový výřez: stará vrstva se zahodí, nová se postaví při zapnutí (nebo hned, když je zapnutá).
func set_plan(plan: Dictionary, ctx: Dictionary, open_radius: float) -> void:
	_plan = plan
	_ctx = ctx
	_open_radius = open_radius
	_clear()
	if enabled:
		_build()


func set_enabled(on: bool) -> void:
	enabled = on
	if on and not _built and not _plan.is_empty():
		_build()
	visible = on


func _clear() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_built = false


func _build() -> void:
	_built = true
	var lines := ImmediateMesh.new()
	lines.surface_begin(Mesh.PRIMITIVE_LINES, _material(true))
	for z: Dictionary in _plan["zones"]:
		var poly: Array = z["polygon"]
		var sum := Vector2.ZERO
		for i in poly.size():
			var a := Vector2(float(poly[i][0]), float(poly[i][1]))
			var b := Vector2(float(poly[(i + 1) % poly.size()][0]), float(poly[(i + 1) % poly.size()][1]))
			_line(lines, a, b, ZONE_COLOR)
			sum += a
		_label(String(z["id"]), sum / poly.size())
	var k := 0
	for route: PackedVector2Array in _plan.get("routes", []):
		for i in range(1, route.size()):
			_line(lines, route[i - 1], route[i], ROUTE_COLORS[mini(k, ROUTE_COLORS.size() - 1)], 0.1)
		k += 1
	for poi: Dictionary in _plan["pois"]:
		var p: Vector2 = poi["pos"]
		_line(lines, p + Vector2(-0.6, -0.6), p + Vector2(0.6, 0.6), POI_COLOR)
		_line(lines, p + Vector2(-0.6, 0.6), p + Vector2(0.6, -0.6), POI_COLOR)
	lines.surface_end()
	var line_node := MeshInstance3D.new()
	line_node.name = "Lines"
	line_node.mesh = lines
	line_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(line_node)
	if _plan.has("home"):
		_label("domov", _plan["home"])
	_build_cells()


## Buňky těsné a otevřené (střední se nekreslí, ať vrstva nezakryje celé město).
func _build_cells() -> void:
	var grid: Dictionary = _ctx["grid"]
	if not _ctx.has("classes"):
		_ctx["classes"] = SeedReport.openness(grid, SeedReport.distance_field(grid), CityMetrics.PASS_1, _open_radius)
	var factor := roundi(CELL / float(grid["cell"]))
	var rows := SeedReport.downsample(_ctx["classes"], grid["w"], grid["h"], factor)
	var cells: Array[Vector3] = []
	for y in rows.size():
		var row: Array = rows[y]
		for x in row.size():
			if row[x] == SeedReport.OPEN_TIGHT or row[x] == SeedReport.OPEN_WIDE:
				cells.append(Vector3(x, y, row[x]))
	var quad := PlaneMesh.new()
	quad.size = Vector2(CELL, CELL)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = cells.size()
	var origin: Vector2 = grid["origin"]
	for i in cells.size():
		var c := cells[i]
		var pos := origin + Vector2((c.x + 0.5) * CELL, (c.y + 0.5) * CELL)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(pos.x, LIFT, pos.y)))
		mm.set_instance_color(i, TIGHT_COLOR if int(c.z) == SeedReport.OPEN_TIGHT else OPEN_COLOR)
	var node := MultiMeshInstance3D.new()
	node.name = "Cells"
	node.multimesh = mm
	node.material_override = _material(false)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _line(mesh: ImmediateMesh, a: Vector2, b: Vector2, color: Color, lift: float = 0.0) -> void:
	mesh.surface_set_color(color)
	mesh.surface_add_vertex(Vector3(a.x, LIFT + 0.02 + lift, a.y))
	mesh.surface_add_vertex(Vector3(b.x, LIFT + 0.02 + lift, b.y))


func _label(text: String, at: Vector2) -> void:
	var label := Label3D.new()
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 48
	label.outline_size = 8
	label.pixel_size = 0.02
	label.position = Vector3(at.x, 2.0, at.y)
	add_child(label)


func _material(on_top: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = on_top
	return mat
