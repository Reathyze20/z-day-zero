extends "res://tests/test_case.gd"
## Papírová mapa (0.0.10, start_a_finale.md D).


func test_fit_keeps_aspect_and_centers() -> void:
	var f := MapLogic.fit(Rect2(-100, -50, 200, 100), Vector2(1000, 800), 50.0)
	assert_almost_eq(float(f["scale"]), 4.5, 0.001)
	assert_almost_eq(MapLogic.to_screen(Vector2(0, 0), f).distance_to(Vector2(500, 400)), 0.0, 0.01)
	assert_almost_eq(MapLogic.to_screen(Vector2(-100, -50), f).distance_to(Vector2(50, 175)), 0.0, 0.01)


func test_markers_home_first_without_places() -> void:
	var m := MapLogic.markers(true, Vector2(5, 6), {})
	assert_eq(m.size(), 1)
	assert_eq(String(m[0]["kind"]), "domov")


func test_markers_places_only_when_announced() -> void:
	var m := MapLogic.markers(true, Vector2.ZERO, {"vydejna": {"label": "Škola", "pos": Vector2(1, 2)}})
	assert_eq(m.size(), 2)
	assert_eq(String(m[1]["label"]), "Škola")
	assert_eq(MapLogic.markers(false, Vector2.ZERO, {}).size(), 0)


func test_cannot_open_when_grabbed() -> void:
	assert_true(MapLogic.can_open(false))
	assert_true(not MapLogic.can_open(true))
