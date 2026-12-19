extends Node3D
## Ladicí zobrazení zombie (F3, jen v debug buildu): text stavu nad hlavou, kužel vidění,
## čára a koule na `last_known`, prstenec posledního slyšeného hluku a časovač.
## Procházení (0.0.3b): podstav, statistika, čára k cílovému POI a značky POI.
## Honička a hledání (0.0.3d, zombie_honicka pravidlo 27): stopa a předpověď, body hledání,
## naslouchání a kruh dohledávání.
## Periferní vidění (periferni_videni.md, pravidla 23, 24 a 30): světlejší vějíře periferie, oblouk
## dosahu na plížení, měřič zahlédnutí, ohlédnutí, „POZOR“ a čára ke zahlédnutému místu.
## Krmení (0.0.3c): kružnice `tune_feed_disturb_distance`, zmenšený kužel a prstence zmenšeného
## sluchu (kam doletí chůze a sprint hráče).
## Všechny děti mají `top_level`, takže se řídí světovými souřadnicemi.

const Brain := preload("res://scripts/zombie/zombie_brain.gd")
const ZombieScript := preload("res://scenes/zombie/zombie.gd")
const Melee := preload("res://scripts/player/melee_logic.gd")
## Názvy zón podle `Melee.Zone` (F3, kolo 2B).
const ZONE_NAMES: PackedStringArray = ["NOHY", "TRUP", "HLAVA"]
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
# Honička a hledání (0.0.3d).
const AIM_COLOR: Color = Color(0.7, 0.3, 1.0, 0.9)
const POINT_NEXT_COLOR: Color = Color(1.0, 0.55, 0.1, 0.9)
const POINT_DONE_COLOR: Color = Color(0.5, 0.5, 0.5, 0.8)
const POINT_TODO_COLOR: Color = Color(1.0, 0.85, 0.4, 0.8)
var _aim_line: MeshInstance3D
# Tělo a útěk: rychlost a požadovaná rychlost v CHASE.
const VELOCITY_COLOR: Color = Color(0.2, 0.95, 1.0)
const DESIRED_COLOR: Color = Color(1.0, 1.0, 1.0)
var _velocity_line: MeshInstance3D
## Cesta (pravidlo 93): splněné úseky šedě, zbývající zeleně, aktuální bod koulí, odškrtnuté rohy křížkem.
const PATH_COLOR: Color = Color(0.3, 1.0, 0.4, 0.95)
const PATH_HEIGHT: float = 0.1
const TICK_SIZE: float = 0.2
var _path_line: MeshInstance3D
var _path_mesh: ImmediateMesh
var _path_point: MeshInstance3D
var _velocity_mesh: ImmediateMesh
var _aim_line_mesh: ImmediateMesh
var _aim_sphere: MeshInstance3D
var _search_lines: MeshInstance3D
var _search_lines_mesh: ImmediateMesh
var _point_mesh: SphereMesh
var _point_markers: Array[MeshInstance3D] = []
var _point_labels: Array[Label3D] = []
var _linger_ring: MeshInstance3D
var _linger_radius: float = -1.0
# Periferní vidění.
const PERI_ALPHA: float = 0.07
const SNEAK_ARC_ALPHA: float = 0.5
const GLIMPSE_LINE_COLOR: Color = Color(1.0, 1.0, 0.3, 0.95)
var _peri: MeshInstance3D
var _peri_mesh: ImmediateMesh
var _peri_material: StandardMaterial3D
var _peri_arc: MeshInstance3D
var _peri_arc_mesh: ImmediateMesh
var _peri_arc_material: StandardMaterial3D
var _peri_key: Vector4 = Vector4(-1.0, -1.0, -1.0, -1.0)
var _glimpse_line: MeshInstance3D
var _glimpse_line_mesh: ImmediateMesh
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
	if _zombie.last_reason != Brain.Reason.NONE and not _zombie.scripted:
		# Důvod posledního přechodu (pravidlo 88).
		head += "  ← %s" % Brain.reason_name(_zombie.last_reason)
	if _zombie.irritation.level > 0:
		# Podráždění (zivy_svet 9): úroveň a čas do poklesu.
		head += "  podr %d (%.0f s)" % [_zombie.irritation.level, _zombie.irritation.timer]
	if _zombie.is_climbing():
		# Los pádu padl na začátku přelezení (pravidlo 85).
		head += "  přelézá: %s" % ("spadne" if _zombie.climb_will_fall() else "nespadne")
	var st: Dictionary = _zombie.wander_stats()
	_label.text = "%s\nzasek %d  sekt %d/9  stání max %.1f s (%.0f %%)\ntempo %.2f-%.2f" % [
		head, st["stuck"], st["sectors"], st["longest_stand"], float(st["stand_fraction"]) * 100.0,
		st["speed_min"], st["speed_max"]]
	_label.text = "%s\n%s" % [_health_line(), _label.text]
	var hunt := _zombie.debug_hunt()
	var hunt_line := _hunt_line(hunt)
	if hunt_line != "":
		_label.text = "%s\n%s" % [hunt_line, _label.text]
	var peri_line := _peripheral_line()
	if peri_line != "":
		_label.text = "%s\n%s" % [peri_line, _label.text]

	_update_cone(color)
	_update_peripheral(color)
	_update_last_known(color)
	_update_ring()
	_update_wander()
	_update_hunt(hunt)
	_update_velocity(hunt)
	_update_path(hunt)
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

	_velocity_mesh = ImmediateMesh.new()
	var vel_material := _unshaded(Color.WHITE)
	vel_material.vertex_color_use_as_albedo = true
	_velocity_line = _mesh_node(_velocity_mesh, vel_material)
	_path_mesh = ImmediateMesh.new()
	var path_material := _unshaded(Color.WHITE)
	path_material.vertex_color_use_as_albedo = true
	_path_line = _mesh_node(_path_mesh, path_material)
	var path_point_mesh := SphereMesh.new()
	path_point_mesh.radius = 0.15
	path_point_mesh.height = 0.3
	_path_point = _mesh_node(path_point_mesh, _unshaded(PATH_COLOR))
	_aim_line_mesh = ImmediateMesh.new()
	_aim_line = _mesh_node(_aim_line_mesh, _unshaded(AIM_COLOR))
	var aim_mesh := SphereMesh.new()
	aim_mesh.radius = 0.2
	aim_mesh.height = 0.4
	_aim_sphere = _mesh_node(aim_mesh, _unshaded(AIM_COLOR))
	_search_lines_mesh = ImmediateMesh.new()
	_search_lines = _mesh_node(_search_lines_mesh, _unshaded(POINT_TODO_COLOR))
	_point_mesh = SphereMesh.new()
	_point_mesh.radius = 0.22
	_point_mesh.height = 0.44
	_linger_ring = _mesh_node(TorusMesh.new(), _unshaded(Color(0.2, 0.9, 1.0, 0.35)))

	_peri_mesh = ImmediateMesh.new()
	_peri_material = _unshaded(Color(1, 1, 1, PERI_ALPHA))
	_peri = _mesh_node(_peri_mesh, _peri_material)
	_peri_arc_mesh = ImmediateMesh.new()
	_peri_arc_material = _unshaded(Color(1, 1, 1, SNEAK_ARC_ALPHA))
	_peri_arc = _mesh_node(_peri_arc_mesh, _peri_arc_material)
	_glimpse_line_mesh = ImmediateMesh.new()
	_glimpse_line = _mesh_node(_glimpse_line_mesh, _unshaded(GLIMPSE_LINE_COLOR))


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


## Periferie (pravidlo 23): dvě výseče od ±střed do ±`tune_peripheral_half_angle` s poloměrem
## `tune_peripheral_range` (alfa 0,07) a oblouk na `tune_peripheral_sneak_range`. Mesh se přestaví
## jen při změně `tune_*`. Čára ke zahlédnutému místu na 1 s (pravidlo 24).
func _update_peripheral(color: Color) -> void:
	var at := _zombie.global_position + Vector3(0.0, 0.07, 0.0)
	var rot := Vector3(0.0, _zombie.view_yaw(), 0.0)
	_peri.global_position = at
	_peri.rotation = rot
	_peri_arc.global_position = at
	_peri_arc.rotation = rot
	_peri_material.albedo_color = Color(color.r, color.g, color.b, PERI_ALPHA)
	_peri_arc_material.albedo_color = Color(color.r, color.g, color.b, SNEAK_ARC_ALPHA)
	var peri_range := _zombie.tune_peripheral_range
	var sneak := minf(_zombie.tune_peripheral_sneak_range, peri_range)
	var key := Vector4(_zombie.tune_sight_half_angle, _zombie.tune_peripheral_half_angle, peri_range, sneak)
	if key != _peri_key:
		_peri_key = key
		var center := deg_to_rad(key.x)
		var half := deg_to_rad(key.y)
		_peri_mesh.clear_surfaces()
		_peri_arc_mesh.clear_surfaces()
		if half > center and peri_range > 0.0:
			_peri_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			for side: float in [1.0, -1.0]:
				for i in CONE_SEGMENTS:
					var a0 := side * (center + (half - center) * float(i) / CONE_SEGMENTS)
					var a1 := side * (center + (half - center) * float(i + 1) / CONE_SEGMENTS)
					_peri_mesh.surface_add_vertex(Vector3.ZERO)
					_peri_mesh.surface_add_vertex(Vector3(-sin(a0), 0.0, -cos(a0)) * peri_range)
					_peri_mesh.surface_add_vertex(Vector3(-sin(a1), 0.0, -cos(a1)) * peri_range)
			_peri_mesh.surface_end()
			if sneak > 0.0:
				# Oblouk dosahu na plížení přes celé pásmo (obě strany i střed).
				_peri_arc_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
				var segments := CONE_SEGMENTS * 2
				for i in segments:
					var a0 := -half + 2.0 * half * float(i) / segments
					var a1 := -half + 2.0 * half * float(i + 1) / segments
					_peri_arc_mesh.surface_add_vertex(Vector3(-sin(a0), 0.0, -cos(a0)) * sneak)
					_peri_arc_mesh.surface_add_vertex(Vector3(-sin(a1), 0.0, -cos(a1)) * sneak)
				_peri_arc_mesh.surface_end()
	var show_line := _zombie.glimpse_line_time_left() > 0.0
	_glimpse_line.visible = show_line
	if show_line:
		_glimpse_line.global_transform = Transform3D.IDENTITY
		_glimpse_line_mesh.clear_surfaces()
		_glimpse_line_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
		_glimpse_line_mesh.surface_add_vertex(_zombie.global_position + Vector3(0.0, 1.2, 0.0))
		_glimpse_line_mesh.surface_add_vertex(_zombie.last_glimpse_pos + Vector3(0.0, 0.4, 0.0))
		_glimpse_line_mesh.surface_end()


