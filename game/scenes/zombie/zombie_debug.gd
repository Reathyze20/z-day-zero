extends Node3D
## Ladicí zobrazení zombie (F3, jen v debug buildu): text stavu nad hlavou, kužel vidění,
## čára a koule na `last_known`, prstenec posledního slyšeného hluku a časovač.
## Všechny děti mají `top_level`, takže se řídí světovými souřadnicemi.

const Brain := preload("res://scripts/zombie/zombie_brain.gd")
const ZombieScript := preload("res://scenes/zombie/zombie.gd")

const NOISE_RING_SHOW_TIME: float = 4.0
const CONE_SEGMENTS: int = 24

var _zombie: ZombieScript
var _enabled: bool = false
var _label: Label3D
var _cone: MeshInstance3D
var _cone_mesh: ImmediateMesh
var _cone_material: StandardMaterial3D
var _cone_key: Vector2 = Vector2(-1.0, -1.0)
var _line: MeshInstance3D
var _line_mesh: ImmediateMesh
var _line_material: StandardMaterial3D
var _sphere: MeshInstance3D
var _sphere_material: StandardMaterial3D
var _ring: MeshInstance3D
var _ring_material: StandardMaterial3D
var _ring_radius: float = -1.0


func _ready() -> void:
	_zombie = get_parent() as ZombieScript
	if not OS.is_debug_build() or _zombie == null:
		set_process(false)
		set_process_unhandled_input(false)
		return
	_build()
	_set_enabled(false)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_overlay"):
		_set_enabled(not _enabled)


func _set_enabled(value: bool) -> void:
	_enabled = value
	for child in get_children():
		(child as Node3D).visible = value


func _process(_delta: float) -> void:
	if not _enabled:
		return
	var color: Color = Brain.STATE_COLORS[_zombie.state]
	_label.global_position = _zombie.global_position + Vector3(0.0, 2.5, 0.0)
	_label.modulate = color
	_label.text = "%s  %.1f" % [Brain.State.keys()[_zombie.state], _zombie.debug_timer()]

	_update_cone(color)
	_update_last_known(color)
	_update_ring()


func _build() -> void:
	_label = Label3D.new()
	_label.top_level = true
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.pixel_size = 0.012
	_label.font_size = 48
	_label.outline_size = 12
	add_child(_label)

	_cone_mesh = ImmediateMesh.new()
	_cone_material = _unshaded(Color(1, 1, 1, 0.16))
	_cone = _mesh_node(_cone_mesh, _cone_material)

	_line_mesh = ImmediateMesh.new()
	_line_material = _unshaded(Color(1, 1, 1, 0.9))
	_line = _mesh_node(_line_mesh, _line_material)

	var sphere_mesh := SphereMesh.new()
	sphere_mesh.radius = 0.3
	sphere_mesh.height = 0.6
	_sphere_material = _unshaded(Color(1, 1, 1, 0.8))
	_sphere = _mesh_node(sphere_mesh, _sphere_material)

	_ring_material = _unshaded(Color(1.0, 0.55, 0.1, 0.8))
	_ring = _mesh_node(TorusMesh.new(), _ring_material)


func _mesh_node(mesh: Mesh, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.top_level = true
	mi.mesh = mesh
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


static func _unshaded(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = color
	return m


## Kužel vidění z aktuálních `tune_*` (plochý vějíř těsně nad zemí, natočený podle zombie).
func _update_cone(color: Color) -> void:
	_cone.global_position = _zombie.global_position + Vector3(0.0, 0.08, 0.0)
	_cone.rotation = Vector3(0.0, _zombie.facing_yaw, 0.0)
	_cone_material.albedo_color = Color(color.r, color.g, color.b, 0.16)
	var key := Vector2(_zombie.tune_sight_range, _zombie.tune_sight_half_angle)
	if key == _cone_key:
		return
	_cone_key = key
	var half := deg_to_rad(key.y)
	_cone_mesh.clear_surfaces()
	_cone_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in CONE_SEGMENTS:
		var a0 := -half + 2.0 * half * float(i) / CONE_SEGMENTS
		var a1 := -half + 2.0 * half * float(i + 1) / CONE_SEGMENTS
		_cone_mesh.surface_add_vertex(Vector3.ZERO)
		_cone_mesh.surface_add_vertex(Vector3(-sin(a0), 0.0, -cos(a0)) * key.x)
		_cone_mesh.surface_add_vertex(Vector3(-sin(a1), 0.0, -cos(a1)) * key.x)
	_cone_mesh.surface_end()


func _update_last_known(color: Color) -> void:
	var has_point := _zombie.has_last_known
	_line.visible = has_point
	_sphere.visible = has_point
	if not has_point:
		return
	var from := _zombie.global_position + Vector3(0.0, 1.0, 0.0)
	var to := _zombie.last_known + Vector3(0.0, 0.3, 0.0)
	_line.global_transform = Transform3D.IDENTITY
	_line_material.albedo_color = color
	_line_mesh.clear_surfaces()
	_line_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	_line_mesh.surface_add_vertex(from)
	_line_mesh.surface_add_vertex(to)
	_line_mesh.surface_end()
	_sphere.global_position = to
	_sphere_material.albedo_color = Color(color.r, color.g, color.b, 0.8)


func _update_ring() -> void:
	var age := _zombie.last_noise_age
	_ring.visible = age < NOISE_RING_SHOW_TIME and _zombie.last_noise_radius > 0.0
	if not _ring.visible:
		return
	var radius := _zombie.last_noise_radius
	if not is_equal_approx(radius, _ring_radius):
		_ring_radius = radius
		var torus := _ring.mesh as TorusMesh
		torus.outer_radius = radius
		torus.inner_radius = maxf(radius - 0.12, 0.01)
		torus.rings = 48
		torus.ring_segments = 4
	_ring.global_position = _zombie.last_noise_pos + Vector3(0.0, 0.06, 0.0)
	_ring_material.albedo_color.a = 0.8 * (1.0 - age / NOISE_RING_SHOW_TIME)
