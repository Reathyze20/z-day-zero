extends "res://tests/test_case.gd"
## Bezpečná místa (domov `safe_home` a okruh evakuace ve stavu OPEN, start_a_finale.md 28).

const SafeAreas := preload("res://scripts/level/safe_areas.gd")


func test_point_in_rect_or_circle() -> void:
	var rects: Array = [Rect2(0.0, 0.0, 10.0, 10.0)]
	var circles: Array = [Vector3(100.0, 50.0, 25.0)]
	assert_true(SafeAreas.point_in(rects, circles, Vector2(5.0, 5.0)), "v domově")
	assert_true(SafeAreas.point_in(rects, circles, Vector2(120.0, 50.0)), "v okruhu evakuace")
	assert_true(not SafeAreas.point_in(rects, circles, Vector2(126.0, 50.0)), "za okruhem")
	assert_true(not SafeAreas.point_in([], [], Vector2.ZERO), "nic bezpečného")
