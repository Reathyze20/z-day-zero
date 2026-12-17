class_name SoundCues
extends Node
## Obloučky slyšených, neviděných zvuků (docs/design/smysly.md, pravidla 42–49): na kružnici kolem hráče ve směru
## zvuku zombie, kterou hráč slyší, ale nevidí. Dítě hráče (vzniká v `Player._ready`, co-op: každý hráč své),
## zvuky dostává přes `Events.zombie_sound_heard` od SoundScape, viditelnost z `ViewField`. Čísla `tune_sound_cue_*`
## čte z hráče. Jeden MultiMesh z kuliček (48), logika v `sound_cue_logic.gd`.

const Cue := preload("res://scripts/player/sound_cue_logic.gd")
const Occ := preload("res://scripts/player/view_occlusion.gd")

## Výška kuliček nad zemí (nad plochou ztmavení), poloměr kuličky (jako obrys poslední polohy) a barva (tlumená šedá).
const LIFT: float = 0.12
const DOT_RADIUS: float = 0.045
const COLOR := Color(0.22, 0.23, 0.26)
const MAX_DOTS: int = Cue.MAX_CUES * 9
const KINDS: Dictionary = {&"step": Cue.Kind.STEP, &"growl": Cue.Kind.GROWL, &"roar": Cue.Kind.ROAR}

var _player: Player
var _cues: Array = []
var _seq: int = 0
var _dots: MultiMeshInstance3D = null
var _mm: MultiMesh = null


func _ready() -> void:
	_player = get_parent() as Player
	Events.zombie_sound_heard.connect(_on_zombie_sound_heard)
	# MultiMesh hned při startu, ne při prvním zvuku (jinak by první oblouček stál jednorázovou špičku).
	_ensure_mesh()


func _on_zombie_sound_heard(player: Node3D, zombie: Node3D, kind: StringName, distance: float, range_m: float,
		muffled: bool) -> void:
	if player != _player or zombie == null or not KINDS.has(kind):
		return
	var field := _player.get_node_or_null("ViewField") as ViewField
	var seen := field != null and field.is_shown(zombie)
	if not Cue.wants(true, seen, _player.tune_sound_cue_alpha):
		return
	var k: int = KINDS[kind]
	_seq += 1
	var rel := Vector2(zombie.global_position.x - _player.global_position.x,
		zombie.global_position.z - _player.global_position.z)
	var angle := Occ.angle_of(rel) + deg_to_rad(Cue.jitter_deg(zombie.get_instance_id() * 31 + _seq,
		_player.tune_sound_cue_spread, distance, range_m))
	Cue.add(_cues, Cue.make(k, zombie.get_instance_id(), angle, Cue.strength(k, distance, range_m, muffled),
		Cue.life(k, _player.tune_sound_cue_time)))


func _process(delta: float) -> void:
	if _player == null:
		return
	Cue.advance(_cues, delta)
	if _cues.is_empty() and (_mm == null or _mm.visible_instance_count == 0):
		return
	_ensure_mesh()
	var center := _player.global_position + Vector3(0.0, LIFT, 0.0)
	var radius := _player.tune_sound_cue_radius
	var alpha := _player.tune_sound_cue_alpha
	var n := 0
	for c: Dictionary in _cues:
		var kind := int(c["kind"])
		var s := float(c["strength"])
		var a := alpha * s * Cue.fade(float(c["t"]), float(c["life"]))
		if a <= 0.0:
			continue
		var basis := Basis.IDENTITY.scaled(Vector3.ONE * Cue.DOT_SCALE[kind])
		for ang in Cue.dot_angles(kind, float(c["angle"]), s):
			if n >= MAX_DOTS:
				break
			var dir := Occ.dir_of(ang)
			_mm.set_instance_transform(n, Transform3D(basis, center + Vector3(dir.x, 0.0, dir.y) * radius))
			_mm.set_instance_color(n, Color(COLOR, a))
			n += 1
	_mm.visible_instance_count = n


func _ensure_mesh() -> void:
	if _dots != null:
		return
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	var sphere := SphereMesh.new()
	sphere.radius = DOT_RADIUS
	sphere.height = DOT_RADIUS * 2.0
	sphere.radial_segments = 4
	sphere.rings = 2
	_mm.mesh = sphere
	_mm.instance_count = MAX_DOTS
	_mm.visible_instance_count = 0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	# Nad plochou ztmavení (pravidlo 48).
	mat.render_priority = 1
	_dots = MultiMeshInstance3D.new()
	_dots.multimesh = _mm
	_dots.material_override = mat
	_dots.top_level = true
	_dots.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dots)
