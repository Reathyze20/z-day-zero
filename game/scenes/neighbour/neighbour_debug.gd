extends Node3D
## Ladicí zobrazení souseda (F3, jen v debug buildu): stav nad hlavou v barvě stavu a čas
## do konce fáze, odpočet od kousnutí („7,3 / 15,0 s“) a čas do vstání, stav kousače
## (`FEEDING` nebo jeho běžný stav; kružnice krmení kreslí F3 zombie), vzdálenost hráče, kružnice
## `tune_trigger_radius` (jen zdravý soused) a čára k hráči (zelená = bez zdi, červená = za zdí).
## Děti mají `top_level`, řídí se světovými souřadnicemi (soused se třese a padá).

const Brain := preload("res://scripts/neighbour/neighbour_brain.gd")
const ZombieBrain := preload("res://scripts/zombie/zombie_brain.gd")
const NeighbourScript := preload("res://scenes/neighbour/neighbour.gd")

const LINE_CLEAR := Color(0.2, 0.9, 0.3, 0.9)
const LINE_BLOCKED := Color(0.95, 0.15, 0.1, 0.9)

var _neighbour: NeighbourScript
var _enabled: bool = false
var _label: Label3D
var _ring: MeshInstance3D
var _ring_radius: float = -1.0
var _line: MeshInstance3D
var _line_mesh: ImmediateMesh
var _line_material: StandardMaterial3D


func _ready() -> void:
	_neighbour = get_parent() as NeighbourScript
	if not OS.is_debug_build() or _neighbour == null:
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
	var n := _neighbour
	var base := n.global_position
	var color: Color = Brain.STATE_COLORS[n.state]
	var player := n.nearest_player()
	var dist := n.flat_distance_to(player) if player != null else INF
	var blocked := player == null or n.view_blocked(player)

	var head: String = Brain.State.keys()[n.state]
	if n.phase_time_left() > 0.0:
		head += "  ještě %s s" % _num(n.phase_time_left())
	var lines: PackedStringArray = [head]
	if n.state == Brain.State.HEALTHY:
		lines.append("pojistka za %s s" % _num(maxf(n.tune_start_delay - n.elapsed, 0.0)))
	else:
		var c := n.countdown()
		var rise_left := maxf(float(c["total"]) - float(c["since_bite"]), 0.0)
		if n.state == Brain.State.TURNED and n.zombie != null:
			rise_left = n.zombie.rise_time_left()
		lines.append("%s / %s s" % [_num(c["since_bite"]), _num(c["total"])])
		lines.append("vstane za %s s" % _num(rise_left) if rise_left > 0.0 else "vstal")
	lines.append("kousač: %s" % _biter_text(n))
	if player != null:
		lines.append("hráč %s m%s%s" % [_num(dist), " (za zdí)" if blocked else "",
			"" if n.in_camera_view() else " (mimo záběr)"])
	_label.global_position = base + Vector3(0.0, 2.6, 0.0)
	_label.modulate = color.lightened(0.3)
	_label.text = "\n".join(lines)

	_update_ring()
	_update_line(player, blocked)


func _build() -> void:
	_label = Label3D.new()
	_label.top_level = true
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.pixel_size = 0.012
	_label.font_size = 40
	_label.outline_size = 12
	add_child(_label)

	_ring = _mesh_node(TorusMesh.new(), _unshaded(Color(0.55, 0.76, 0.95, 0.7)))

	_line_mesh = ImmediateMesh.new()
	_line_material = _unshaded(LINE_CLEAR)
	_line = _mesh_node(_line_mesh, _line_material)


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


## Stav kousače: běží / odchází (skriptovaný), FEEDING nebo běžný stav po vyrušení, pryč.
static func _biter_text(n: NeighbourScript) -> String:
	var b := n.biter
	if b == null or not b.active:
		return "pryč" if n.state != Brain.State.HEALTHY else "čeká"
	if b.scripted:
		return "odchází" if n.state == Brain.State.TURNED else "běží k sousedovi"
	return ZombieBrain.State.keys()[b.state]


## Číslo s desetinnou čárkou („7,3“).
static func _num(value: float) -> String:
	return ("%.1f" % value).replace(".", ",")


func _update_ring() -> void:
	_ring.visible = _neighbour.state == Brain.State.HEALTHY
	if not _ring.visible:
		return
	var radius := _neighbour.tune_trigger_radius
	if not is_equal_approx(radius, _ring_radius):
		_ring_radius = radius
		var torus := _ring.mesh as TorusMesh
		torus.outer_radius = radius
		torus.inner_radius = maxf(radius - 0.12, 0.01)
		torus.rings = 64
		torus.ring_segments = 4
	_ring.global_position = _neighbour.global_position + Vector3(0.0, 0.06, 0.0)


func _update_line(player: Node3D, blocked: bool) -> void:
	_line.visible = player != null
	if player == null:
		return
	_line.global_transform = Transform3D.IDENTITY
	_line_material.albedo_color = LINE_BLOCKED if blocked else LINE_CLEAR
	_line_mesh.clear_surfaces()
	_line_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	_line_mesh.surface_add_vertex(_neighbour.global_position + Vector3(0.0, 1.0, 0.0))
	_line_mesh.surface_add_vertex(player.global_position + Vector3(0.0, 1.0, 0.0))
	_line_mesh.surface_end()