## Řádek periferie (pravidla 24 a 30): „POZOR“ při zaražení, „OHLÉDNUTÍ“, „ZAHLÉDÁ 0,6/1,0 s“.
func _peripheral_line() -> String:
	var parts: PackedStringArray = []
	if _zombie.alert_time_left() > 0.0:
		parts.append("POZOR")
	if _zombie.is_looking_back():
		parts.append("OHLÉDNUTÍ")
	var meter := _zombie.glimpse_meter()
	if meter > 0.0:
		parts.append("ZAHLÉDÁ %s/%s s" % [_comma(meter), _comma(_zombie.tune_peripheral_notice_time)])
	return "  ".join(parts)


static func _comma(value: float) -> String:
	return ("%.1f" % value).replace(".", ",")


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


## Řádek honičky a hledání (pravidlo 27): stopa, hledání, naslouchání, dohledávání.
func _hunt_line(hunt: Dictionary) -> String:
	match _zombie.state:
		Brain.State.CHASE:
			var line := _body_line(hunt)
			if bool(hunt["tracking"]):
				line = "STOPA %.1f s\n%s" % [float(hunt["track_left"]), line]
			if _zombie.loop_reversing():
				line = "OBRACÍ KROUŽENÍ\n%s" % line
			return line
		Brain.State.SEARCH:
			var points: Array = hunt["points"]
			if not bool(hunt["search_started"]):
				return "HLEDÁ → střed"
			var n := mini(int(hunt["point_i"]) + 1, points.size())
			var line := "HLEDÁ %d/%d · %.1f s" % [n, points.size(), _zombie.search_time_left()]
			if _zombie.is_giving_up():
				line = "VZDÁVÁ %.1f s" % float(hunt["giveup_left"])
			if _zombie.loop_reversing():
				line = "OBRACÍ KROUŽENÍ\n%s" % line
			if _zombie.is_listening():
				line += "\nPOSLOUCHÁ %.1f s · sluch ×%.1f" % [float(hunt["listen_left"]), float(hunt["listen_mult"])]
			return line
		Brain.State.WANDER:
			if float(hunt["linger_left"]) > 0.0:
				return "DOHLEDÁVÁ %.0f s" % float(hunt["linger_left"])
	return ""


