class_name UtilityLight
extends Node3D
## Stropní světlo domova s vypínačem (0.0.9b, pravidla 9–11, 18). Greybox: emisní kvádr u stropu a malý kvádr vypínače.
## Svítí, jen když je zapnutý vypínač a v zóně je proud. Při blikání cvakne a zhasne na 0,3–1,2 s (čitelné i ve dne,
## je to emise kvádru), při výpadku zhasne a skončí hučení. `E` na vypínači bez proudu dá gesto „nejde“.
## Ve skupině `light_source` (osvětlená oblast podle den_noc.md 15), nikdy nelíká (láká jen okno, pravidlo 19).

const Cue := preload("res://scenes/utility/utility_cue.gd")
const Util := preload("res://scripts/spread/utility_state.gd")
const SWITCH_RANGE: float = 1.8
const LIGHT_RADIUS: float = 3.5
const CEILING_Y: float = 2.4
const LIT_COLOR := Color(1.0, 0.92, 0.65)
const DARK_COLOR := Color(0.18, 0.19, 0.22)
## Interakce `INTERACT` v `InputBuffer.Action` (gesto „nejde“).
const ACTION_INTERACT: int = 3

var zone: StringName = &""
var floor_index: int = 0
var switch_on: bool = true
var switch_position: Vector3 = Vector3.INF

var _phase: int = Util.Phase.ON
var _dark: bool = false
var _mat: StandardMaterial3D
var _label: Label3D
var _hum: AudioStreamPlayer3D
var _switch: MeshInstance3D


func _enter_tree() -> void:
	add_to_group("light_source")
	add_to_group("utility_light")


func _ready() -> void:
	set_meta("lures", false)
	set_meta("light_radius", LIGHT_RADIUS)
	var lamp := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.7, 0.1, 0.7)
	lamp.mesh = bm
	lamp.position = Vector3(0.0, CEILING_Y, 0.0)
	_mat = StandardMaterial3D.new()
	_mat.emission_enabled = true
	lamp.material_override = _mat
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lamp)
	_switch = MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.12, 0.2, 0.06)
	_switch.mesh = sm
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.85, 0.85, 0.8)
	_switch.material_override = smat
	_switch.top_level = true
	add_child(_switch)
	_switch.global_position = (switch_position if switch_position != Vector3.INF else global_position) + Vector3(0.0, 1.3, 0.0)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 36
	_label.outline_size = 8
	_label.pixel_size = 0.005
	_label.top_level = true
	_label.visible = false
	add_child(_label)
	_label.global_position = _switch.global_position + Vector3(0.0, 0.6, 0.0)
	_hum = AudioStreamPlayer3D.new()
	_hum.stream = Cue.hum_stream()
	_hum.volume_db = -26.0
	_hum.max_distance = 9.0
	_hum.unit_size = 3.0
	add_child(_hum)
	_refresh()


func _director() -> Node:
	return get_tree().get_first_node_in_group("utility_director")


## Svítí síť, nebo běžící agregát domova (pravidla 18, 25)?
func has_power() -> bool:
	var d := _director()
	return d == null or bool(d.call("has_grid_power", zone)) or bool(d.call("generator_powers", global_position))


## Svítí světlo stabilně (zapnuto + proud), bez ohledu na bliknutí.
func is_steady() -> bool:
	return switch_on and has_power()


func _physics_process(_delta: float) -> void:
	var d := _director()
	var phase: int = int(d.call("phase", zone)) if d != null else Util.Phase.ON
	if phase != _phase:
		if phase == Util.Phase.OFF and not has_power():
			Events.utility_cue.emit(&"power_off", global_position)
		_phase = phase
	var dark: bool = d != null and bool(d.call("blink_dark", zone)) and not bool(d.call("generator_powers", global_position))
	if dark and not _dark:
		Events.utility_cue.emit(&"blink", global_position)
	_dark = dark
	_refresh()
	_step_switch()


func _refresh() -> void:
	var steady := is_steady()
	var lit := steady and not _dark
	_mat.albedo_color = LIT_COLOR if lit else DARK_COLOR
	_mat.emission = LIT_COLOR if lit else Color.BLACK
	_mat.emission_energy_multiplier = 2.5 if lit else 0.0
	set_meta("light_radius", LIGHT_RADIUS if steady else 0.0)
	var powered := has_power()
	if powered and not _hum.playing and is_inside_tree():
		_hum.play()
	elif not powered and _hum.playing:
		_hum.stop()


## Hráč u vypínače: popisek akce a `E` (bez proudu gesto „nejde“ a popisek „bez proudu“, pravidlo 11).
func _step_switch() -> void:
	var near: Node3D = null
	for n in get_tree().get_nodes_in_group("player"):
		var pl := n as Node3D
		if pl != null and Vector2(pl.global_position.x - _switch.global_position.x,
				pl.global_position.z - _switch.global_position.z).length() <= SWITCH_RANGE:
			near = pl
			break
	_label.visible = near != null
	_label.text = "E: světlo" if has_power() else "bez proudu"
	if near != null and Input.is_action_just_pressed("interact"):
		if has_power():
			switch_on = not switch_on
		else:
			near.call("deny", ACTION_INTERACT)
			Events.utility_cue.emit(&"blink", _switch.global_position)
