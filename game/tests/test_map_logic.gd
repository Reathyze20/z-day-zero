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


func test_heading_world_matches_player_yaw() -> void:
	# Yaw 0 = pohled k -z (na mapě nahoru), yaw PI/2 = k -x (doleva).
	assert_almost_eq(MapLogic.heading_world(0.0).distance_to(Vector2(0, -1)), 0.0, 0.001)
	assert_almost_eq(MapLogic.heading_world(PI * 0.5).distance_to(Vector2(-1, 0)), 0.0, 0.001)


func test_street_labels_one_per_name_at_longest_segment() -> void:
	var streets: Array = [
		{"pts": PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 40)]), "name": "Hlavní"},
		{"pts": PackedVector2Array([Vector2(50, 0), Vector2(60, 0)]), "name": "Hlavní"},
		{"pts": PackedVector2Array([Vector2(0, 5), Vector2(8, 5)]), "name": ""},
	]
	var l := MapLogic.street_labels(streets)
	assert_eq(l.size(), 1, "bez jména se nepopisuje, stejné jméno jednou")
	assert_eq(String(l[0]["name"]), "Hlavní")
	assert_almost_eq((l[0]["pos"] as Vector2).distance_to(Vector2(10, 20)), 0.0, 0.001)
