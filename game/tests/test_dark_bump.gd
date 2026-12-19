extends "res://tests/test_case.gd"
## Náraz ve tmě (0.0.9b, proud_a_voda.md pravidla 42–45).

const DarkBump := preload("res://scripts/player/dark_bump.gd")
const Stamina := preload("res://scripts/player/stamina.gd")

const MIN_SPEED: float = 3.0
const FEEL: float = 50.0


func test_no_bump_when_not_dark() -> void:
	assert_true(not DarkBump.should_bump(false, Stamina.Mode.RUN, 4.5, 0.0, MIN_SPEED, FEEL), "ve světle se nenaráží")


func test_running_into_prop_in_dark_bumps_even_when_looking_at_it() -> void:
	for mode: int in [Stamina.Mode.RUN, Stamina.Mode.SPRINT, Stamina.Mode.TIRED_RUN]:
		assert_true(DarkBump.should_bump(true, mode, 4.0, 0.0, MIN_SPEED, FEEL), "běh vždy")


func test_walking_bumps_only_into_prop_outside_feel_cone() -> void:
	assert_true(DarkBump.should_bump(true, Stamina.Mode.WALK, 3.5, 90.0, MIN_SPEED, FEEL), "jde, kam se nedívá")
	assert_true(not DarkBump.should_bump(true, Stamina.Mode.WALK, 3.5, 20.0, MIN_SPEED, FEEL), "dívá se na věc")
	assert_true(not DarkBump.should_bump(true, Stamina.Mode.WALK, 3.5, 50.0, MIN_SPEED, FEEL), "hrana kuželu je bezpečná")


func test_sneak_and_slow_contact_never_bump() -> void:
	assert_true(not DarkBump.should_bump(true, Stamina.Mode.SNEAK, 1.6, 180.0, MIN_SPEED, FEEL), "plížení")
	assert_true(not DarkBump.should_bump(true, Stamina.Mode.RUN, 2.0, 180.0, MIN_SPEED, FEEL), "opření pomalu")
	assert_true(not DarkBump.should_bump(true, Stamina.Mode.IDLE, 0.0, 180.0, MIN_SPEED, FEEL), "stání")


func test_is_dark_needs_indoors_deep_night_and_no_light() -> void:
	assert_true(DarkBump.is_dark(true, 0.8, 0.5, false), "tma")
	assert_true(not DarkBump.is_dark(false, 0.8, 0.5, false), "venku")
	assert_true(not DarkBump.is_dark(true, 0.3, 0.5, false), "soumrak")
	assert_true(not DarkBump.is_dark(true, 0.8, 0.5, true), "ve světle")
	assert_true(DarkBump.is_dark(true, 0.5, 0.5, false), "hranice n")


func test_angle_to_view_uses_yaw_zero_as_minus_z() -> void:
	var from := Vector3.ZERO
	assert_almost_eq(DarkBump.angle_to_view_deg(0.0, from, Vector3(0, 0, -2)), 0.0)
	assert_almost_eq(DarkBump.angle_to_view_deg(0.0, from, Vector3(2, 0, 0)), 90.0)
	assert_almost_eq(DarkBump.angle_to_view_deg(PI * 0.5, from, Vector3(0, 0, -2)), 90.0)
	assert_almost_eq(DarkBump.angle_to_view_deg(0.0, from, Vector3(0, 0, 2)), 180.0)


func test_cooldowns_tick_down_and_expire() -> void:
	var cd := {1: 1.5, 2: 0.1}
	cd = DarkBump.tick_cooldowns(cd, 0.2)
	assert_true(cd.has(1) and not cd.has(2), "druhá vypršela")
	assert_almost_eq(float(cd[1]), 1.3)
