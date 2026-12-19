extends "res://tests/test_case.gd"
## Pilot ve městě (0.0.12, docs/design/pilot_ve_meste.md): hra startuje do města se šířením.

const PILOT_SCENE := "res://scenes/level/city_spread.tscn"


## Pravidla 1 a 2: hlavní scéna je pilot (`spread_mode`) a scéna nemá pevný seed (každé spuštění nový).
func test_main_scene_is_pilot_without_fixed_seed() -> void:
	assert_eq(ProjectSettings.get_setting("application/run/main_scene"), PILOT_SCENE)
	var scene: Node = load(PILOT_SCENE).instantiate()
	var city := scene.get_node("City") as CityLevel
	assert_true(city.spread_mode, "pilot je město se šířením")
	assert_eq(city.seed_code, "", "bez pevného seedu ve scéně")
	scene.free()
