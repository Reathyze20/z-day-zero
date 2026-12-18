extends "res://tests/test_case.gd"
## Minimapa (start_a_finale.md D, pravidlo 18a).


func test_to_minimap_north_up_at_zero_yaw() -> void:
	# Kamera bez natočení: svět +z je dolů, +x doprava; hráč ve středu čtverce 180 px, dosah 60 m.
	var p := MinimapLogic.to_minimap(Vector2(10, 20), Vector2(10, 20), 0.0, 60.0, 180.0)
	assert_almost_eq(p.distance_to(Vector2(90, 90)), 0.0, 0.01)
	var q := MinimapLogic.to_minimap(Vector2(40, 20), Vector2(10, 20), 0.0, 60.0, 180.0)
	assert_almost_eq(q.distance_to(Vector2(135, 90)), 0.0, 0.01)
	var r := MinimapLogic.to_minimap(Vector2(10, 50), Vector2(10, 20), 0.0, 60.0, 180.0)
	assert_almost_eq(r.distance_to(Vector2(90, 135)), 0.0, 0.01)


func test_to_minimap_follows_camera_yaw() -> void:
	# Kamera otočená o 90°: pohled míří k -x, takže bod v -x je na minimapě nahoře.
	var p := MinimapLogic.to_minimap(Vector2(-30, 0), Vector2.ZERO, PI * 0.5, 60.0, 180.0)
	assert_almost_eq(p.distance_to(Vector2(90, 45)), 0.0, 0.01)


func test_in_circle() -> void:
	assert_true(MinimapLogic.in_circle(Vector2(90, 90), 180.0))
	assert_true(MinimapLogic.in_circle(Vector2(90, 1), 180.0))
	assert_true(not MinimapLogic.in_circle(Vector2(5, 5), 180.0), "roh čtverce je mimo kruh")


func test_edge_point_for_far_target() -> void:
	# Cíl 300 m na východ: značka na okraji kruhu (poloměr 90 − odsazení 8) vpravo od středu.
	var e := MinimapLogic.edge_point(Vector2(300, 0), Vector2.ZERO, 0.0, 180.0, 8.0)
	assert_almost_eq(e.distance_to(Vector2(172, 90)), 0.0, 0.01)
	# Cíl na jih (+z) je dole.
	var s := MinimapLogic.edge_point(Vector2(0, 50), Vector2.ZERO, 0.0, 180.0, 8.0)
	assert_almost_eq(s.distance_to(Vector2(90, 172)), 0.0, 0.01)


func test_heading_vector_matches_camera() -> void:
	# Hráč kouká k -z (facing_yaw 0), kamera yaw 0: na minimapě nahoru.
	var h := MinimapLogic.heading(0.0, 0.0)
	assert_almost_eq(h.distance_to(Vector2(0, -1)), 0.0, 0.001)
	# Kamera 45°, hráč yaw 45° (kouká stejně jako kamera): pořád nahoru.
	var k := MinimapLogic.heading(PI * 0.25, PI * 0.25)
	assert_almost_eq(k.distance_to(Vector2(0, -1)), 0.0, 0.001)


func test_needs_redraw_by_move_or_turn() -> void:
	assert_true(not MinimapLogic.needs_redraw(Vector2.ZERO, 0.0, Vector2(1, 0), 0.0, 3.0, 0.05))
	assert_true(MinimapLogic.needs_redraw(Vector2.ZERO, 0.0, Vector2(4, 0), 0.0, 3.0, 0.05))
	assert_true(MinimapLogic.needs_redraw(Vector2.ZERO, 0.0, Vector2.ZERO, 0.2, 3.0, 0.05))
