extends "res://tests/test_case.gd"

const Civ := preload("res://scripts/start/civilian_logic.gd")


func test_phase_follows_zone_state() -> void:
	assert_eq(Civ.phase_for_state(0), Civ.Phase.CALM)
	assert_eq(Civ.phase_for_state(1), Civ.Phase.NERVOUS)
	assert_eq(Civ.phase_for_state(2), Civ.Phase.CHAOS)
	assert_eq(Civ.phase_for_state(3), Civ.Phase.CHAOS, "padlá zóna je pořád chaos")


func test_phase_only_escalates() -> void:
	assert_eq(Civ.escalate(Civ.Phase.CHAOS, 0), Civ.Phase.CHAOS)
	assert_eq(Civ.escalate(Civ.Phase.CALM, 1), Civ.Phase.NERVOUS)


func test_speed_by_phase() -> void:
	assert_almost_eq(Civ.speed_for(Civ.Phase.CALM, 1.3, 4.5), 1.3)
	assert_almost_eq(Civ.speed_for(Civ.Phase.NERVOUS, 1.3, 4.5), 1.95)
	assert_almost_eq(Civ.speed_for(Civ.Phase.CHAOS, 1.3, 4.5), 4.5)


func test_street_points_within_ring() -> void:
	var street := PackedVector2Array([Vector2(-100, 0), Vector2(100, 0)])
	var pts := Civ.street_points([street], Vector2.ZERO, 30.0, 60.0)
	assert_true(not pts.is_empty())
	for p in pts:
		assert_true(p.length() >= 30.0 and p.length() <= 60.0, "okruh 30–60 m")


func test_pick_waypoint_skips_current_spot() -> void:
	var pts: Array[Vector2] = [Vector2(0, 0), Vector2(10, 0)]
	assert_eq(Civ.pick_waypoint(pts, Vector2(0, 0), 0.0), Vector2(10, 0))
	assert_eq(Civ.pick_waypoint([] as Array[Vector2], Vector2(1, 1), 0.5), Vector2(1, 1))


func test_away_waypoint_prefers_far_from_source() -> void:
	var pts: Array[Vector2] = [Vector2(-10, 0), Vector2(10, 0)]
	assert_eq(Civ.away_waypoint(pts, Vector2(0, 0), Vector2(-30, 0)), Vector2(10, 0))
	assert_eq(Civ.away_dir(Vector2(5, 0), Vector2(5, 0)), Vector2.RIGHT)


func test_nearest_door_excludes_home() -> void:
	var doors: Array = [{"pos": Vector2(1, 0), "building": 7}, {"pos": Vector2(20, 0), "building": 8}]
	assert_eq(Civ.nearest_door(doors, Vector2.ZERO, 7), Vector2(20, 0))
	assert_eq(Civ.nearest_door(doors, Vector2.ZERO, -1), Vector2(1, 0))
	assert_eq(Civ.nearest_door([], Vector2.ZERO, -1), Vector2.INF)


func test_vanish_after_five_unseen_seconds() -> void:
	assert_true(not Civ.should_vanish(4.9))
	assert_true(Civ.should_vanish(5.0))
