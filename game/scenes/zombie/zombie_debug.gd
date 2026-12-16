extends Node3D
## Ladicí zobrazení zombie (F3, jen v debug buildu): text stavu nad hlavou, kužel vidění,
## čára a koule na `last_known`, prstenec posledního slyšeného hluku a časovač.
## Procházení (0.0.3b): podstav, statistika, čára k cílovému POI a značky POI.
## Krmení (0.0.3c): kružnice `tune_feed_disturb_distance`, zmenšený kužel a prstence zmenšeného
## sluchu (kam doletí chůze a sprint hráče).
## Všechny děti mají `top_level`, takže se řídí světovými souřadnicemi.

const Brain := preload("res://scripts/zombie/zombie_brain.gd")
const ZombieScript := preload("res://scenes/zombie/zombie.gd")
const Footsteps := preload("res://scripts/player/footsteps.gd")
const Stamina := preload("res://scripts/player/stamina.gd")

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
# Procházení (0.0.3b): čára k cílovému POI a značky POI podle věku v paměti.
var _wander_line: MeshInstance3D
var _wander_line_mesh: ImmediateMesh
var _poi_mesh: CylinderMesh
var _poi_markers: Array[MeshInstance3D] = []
# Krmení: kružnice vyrušení a prstence sluchu (chůze, sprint).
var _feed_rings: Array[MeshInstance3D] = []
var _feed_radii: Array[float] = [-1.0, -1.0, -1.0]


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
	var head := "%s  %.1f" % [Brain.State.keys()[_zombie.state], _zombie.debug_timer()]
	if _zombie.scripted:
		head = "SKRIPT"
	elif _zombie.state == Brain.State.WANDER:
		head = "WANDER/%s" % _zombie.wander_sub_name()
	var st: Dictionary = _zombie.wander_stats()
	_label.text = "%s\nzasek %d  sekt %d/9  stání max %.1f s (%.0f %%)\ntempo %.2f-%.2f" % [
		head, st["stuck"], st["sectors"], st["longest_stand"], float(st["stand_fraction"]) * 100.0,
		st["speed_min"], st["speed_max"]]
	_label.text = "%s\n%s" % [_health_line(), _label.text]

	_update_cone(color)
	_update_last_known(color)
	_update_ring()
	_update_wander()
	_update_feeding()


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

	_wander_line_mesh = ImmediateMesh.new()
	_wander_line = _mesh_node(_wander_line_mesh, _unshaded(Color(0.2, 0.9, 1.0, 0.9)))
	for c: Color in [Color(0.95, 0.15, 0.6, 0.85), Color(0.95, 0.85, 0.2, 0.6), Color(0.9, 0.12, 0.1, 0.6)]:
		_feed_rings.append(_mesh_node(TorusMesh.new(), _unshaded(c)))
	_poi_mesh = CylinderMesh.new()
	_poi_mesh.top_radius = 0.25
	_poi_mesh.bottom_radius = 0.25
	_poi_mesh.height = 0.1
	_poi_mesh.radial_segments = 12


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
	_cone.rotation = Vector3(0.0, _zombie.view_yaw(), 0.0)
	_cone_material.albedo_color = Color(color.r, color.g, color.b, 0.16)
	var key := Vector2(_zombie.current_sight_range(), _zombie.tune_sight_half_angle)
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


## Procházení: azurová čára k cílovému POI, značky POI (čerstvě navštívený = tmavý,
## dávno / nikdy = světlý, zablokovaný po zaseknutí = červený).
func _update_wander() -> void:
	var goal: Variant = _zombie.debug_wander_target()
	_wander_line.visible = goal != null
	if goal != null:
		var to: Vector3 = goal
		_wander_line.global_transform = Transform3D.IDENTITY
		_wander_line_mesh.clear_surfaces()
		_wander_line_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
		_wander_line_mesh.surface_add_vertex(_zombie.global_position + Vector3(0.0, 0.15, 0.0))
		_wander_line_mesh.surface_add_vertex(to + Vector3(0.0, 0.15, 0.0))
		_wander_line_mesh.surface_end()
	var pois := _zombie.debug_pois()
	while _poi_markers.size() < pois.size():
		var marker := _mesh_node(_poi_mesh, _unshaded(Color.WHITE))
		_poi_markers.append(marker)
	for i in pois.size():
		var poi: Dictionary = pois[i]
		var marker := _poi_markers[i]
		marker.global_position = Vector3(poi["pos"]) + Vector3(0.0, 0.05, 0.0)
		var material := marker.material_override as StandardMaterial3D
		if bool(poi["blocked"]):
			material.albedo_color = Color(0.9, 0.15, 0.1, 0.9)
		else:
			var fresh := 1.0 - clampf(float(poi["age"]) / _zombie.tune_memory_decay, 0.0, 1.0)
			var v := lerpf(0.95, 0.15, fresh)
			material.albedo_color = Color(v, v, v, 0.9)



## Krmení: purpurová kružnice vyrušení blízkostí, žlutý a červený prstenec = odkud zombie
## ještě uslyší chůzi a sprint hráče (zmenšený sluch, bez zdi).
func _update_feeding() -> void:
	var feeding := _zombie.is_feeding()
	var radii: Array[float] = [
		_zombie.tune_feed_disturb_distance,
		Brain.feeding_hear_radius(Footsteps.radius(Stamina.Mode.WALK), _zombie.tune_hearing_factor,
			_zombie.tune_feed_hearing_factor),
		Brain.feeding_hear_radius(Footsteps.radius(Stamina.Mode.SPRINT), _zombie.tune_hearing_factor,
			_zombie.tune_feed_hearing_factor),
	]
	for i in _feed_rings.size():
		var ring := _feed_rings[i]
		ring.visible = feeding and radii[i] > 0.0
		if not ring.visible:
			continue
		if not is_equal_approx(radii[i], _feed_radii[i]):
			_feed_radii[i] = radii[i]
			var torus := ring.mesh as TorusMesh
			torus.outer_radius = radii[i]
			torus.inner_radius = maxf(radii[i] - 0.1, 0.01)
			torus.rings = 48
			torus.ring_segments = 4
		ring.global_position = _zombie.global_position + Vector3(0.0, 0.07 + 0.01 * i, 0.0)


## Obrana (0.0.3d, pravidlo 33): pruh zdraví a odpočet zapotácení / odolnosti.
func _health_line() -> String:
	if _zombie.dead:
		return "MRTVÁ"
	const BAR: int = 10
	var full := maxf(_zombie.tune_health, 1.0)
	var filled := clampi(roundi(_zombie.health / full * BAR), 0, BAR)
	var line := "[%s%s] %d HP" % ["#".repeat(filled), "-".repeat(BAR - filled), roundi(_zombie.health)]
	if _zombie.is_staggered():
		line += "  zapotácená %.1f s" % _zombie.stagger_time_left()
	elif _zombie.immunity_time_left() > 0.0:
		line += "  odolná %.1f s" % _zombie.immunity_time_left()
	# BUG-17: výpad před chycením s odpočtem (okno na úder).
	if _zombie.lunge_time_left() > 0.0:
		line += "  VÝPAD %.2f s" % _zombie.lunge_time_left()
	return line
