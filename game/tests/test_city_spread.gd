extends "res://tests/test_case.gd"
## Město se šířením (pilot, sireni.md kap. 10, mesto.md §6): místa vzniku u budov a domov hráče.

const CitySpread := preload("res://scripts/city/city_spread.gd")


func _ring(x0: float, y0: float, x1: float, y1: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)])


## Výřez 100 × 100 m (zóny 50 m): budova s dveřmi, budova bez dveří a okrajová budova.
func _plan() -> Dictionary:
	return {
		"slice": Rect2(0, 0, 100, 100),
		"home_id": 7,
		"buildings": [
			# Normála dveří míří dovnitř: místo vzniku se musí otočit ven.
			{"id": 7, "ring": _ring(10, 10, 20, 20), "doors": [[Vector2(15, 20), Vector2(0, -1)]], "edge": false},
			{"id": 9, "ring": _ring(60, 60, 80, 70), "doors": [], "edge": false},
			{"id": 11, "ring": _ring(95, 10, 110, 20), "doors": [[Vector2(100, 20), Vector2(0, 1)]], "edge": true},
		],
	}


func test_spawn_points_at_doors_outside_and_on_edge_without_doors() -> void:
	var pts := CitySpread.spawn_points(_plan(), 1.2)
	assert_eq(pts.size(), 2, "okrajová budova nemá místo vzniku")
	assert_almost_eq((pts[0]["pos"] as Vector2).distance_to(Vector2(15, 21.2)), 0.0, 0.001, "dveře: před budovou, ne uvnitř")
	assert_eq(pts[0]["zone_id"], &"z_0_0")
	assert_eq(pts[0]["building"], 7)
	# Bez dveří: střed nejdelší hrany, venku (sireni.md pravidlo 23, `building_ids`).
	assert_almost_eq((pts[1]["pos"] as Vector2).distance_to(Vector2(70, 58.8)), 0.0, 0.001, "nejdelší hrana, odstup ven")
	assert_eq(pts[1]["zone_id"], &"z_1_1")


func test_spawn_point_outside_slice_is_dropped() -> void:
	var plan := _plan()
	(plan["buildings"] as Array)[1]["ring"] = _ring(60, -5, 80, 0.5)
	var pts := CitySpread.spawn_points(plan, 1.2)
	assert_eq(pts.size(), 1, "bod vzniku mimo výřez nemá zónu, vypadne")


func test_home_rect_is_building_bounds_with_margin() -> void:
	var r := CitySpread.home_rect(_plan(), 3.0)
	assert_almost_eq((r.position as Vector2).distance_to(Vector2(7, 7)), 0.0, 0.001)
	assert_almost_eq((r.size as Vector2).distance_to(Vector2(16, 16)), 0.0, 0.001)
	assert_true(r.has_point(Vector2(15, 21.2)), "místo před dveřmi domova patří do domova")
	var no_home := _plan()
	no_home.erase("home_id")
	assert_eq(CitySpread.home_rect(no_home, 3.0), Rect2(), "bez domova prázdný obdélník")
