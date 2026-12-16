extends Node3D
## Ladicí zobrazení úderu (F3, jen v debug buildu, pravidlo 33 obrany): po každém úderu
## krátce ukáže kužel a dosah (zeleně zásah, šedě naprázdno). Kreslí ve světových souřadnicích.

const SHOW_TIME: float = 0.4
const SEGMENTS: int = 16

var _enabled: bool = false
var _mesh: ImmediateMesh
var _instance: MeshInstance3D
var _material: StandardMaterial3D
var _shown_id: int = -1
var _age: float = INF


func _ready() -> void:
	top_level = true
	_mesh = ImmediateMesh.new()
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.vertex_color_use_as_albedo = true
	_instance = MeshInstance3D.new()
	_instance.mesh = _mesh
	_instance.material_override = _material
	_instance.top_level = true
	add_child(_instance)
	_instance.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_overlay"):
		_enabled = not _enabled
		_instance.visible = false


func _process(delta: float) -> void:
	if not _enabled:
		return
	var melee := get_parent()
	var swing: Dictionary = melee.get("last_swing")
	# BUG-19: porovnává se pořadové číslo úderu, ne obsah (stejný úder má stejný slovník).
	if not swing.is_empty() and int(swing["id"]) != _shown_id:
		_shown_id = int(swing["id"])
		_age = 0.0
		_draw(swing)
	_age += delta
	_instance.visible = _age < SHOW_TIME


func _draw(swing: Dictionary) -> void:
	var origin: Vector3 = swing["origin"] + Vector3(0.0, 0.05, 0.0)
	var yaw: float = swing["yaw"]
	var reach: float = swing["reach"]
	var half := deg_to_rad(float(swing["arc"])) * 0.5
	var color := Color(0.2, 1.0, 0.3, 0.35) if swing["hit"] else Color(0.8, 0.8, 0.8, 0.25)
	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SEGMENTS:
		var a0 := yaw - half + 2.0 * half * float(i) / SEGMENTS
		var a1 := yaw - half + 2.0 * half * float(i + 1) / SEGMENTS
		_mesh.surface_set_color(color)
		_mesh.surface_add_vertex(origin)
		_mesh.surface_set_color(color)
		_mesh.surface_add_vertex(origin + Vector3(-sin(a0), 0.0, -cos(a0)) * reach)
		_mesh.surface_set_color(color)
		_mesh.surface_add_vertex(origin + Vector3(-sin(a1), 0.0, -cos(a1)) * reach)
	_mesh.surface_end()
