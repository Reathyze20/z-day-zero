class_name LightWindow
extends Node3D
## Greybox okno s vypínačem (den_noc.md pravidlo 27). Ve skupině `light_source` (`light_radius` = kaluž za oknem),
## příznaky `on` a `covered`. V noci rozsvícené okno láká zombie stejným signálem jako baterka (dokud není zakryté).

@export_range(4.0, 20.0, 0.5) var tune_light_lure_radius_window: float = 10.0
@export_range(1.0, 4.0, 0.1) var tune_window_light_radius: float = 2.5

const LURE_INTERVAL: float = 0.5
const SWITCH_RANGE: float = 2.0
const NIGHT_MIN: float = 0.3
const CurtainLogic := preload("res://scripts/building/curtain_logic.gd")

var on: bool = true
var covered: bool = false
var _lure_left: float = 0.0
var _mat: StandardMaterial3D = null


func _enter_tree() -> void:
	add_to_group("tunable")
	add_to_group("light_source")


func _ready() -> void:
	set_meta("lures", true)
	set_meta("light_radius", tune_window_light_radius)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.4, 1.0, 0.1)
	mi.mesh = bm
	mi.position = Vector3(0.0, 1.5, 0.0)
	_mat = StandardMaterial3D.new()
	_mat.emission_enabled = true
	mi.material_override = _mat
	add_child(mi)
	# Závěs (0.0.9b, pravidla 31–37): E drženě zakryje, stisk odhrne. Vypínač světla je stropní `UtilityLight`.
	var curtain := WindowCurtain.new()
	curtain.name = "Curtain"
	curtain.width = 1.4
	curtain.height = 1.0
	curtain.center_y = 1.5
	curtain.position.z = 0.06
	add_child(curtain)
	_refresh()


func curtain_changed(value: bool) -> void:
	covered = value
	if _mat != null:
		_refresh()


func _refresh() -> void:
	var shining := on and not covered
	_mat.albedo_color = Color(1.0, 0.85, 0.5) if shining else Color(0.15, 0.17, 0.2)
	_mat.emission = Color(1.0, 0.85, 0.5) if shining else Color.BLACK
	_mat.emission_energy_multiplier = 2.0 if shining else 0.0
	visible = true


func is_lighting() -> bool:
	return CurtainLogic.lets_light_out(on and _has_power() and _room_lit(), covered)


## Svítí stropní světlo v domově (pravidlo 19)? Bez `UtilityLight` (playground) platí jen `on`.
func _room_lit() -> bool:
	var lights := get_tree().get_nodes_in_group("utility_light") if is_inside_tree() else []
	if lights.is_empty():
		return true
	for l in lights:
		var light := l as UtilityLight
		if light != null and light.is_steady():
			return true
	return false


## Bez proudu v zóně okna se nesvítí (0.0.9b, pravidlo 19). Bez `UtilityDirector` proud je.
func _has_power() -> bool:
	var d := get_tree().get_first_node_in_group("utility_director") as UtilityDirector if is_inside_tree() else null
	return d == null or d.has_power_at(global_position)


func _physics_process(delta: float) -> void:
	set_meta("light_radius", tune_window_light_radius if is_lighting() else 0.0)
	_lure_left -= delta
	if is_lighting() and _lure_left <= 0.0 and DayClock.light_lures(Events.daylight, NIGHT_MIN, true):
		_lure_left = LURE_INTERVAL
		Events.light_emitted.emit(global_position, tune_light_lure_radius_window, self)
