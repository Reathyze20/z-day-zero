extends "res://tests/test_case.gd"
## Pohyb hráče podle čtyř zrychlení (Tělo a útěk, pravidlo 70) a ořez rychlosti po akci (71).
## Cíle časů a drah jsou z kapitoly 7 specifikace `docs/design/telo_a_utek.md`.

const Motion := preload("res://scripts/player/player_motion.gd")

const DT: float = 1.0 / 60.0
const WALK: float = 3.5
const RUN: float = 4.5
const SPRINT: float = 6.5


func _p() -> Dictionary:
	return Motion.params(60.0, 20.0, 45.0, 70.0)


## Za kolik sekund dosáhne rychlost ve směru `dir` hodnoty `reach` (nebo -1 po 2 s).
func _time_to(start: Vector3, dir: Vector3, target: float, reach: float) -> float:
	var v := start
	var t := 0.0
	while t < 2.0:
		v = Motion.accel_step(v, dir * target, WALK, _p(), DT)
		t += DT
		if v.dot(dir) >= reach - 0.0001:
			return t
	return -1.0


func test_from_rest_reaches_walk_in_about_six_hundredths() -> void:
	var t := _time_to(Vector3.ZERO, Vector3(0, 0, -1), SPRINT, WALK)
	assert_true(t > 0.0 and t <= 0.075, "chůze za %s s" % t)


func test_from_rest_to_ninety_percent_run_and_sprint_meets_chapter_seven() -> void:
	var run := _time_to(Vector3.ZERO, Vector3(1, 0, 0), RUN, 0.9 * RUN)
	var sprint := _time_to(Vector3.ZERO, Vector3(1, 0, 0), SPRINT, 0.9 * SPRINT)
	assert_true(run > 0.0 and run <= 0.15, "90 %% běhu za %s s" % run)
	assert_true(sprint > 0.0 and sprint <= 0.25, "90 %% sprintu za %s s" % sprint)
	# Sprint naskočí znatelně později než chůze (zrychlení nad chůzí je mírnější).
	assert_true(sprint > 0.15, "sprint nemá být skokový: %s s" % sprint)


func test_braking_from_sprint_after_release_stops_within_half_metre() -> void:
	var v := Vector3(0, 0, -SPRINT)
	var dist := 0.0
	var t := 0.0
	while v.length() > 0.0001 and t < 2.0:
		v = Motion.accel_step(v, Vector3.ZERO, WALK, _p(), DT)
		dist += v.length() * DT
		t += DT
	assert_true(dist >= 0.3 and dist <= 0.7, "brzdná dráha %s m" % dist)
	assert_true(t <= 0.17, "zastavení za %s s" % t)


func test_reverse_from_sprint_reaches_ninety_percent_within_quarter_second() -> void:
	var t := _time_to(Vector3(0, 0, -SPRINT), Vector3(0, 0, 1), SPRINT, 0.9 * SPRINT)
	assert_true(t > 0.0 and t <= 0.25, "obrat o 180° za %s s" % t)


func test_turn_sheds_sideways_speed_at_reverse_accel_and_keeps_new_direction_building() -> void:
	# Ze sprintu po X zatočí po Z: kolmá složka po jednom snímku klesne o reverse_accel × dt.
	var v := Motion.accel_step(Vector3(SPRINT, 0, 0), Vector3(0, 0, SPRINT), WALK, _p(), DT)
	assert_almost_eq(v.x, SPRINT - 70.0 * DT, 0.0001)
	assert_almost_eq(v.z, 60.0 * DT, 0.0001)


func test_slowing_to_lower_mode_uses_decel_and_ignores_vertical() -> void:
	var v := Motion.accel_step(Vector3(SPRINT, -3.0, 0), Vector3(RUN, 5.0, 0), WALK, _p(), DT)
	assert_almost_eq(v.x, SPRINT - 45.0 * DT, 0.0001)
	assert_almost_eq(v.y, 0.0, 0.0001)


func test_first_frame_already_moves() -> void:
	var v := Motion.accel_step(Vector3.ZERO, Vector3(0, 0, -SPRINT), WALK, _p(), DT)
	assert_true(v.length() > 0.5, "první snímek %s m/s" % v.length())


func test_vault_exit_speed_never_exceeds_target_of_held_mode() -> void:
	# Pravidlo 71: sprint před skokem, po dopadu drží jen chůzi → vystoupí rychlostí chůze.
	assert_almost_eq(Motion.exit_speed(SPRINT, WALK), WALK)
	# Pomalejší než cíl: rychlost nepřidá.
	assert_almost_eq(Motion.exit_speed(2.0, SPRINT), 2.0)
	# Bez směru po dopadu (cíl 0) zůstane stát.
	assert_almost_eq(Motion.exit_speed(SPRINT, 0.0), 0.0)
