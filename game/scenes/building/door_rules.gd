class_name DoorRules
extends Node
## Laditelná pravidla všech dveří (Tělo a útěk 32–40, Interiéry 18–22). Jeden uzel na scénu,
## pojmenovaný `Door` (klíče presetu `Door.tune_*`), ve skupině `tunable`. Jednotlivé dveře (`Door`)
## čtou hodnoty odsud přes `tune()`, aby panel F1 neměl řádek za každé dveře.

const DoorLogic := preload("res://scripts/building/door_logic.gd")

@export_range(0.5, 3.0, 0.05) var tune_door_reach: float = 1.5
@export_range(0.05, 1.0, 0.05) var tune_door_open_time: float = 0.3
@export_range(0.05, 1.0, 0.05) var tune_door_slam_time: float = 0.25
@export_range(0.0, 25.0, 0.5) var tune_door_slam_noise: float = 10.0
@export_range(0.0, 2.0, 0.05) var tune_door_block_radius: float = 0.8
## Pravidlo 40 (P2): 1 = podržení E zavře potichu, 0 = jen zabouchnutí.
@export_range(0, 1, 1) var tune_door_quiet_close: int = 0
@export_range(2.0, 8.0, 0.5) var tune_pry_time: float = 4.0
@export_range(8.0, 25.0, 0.5) var tune_pry_noise_radius: float = 15.0
@export_range(12.0, 35.0, 0.5) var tune_pry_break_noise_radius: float = 22.0
@export_range(0.0, 6.0, 0.5) var tune_pry_rattle_noise: float = 3.0


func _ready() -> void:
	add_to_group("tunable")
	add_to_group("door_rules")


## Ladění ve tvaru `DoorLogic.default_tune()`.
func tune() -> Dictionary:
	var t := DoorLogic.default_tune()
	t["reach"] = tune_door_reach
	t["open_time"] = tune_door_open_time
	t["slam_time"] = tune_door_slam_time
	t["slam_noise"] = tune_door_slam_noise
	t["block_radius"] = tune_door_block_radius
	t["quiet_close"] = tune_door_quiet_close
	t["pry_time"] = tune_pry_time
	t["pry_noise"] = tune_pry_noise_radius
	t["pry_break_noise"] = tune_pry_break_noise_radius
	t["pry_rattle_noise"] = tune_pry_rattle_noise
	return t
