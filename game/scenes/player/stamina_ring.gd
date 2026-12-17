extends Node3D
## Výdrž u postavy (Tělo a útěk, pravidlo 59): greybox oblouk na zemi kolem hráče, jeho délka je
## podíl výdrže. Začíná nahoře na obrazovce a ubývá po směru hodinových ručiček. Pod ním je tmavá
## stopa celého kruhu, u vyčerpaného hráče bliká červeně i ona (výdrž je pak 0 a oblouk nemá délku).
## Kdy je vidět a jakou má barvu, rozhoduje `scripts/player/stamina_ring_logic.gd`. Platí i mimo debug build.
## Vytváří ho `Player` pro sebe (co-op: každý hráč má svůj), kreslí ve světových souřadnicích.

const Logic := preload("res://scripts/player/stamina_ring_logic.gd")
const Stamina := preload("res://scripts/player/stamina.gd")

const SEGMENTS: int = 48
const RADIUS: float = 0.62
const WIDTH: float = 0.07
## Výška nad zemí, ať oblouk nebliká se zemí (pod výsečí dosahu, ta je na 0,02 m), m.
const HEIGHT: float = 0.015
const TRACK_COLOR: Color = Color(0.0, 0.0, 0.0, 0.3)
const TRACK_EXHAUSTED_ALPHA: float = 0.45

var _player: Node3D
var _state: Dictionary = Logic.initial()
var _arc_mesh: ImmediateMesh
var _arc_material: StandardMaterial3D
var _track_material: StandardMaterial3D
## Čas od pulzu (pravidlo 65), INF = žádný.
var _pulse_elapsed: float = INF
## Podíl a natočení, pro které je oblouk postavený (přestaví se jen při změně).
var _built: Vector2 = Vector2(-1.0, 0.0)


func _ready() -> void:
	top_level = true
	_player = get_parent() as Node3D
	_track_material = _make_material(TRACK_COLOR)
	var track_mesh := ImmediateMesh.new()
	_add_band(track_mesh, 0.0, TAU)
	add_child(_make_instance("Track", track_mesh, _track_material))
	_arc_material = _make_material(Logic.WHITE)
	_arc_mesh = ImmediateMesh.new()
	var arc := _make_instance("Arc", _arc_mesh, _arc_material)
	arc.position = Vector3(0.0, 0.002, 0.0)
	add_child(arc)
	visible = false


func _process(delta: float) -> void:
	if _player == null:
		return
	var stamina: Dictionary = _player.get("stamina_state")
	var value := float(stamina["value"])
	var exhausted := Stamina.is_exhausted(stamina)
	_state = Logic.step(_state, value, Stamina.MAX_VALUE, delta)
	_pulse_elapsed += delta
	var pulsing := _pulse_elapsed < Logic.PULSE_TIME
	visible = Logic.is_visible(_state) or pulsing
	if not visible:
		return
	global_position = _player.global_position + Vector3(0.0, HEIGHT, 0.0)
	var k := Logic.pulse_scale(_pulse_elapsed) if pulsing else 1.0
	scale = Vector3(k, 1.0, k)
	var fraction := clampf(value / Stamina.MAX_VALUE, 0.0, 1.0)
	var color := Logic.color(fraction, exhausted, float(_state["t"]))
	_arc_material.albedo_color = color
	if exhausted:
		_track_material.albedo_color = Color(color.r, color.g, color.b, color.a * TRACK_EXHAUSTED_ALPHA)
	else:
		_track_material.albedo_color = TRACK_COLOR
	# Začátek oblouku je nahoře na obrazovce: směr „dopředu“ kamery.
	var start := float(_player.get("camera_yaw"))
	var key := Vector2(snappedf(fraction, 0.002), start)
	if not key.is_equal_approx(_built):
		_built = key
		_arc_mesh.clear_surfaces()
		if fraction > 0.002:
			_add_band(_arc_mesh, start, -fraction * TAU)


## Jednou pulzne (pravidlo 65: Shift u vyčerpaného hráče). Vidět je i při plné výdrži.
func pulse() -> void:
	_pulse_elapsed = 0.0


## Pás mezikruží od úhlu `from` o `sweep` (yaw, 0 = −Z, záporně = po směru hodinových ručiček shora).
static func _add_band(mesh: ImmediateMesh, from: float, sweep: float) -> void:
	var steps := maxi(1, ceili(SEGMENTS * absf(sweep) / TAU))
	var inner := RADIUS - WIDTH * 0.5
	var outer := RADIUS + WIDTH * 0.5
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in steps:
		var a0 := from + sweep * float(i) / float(steps)
		var a1 := from + sweep * float(i + 1) / float(steps)
		var d0 := Vector3(-sin(a0), 0.0, -cos(a0))
		var d1 := Vector3(-sin(a1), 0.0, -cos(a1))
		mesh.surface_add_vertex(d0 * inner)
		mesh.surface_add_vertex(d0 * outer)
		mesh.surface_add_vertex(d1 * outer)
		mesh.surface_add_vertex(d0 * inner)
		mesh.surface_add_vertex(d1 * outer)
		mesh.surface_add_vertex(d1 * inner)
	mesh.surface_end()


static func _make_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = color
	return material


static func _make_instance(node_name: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance
