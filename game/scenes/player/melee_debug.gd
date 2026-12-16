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
## Kolo 2B (pravidlo 72): kruh strachu `tune_fear_radius` kolem hráče.
var _fear_ring: MeshInstance3D
var _fear_radius: float = -1.0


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
	var ring_material := StandardMaterial3D.new()
	ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_material.albedo_color = Color(1.0, 0.4, 0.2, 0.35)
	_fear_ring = MeshInstance3D.new()
	_fear_ring.mesh = TorusMesh.new()
	_fear_ring.material_override = ring_material
	_fear_ring.top_level = true
	_fear_ring.visible = false
	add_child(_fear_ring)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_overlay"):
		_enabled = not _enabled
		_instance.visible = false
		_fear_ring.visible = false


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
	_update_fear_ring(melee)


## Kruh strachu (pravidlo 72) kolem hráče; přestaví se jen při změně `tune_fear_radius`.
func _update_fear_ring(melee: Node) -> void:
	var player := melee.get_parent() as Node3D
	if player == null:
		return
	var radius := float(melee.get("tune_fear_radius"))
	if not is_equal_approx(radius, _fear_radius):
		_fear_radius = radius
		var torus := _fear_ring.mesh as TorusMesh
		torus.outer_radius = radius
		torus.inner_radius = maxf(radius - 0.08, 0.01)
		torus.rings = 64
		torus.ring_segments = 4
	_fear_ring.global_position = player.global_position + Vector3(0.0, 0.04, 0.0)
	_fear_ring.visible = true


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
