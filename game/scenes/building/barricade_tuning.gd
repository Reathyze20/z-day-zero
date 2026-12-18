class_name BarricadeRules
extends Node
## Laditelná pravidla barikád (0.0.7 Domov, docs/design/domov.md kap. 4). Jeden uzel na scénu, pojmenovaný
## `Barricade` (klíče presetu `Barricade.tune_*`), ve skupině `tunable`. Otvory, nábytek, hráč i zombie čtou
## hodnoty odsud přes `tune()` (tvar `BarricadeLogic.default_tune()`). Interval, hluk a délka bouchání
## jsou dál na zombii (`tune_door_bang_interval`, `tune_door_bang_noise`, `tune_door_bang_time`).

const BarricadeLogic := preload("res://scripts/building/barricade_logic.gd")

@export_range(8.0, 40.0, 0.5) var tune_door_hp: float = 20.0
@export_range(0.2, 1.0, 0.05) var tune_pried_factor: float = 0.4
@export_range(1.0, 10.0, 0.5) var tune_glass_hp: float = 4.0
@export_range(6.0, 20.0, 0.5) var tune_board_hp: float = 12.0
@export_range(2, 5, 1) var tune_boards_max: int = 3
@export_range(1.2, 4.0, 0.1) var tune_board_time: float = 2.4
@export_range(2, 6, 1) var tune_board_hits: int = 4
@export_range(8.0, 20.0, 0.5) var tune_board_noise: float = 14.0
@export_range(0.8, 3.0, 0.1) var tune_unboard_time: float = 1.5
@export_range(0.5, 2.0, 0.05) var tune_hp_per_kg: float = 1.0
@export_range(2.0, 10.0, 0.5) var tune_min_block_mass: float = 5.0
@export_range(1.0, 2.5, 0.05) var tune_push_speed: float = 1.6
@export_range(10.0, 40.0, 1.0) var tune_push_ref_mass: float = 20.0
@export_range(0.15, 0.6, 0.05) var tune_push_min_speed: float = 0.3
@export_range(80.0, 250.0, 5.0) var tune_push_max_mass: float = 150.0
@export_range(3.0, 12.0, 0.5) var tune_push_noise: float = 6.0
@export_range(0.3, 1.0, 0.05) var tune_push_noise_interval: float = 0.5
@export_range(0.4, 0.9, 0.05) var tune_block_cover: float = 0.6
@export_range(0.4, 1.2, 0.05) var tune_block_depth: float = 0.8
@export_range(1, 5, 1) var tune_block_items_max: int = 3
@export_range(0.25, 1.5, 0.05) var tune_bang_damage: float = 0.35
@export_range(0.0, 0.4, 0.02) var tune_bang_spread: float = 0.2
@export_range(1, 4, 1) var tune_bang_slots_door: int = 3
@export_range(1, 3, 1) var tune_bang_slots_window: int = 2
@export_range(0.3, 1.2, 0.05) var tune_break_shove: float = 0.6
@export_range(12.0, 30.0, 0.5) var tune_break_noise: float = 20.0
@export_range(0.6, 2.0, 0.05) var tune_window_climb_time: float = 1.2
@export_range(0.3, 1.0, 0.05) var tune_grab_pull: float = 0.6


func _ready() -> void:
	add_to_group("tunable")
	add_to_group("barricade_rules")


## Ladění ve tvaru `BarricadeLogic.default_tune()` (klíč = jméno bez `tune_`).
func tune() -> Dictionary:
	var t := BarricadeLogic.default_tune()
	for key: String in t.keys():
		var v: Variant = get("tune_" + key)
		if v != null:
			t[key] = v
	return t


## Ladění ze sdíleného uzlu ve stromu `tree`, jinak výchozí hodnoty specifikace (statické pro otvory a hráče).
static func current(tree: SceneTree) -> Dictionary:
	var rules := tree.get_first_node_in_group("barricade_rules") as BarricadeRules if tree != null else null
	if rules != null:
		return rules.tune()
	return BarricadeLogic.default_tune()
