class_name InteriorsRules
extends Node3D
## Laditelná pravidla interiérů (docs/design/interiery.md kap. 4) a obrysy postav (pravidlo 39). Jeden uzel
## na scénu, pojmenovaný `Interiors` (klíče presetu `Interiors.tune_*`), ve skupině `tunable`.
## Jednotlivé `Interior` čtou hodnoty přes `view_tune()` a plán přes `plan_tune()`.
## Obrys: postava, kterou hráč vidí (`ViewField.is_shown`) a kterou zakrývá střecha nebo kryt místnosti,
## dostane průsvitný tvar kreslený přes vše (`tune_silhouette_alpha`). Rozhoduje jen `ViewField`.

const Plan := preload("res://scripts/building/building_plan.gd")
const View := preload("res://scripts/building/building_view.gd")

# Průhled (pravidla 33–39).
@export_range(1.0, 2.5, 0.05) var tune_floor_switch_height: float = 1.5
@export_range(0.0, 0.5, 0.05) var tune_cutaway_fade: float = 0.25
@export_range(0.5, 0.95, 0.05) var tune_room_cover_alpha: float = 0.75
## Tlumená tmavě šedomodrá, ne černá (režisér 2026-12-17). Barva v panelu F1 není, jen v inspektoru.
@export var tune_room_cover_color: Color = Color(0.16, 0.18, 0.22)
@export_range(0.2, 0.75, 0.05) var tune_room_peek_alpha: float = 0.4
## A/B P1/P2 (pravidlo 37): 0 = sousední místnost otevřenými dveřmi HIDDEN (P1), 1 = PEEK (P2).
@export_range(0, 1, 1) var tune_room_peek: int = 0
@export_range(0.3, 1.0, 0.05) var tune_silhouette_alpha: float = 0.6
# Plán budovy (pravidla 1–17).
@export_range(1, 5, 1) var tune_max_rects: int = 3
@export_range(2.0, 3.5, 0.1) var tune_min_room_side: float = 2.4
@export_range(10.0, 30.0, 1.0) var tune_room_target_area: float = 16.0
@export_range(15.0, 50.0, 1.0) var tune_single_room_area: float = 30.0
@export_range(50.0, 150.0, 5.0) var tune_corridor_area: float = 80.0
@export_range(1.2, 2.4, 0.1) var tune_corridor_width: float = 1.8
@export_range(150.0, 600.0, 10.0) var tune_hall_area: float = 300.0
@export_range(0.0, 0.7, 0.05) var tune_extra_door_chance: float = 0.3
@export_range(4.5, 8.0, 0.25) var tune_stair_length: float = 6.0
@export_range(2.0, 5.0, 0.25) var tune_window_spacing: float = 3.0
@export_range(0.6, 1.2, 0.05) var tune_window_sill: float = 0.9
@export_range(0.8, 1.6, 0.05) var tune_window_height: float = 1.2
@export_range(0.0, 1.0, 0.05) var tune_door_closed_share: float = 0.5
@export_range(0.4, 0.9, 0.05) var tune_flat_locked_share: float = 0.7
@export_range(0.0, 0.8, 0.05) var tune_other_locked_share: float = 0.5
# Životní cyklus ve městě (interiery.md 40–45, pilot_ve_meste.md 4 a 7).
@export_range(15.0, 40.0, 1.0) var tune_interior_spawn_radius: float = 25.0
@export_range(30.0, 60.0, 1.0) var tune_interior_drop_radius: float = 40.0
@export_range(4, 12, 1) var tune_interior_max: int = 8
@export_range(1.0, 4.0, 0.1) var tune_interior_build_budget_ms: float = 2.0
@export_range(2.0, 20.0, 0.5) var tune_interior_evict_s: float = 5.0

const SILHOUETTE_COLOR := Color(0.85, 0.88, 0.92)
const SILHOUETTE_SIZE := Vector2(0.32, 1.7)

