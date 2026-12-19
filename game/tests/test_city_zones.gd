extends "res://tests/test_case.gd"
## Zóny výřezu (0.0.4b, docs/design/mesto.md, pravidla 28, 29 a sekce 6).

const CityZones := preload("res://scripts/city/city_zones.gd")
const CityData := preload("res://scripts/city/city_data.gd")

const SLICE := Rect2(-200, -200, 400, 400)


func test_zone_of_corners_boundaries_and_outside() -> void:
	assert_eq(CityZones.zone_of(SLICE, Vector2(-100, -100)), &"z_0_0")
	assert_eq(CityZones.zone_of(SLICE, Vector2(100, -100)), &"z_1_0", "sloupec roste na východ")
	assert_eq(CityZones.zone_of(SLICE, Vector2(-100, 100)), &"z_0_1", "řádek roste na jih")
	assert_eq(CityZones.zone_of(SLICE, Vector2(0, 50)), &"z_0_1", "hranice patří nižšímu indexu")
	assert_eq(CityZones.zone_of(SLICE, Vector2(0, 0)), &"z_0_0")
	assert_eq(CityZones.zone_of(SLICE, Vector2(-200, -200)), &"z_0_0", "roh výřezu")
	assert_eq(CityZones.zone_of(SLICE, Vector2(200, 200)), &"z_1_1", "protější roh")
	assert_eq(CityZones.zone_of(SLICE, Vector2(300, 0)), &"", "mimo výřez žádná zóna")


func test_neighbors_are_four_connected() -> void:
	assert_eq(CityZones.neighbors(&"z_0_0"), [&"z_0_1", &"z_1_0"] as Array[StringName])
	assert_eq(CityZones.neighbors(&"z_1_1"), [&"z_0_1", &"z_1_0"] as Array[StringName])
	assert_eq(CityZones.neighbors(&"z_1_1", 3).size(), 4, "uprostřed 3 × 3 má čtyři sousedy")
	assert_eq(CityZones.neighbors(&"nesmysl"), [] as Array[StringName])


func test_zones_export_matches_interface_format() -> void:
	var city := CityData.load_file("res://tests/data/mini.city.json")
	var zones := CityZones.zones(SLICE, city, CityData.buildings_in_rect(city, SLICE))
	assert_eq(zones.size(), 4)
	var z11: Dictionary = zones[3]
	assert_eq(z11["id"], &"z_1_1")
	assert_eq(z11["polygon"], [[0.0, 0.0], [200.0, 0.0], [200.0, 200.0], [0.0, 200.0]])
	assert_eq(z11["center"], [100.0, 100.0])
	assert_eq(z11["neighbors"], [&"z_0_1", &"z_1_0"] as Array[StringName])
	# w1 (těžiště 5, 4, 1 byt) a w2 (135, 6, 40 bytů) leží v z_1_1; w3 (−17, −17,5) v z_0_0.
	assert_eq(z11["building_ids"], [0, 1])
	assert_eq(z11["dwellings"], 41)
	assert_eq((zones[0] as Dictionary)["building_ids"], [2])
	assert_eq((zones[0] as Dictionary)["dwellings"], 0)