## Řádek těla v CHASE (Tělo a útěk, pravidla 17 a 57): rychlost, fáze výpadu a přestřelení.
func _body_line(hunt: Dictionary) -> String:
	var v: Vector3 = hunt["velocity"]
	var phase := int(hunt["burst_phase"])
	var t := float(hunt["burst_t"])
	var tune: Dictionary = _zombie.burst_tune()
	var burst := ""
	match phase:
		Brain.Burst.READY:
			burst = "výpad připraven"
		Brain.Burst.TELEGRAPH:
			burst = "OHLÁŠENÍ %.1f s" % maxf(float(tune["telegraph"]) - t, 0.0)
		Brain.Burst.BURST:
			burst = "VÝPAD BĚH %.1f s" % maxf(float(tune["duration"]) - t, 0.0)
		Brain.Burst.COOLDOWN:
			burst = "pauza výpadu %.1f s" % maxf(float(tune["cooldown"]) - t, 0.0)
	return "%.1f m/s · %s\npřestřelení %.1f m (poslední %.1f m)" % [v.length(), burst, float(hunt["overrun"]),
		float(hunt["last_overrun"])]


## Azurová čára = rychlost zombie (délka za 0,5 s), bílá = požadovaná rychlost (pravidlo 57).
func _update_velocity(hunt: Dictionary) -> void:
	var chasing := _zombie.state == Brain.State.CHASE
	_velocity_line.visible = chasing
	if not chasing:
		return
	var base := _zombie.global_position + Vector3(0.0, 0.3, 0.0)
	_velocity_line.global_transform = Transform3D.IDENTITY
	_velocity_mesh.clear_surfaces()
	_velocity_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	_velocity_mesh.surface_set_color(VELOCITY_COLOR)
	_velocity_mesh.surface_add_vertex(base)
	_velocity_mesh.surface_add_vertex(base + (hunt["velocity"] as Vector3) * 0.5)
	_velocity_mesh.surface_set_color(DESIRED_COLOR)
	_velocity_mesh.surface_add_vertex(base + Vector3(0.0, 0.05, 0.0))
	_velocity_mesh.surface_add_vertex(base + Vector3(0.0, 0.05, 0.0) + (hunt["desired"] as Vector3) * 0.5)
	_velocity_mesh.surface_end()


## Cesta po navmesh (pravidlo 93): úseky za zombií šedě, od zombie k aktuálnímu bodu a dál zeleně,
## aktuální bod koulí, rohy odškrtnuté za poslední sekundu šedým křížkem. Když se při kroužení index
## nemění, míří zombie na minutý roh.
func _update_path(hunt: Dictionary) -> void:
	var path: PackedVector3Array = hunt["path"]
	var i := int(hunt["path_i"])
	var ticked: PackedVector3Array = hunt["ticked"]
	var has_path := path.size() > 1 and i < path.size()
	_path_point.visible = has_path
	_path_line.visible = has_path or not ticked.is_empty()
	if not _path_line.visible:
		return
	var up := Vector3(0.0, PATH_HEIGHT, 0.0)
	_path_line.global_transform = Transform3D.IDENTITY
	_path_mesh.clear_surfaces()
	_path_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	if has_path:
		for k in range(1, path.size()):
			_path_mesh.surface_set_color(POINT_DONE_COLOR if k <= i else PATH_COLOR)
			_path_mesh.surface_add_vertex(path[k - 1] + up)
			_path_mesh.surface_add_vertex(path[k] + up)
		_path_mesh.surface_set_color(PATH_COLOR)
		_path_mesh.surface_add_vertex(Vector3(_zombie.global_position.x, path[i].y, _zombie.global_position.z) + up)
		_path_mesh.surface_add_vertex(path[i] + up)
		_path_point.global_position = path[i] + up
	_path_mesh.surface_set_color(POINT_DONE_COLOR)
	for t in ticked:
		var c := Vector3(t.x, _zombie.global_position.y, t.y) + up
		_path_mesh.surface_add_vertex(c + Vector3(-TICK_SIZE, 0.0, -TICK_SIZE))
		_path_mesh.surface_add_vertex(c + Vector3(TICK_SIZE, 0.0, TICK_SIZE))
		_path_mesh.surface_add_vertex(c + Vector3(-TICK_SIZE, 0.0, TICK_SIZE))
		_path_mesh.surface_add_vertex(c + Vector3(TICK_SIZE, 0.0, -TICK_SIZE))
	_path_mesh.surface_end()