var _marks: Dictionary = {}
var _mark_mat: StandardMaterial3D


func _ready() -> void:
	add_to_group("tunable")
	add_to_group("interiors_rules")
	_mark_mat = StandardMaterial3D.new()
	_mark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mark_mat.no_depth_test = true
	_mark_mat.render_priority = 10


func plan_tune() -> Dictionary:
	return {"max_rects": tune_max_rects, "min_room_side": tune_min_room_side,
		"room_target_area": tune_room_target_area, "single_room_area": tune_single_room_area,
		"corridor_area": tune_corridor_area, "corridor_width": tune_corridor_width, "hall_area": tune_hall_area,
		"extra_door_chance": tune_extra_door_chance, "stair_length": tune_stair_length,
		"window_spacing": tune_window_spacing, "window_sill": tune_window_sill,
		"window_height": tune_window_height, "door_closed_share": tune_door_closed_share,
		"flat_locked_share": tune_flat_locked_share, "other_locked_share": tune_other_locked_share}


func view_tune() -> Dictionary:
	return {"switch_height": tune_floor_switch_height, "fade": tune_cutaway_fade,
		"cover_alpha": tune_room_cover_alpha, "cover_color": tune_room_cover_color,
		"peek_alpha": tune_room_peek_alpha, "peek": tune_room_peek == 1}


## Životní cyklus interiérů ve městě (`CityInteriors`).
func life_tune() -> Dictionary:
	return {"spawn_radius": tune_interior_spawn_radius, "drop_radius": tune_interior_drop_radius,
		"max": tune_interior_max, "budget_ms": tune_interior_build_budget_ms, "evict_s": tune_interior_evict_s}


## Výchozí životní cyklus bez uzlu `Interiors`.
static func default_life_tune() -> Dictionary:
	return {"spawn_radius": 25.0, "drop_radius": 40.0, "max": 8, "budget_ms": 2.0, "evict_s": 5.0}


## Výchozí průhled bez uzlu `Interiors` (testy, scéna bez pravidel).
static func default_view_tune() -> Dictionary:
	return {"switch_height": 1.5, "fade": 0.25, "cover_alpha": 0.75, "cover_color": Color(0.16, 0.18, 0.22),
		"peek_alpha": 0.4, "peek": false}


func _process(_delta: float) -> void:
	var player := Actors.first_player(get_tree())  # dočasně místní hráč (co-op), viz Actors.first_player
	var field := player.get_node_or_null("ViewField") as ViewField if player != null else null
	var alive := {}
	for node in get_tree().get_nodes_in_group("viewable"):
		var ch := node as Node3D
		if ch == null or ch == player:
			continue
		var shown := field != null and field.is_shown(ch)
		var covered := false
		if shown:
			for inode in get_tree().get_nodes_in_group("interior"):
				var interior := inode as Interior
				if interior != null and interior.covers(ch.global_position):
					covered = true
					break
		if View.silhouette(shown, covered):
			var id := ch.get_instance_id()
			alive[id] = true
			_mark(id).global_position = ch.global_position + Vector3(0.0, SILHOUETTE_SIZE.y * 0.5, 0.0)
	for id: int in _marks.keys():
		var mi: MeshInstance3D = _marks[id]
		mi.visible = alive.has(id)
		if not instance_from_id(id):
			mi.queue_free()
			_marks.erase(id)
	_mark_mat.albedo_color = Color(SILHOUETTE_COLOR, tune_silhouette_alpha)


func _mark(id: int) -> MeshInstance3D:
	if _marks.has(id):
		return _marks[id]
	var mesh := CapsuleMesh.new()
	mesh.radius = SILHOUETTE_SIZE.x
	mesh.height = SILHOUETTE_SIZE.y
	var mi := MeshInstance3D.new()
	mi.name = "Silhouette%d" % id
	mi.mesh = mesh
	mi.material_override = _mark_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_marks[id] = mi
	return mi