## Fialová čára a koule k předpovězenému cíli, body hledání s pořadím, křížek ve středu
## a kruh dohledávání kolem domova.
func _update_hunt(hunt: Dictionary) -> void:
	var has_aim := bool(hunt["has_aim"])
	_aim_line.visible = has_aim
	_aim_sphere.visible = has_aim
	if has_aim:
		var aim: Vector3 = hunt["aim"]
		_aim_line.global_transform = Transform3D.IDENTITY
		_aim_line_mesh.clear_surfaces()
		_aim_line_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
		_aim_line_mesh.surface_add_vertex(_zombie.global_position + Vector3(0.0, 0.5, 0.0))
		_aim_line_mesh.surface_add_vertex(aim + Vector3(0.0, 0.5, 0.0))
		_aim_line_mesh.surface_end()
		_aim_sphere.global_position = aim + Vector3(0.0, 0.5, 0.0)

	var searching := _zombie.state == Brain.State.SEARCH
	var points: Array = hunt["points"] if searching else []
	var current := int(hunt["point_i"])
	while _point_markers.size() < points.size():
		_point_markers.append(_mesh_node(_point_mesh, _unshaded(Color.WHITE)))
		var label := Label3D.new()
		label.top_level = true
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.pixel_size = 0.012
		label.font_size = 40
		label.outline_size = 10
		add_child(label)
		_point_labels.append(label)
	for i in _point_markers.size():
		var shown := i < points.size()
		_point_markers[i].visible = shown
		_point_labels[i].visible = shown
		if not shown:
			continue
		var pos: Vector3 = points[i]
		_point_markers[i].global_position = pos + Vector3(0.0, 0.3, 0.0)
		_point_labels[i].global_position = pos + Vector3(0.0, 0.9, 0.0)
		_point_labels[i].text = str(i + 1)
		var c := POINT_TODO_COLOR
		if i < current:
			c = POINT_DONE_COLOR
		elif i == current:
			c = POINT_NEXT_COLOR
		(_point_markers[i].material_override as StandardMaterial3D).albedo_color = c
	_search_lines.visible = searching
	if searching:
		var center: Vector3 = hunt["center"]
		var y := Vector3(0.0, 0.1, 0.0)
		_search_lines.global_transform = Transform3D.IDENTITY
		_search_lines_mesh.clear_surfaces()
		_search_lines_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
		# Křížek ve středu.
		_search_lines_mesh.surface_add_vertex(center + y + Vector3(-0.4, 0.0, -0.4))
		_search_lines_mesh.surface_add_vertex(center + y + Vector3(0.4, 0.0, 0.4))
		_search_lines_mesh.surface_add_vertex(center + y + Vector3(-0.4, 0.0, 0.4))
		_search_lines_mesh.surface_add_vertex(center + y + Vector3(0.4, 0.0, -0.4))
		# Spojnice v pořadí návštěv (od středu).
		var prev := center
		for p in points:
			var pos: Vector3 = p
			_search_lines_mesh.surface_add_vertex(prev + y)
			_search_lines_mesh.surface_add_vertex(pos + y)
			prev = pos
		_search_lines_mesh.surface_end()

	var lingering := _zombie.state == Brain.State.WANDER and float(hunt["linger_left"]) > 0.0
	_linger_ring.visible = lingering
	if lingering:
		var radius := float(hunt["linger_radius"])
		if not is_equal_approx(radius, _linger_radius):
			_linger_radius = radius
			var torus := _linger_ring.mesh as TorusMesh
			torus.outer_radius = radius
			torus.inner_radius = maxf(radius - 0.1, 0.01)
			torus.rings = 64
			torus.ring_segments = 4
		_linger_ring.global_position = Vector3(hunt["home"]) + Vector3(0.0, 0.05, 0.0)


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
	# Kolo 2B (pravidlo 72): zóna posledního zásahu na 1 s, kulhání, ležení / vstávání a odolnost.
	var zone := _zombie.shown_hit_zone()
	if zone >= 0:
		line += "  " + ZONE_NAMES[zone]
	if _zombie.limp < 1.0:
		line += "  kulhá %d %%" % roundi(_zombie.limp * 100.0)
	# BUG-31: rozliší podražení (nohy) a sražení (hlava).
	var down := Melee.down_text(_zombie.down_phase(), _zombie.down_zone(), _zombie.down_time_left())
	if not down.is_empty():
		line += "  " + down
	if _zombie.down_immunity_left() > 0.0:
		line += "  nesrazit %.1f s" % _zombie.down_immunity_left()
	return line
