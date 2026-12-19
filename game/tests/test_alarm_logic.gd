extends "res://tests/test_case.gd"

const AlarmLogic := preload("res://scripts/world/alarm_logic.gd")


func test_alarm_starts_only_once() -> void:
	var a := AlarmLogic.new()
	assert_eq(a.phase, AlarmLogic.Phase.IDLE)
	assert_true(a.start(), "první spuštění projde")
	assert_eq(a.phase, AlarmLogic.Phase.RINGING)
	assert_true(not a.start(), "houkající alarm se nespustí znovu")


func test_alarm_pulses_every_pulse_for_alarm_time() -> void:
	var a := AlarmLogic.new()
	a.start()
	var pulses := 0
	# 25 s po 0,1 s: pulsy v 0, 2, 4, ... 24 s = 13.
	for i in 250:
		pulses += a.tick(0.1, 25.0, 2.0)
	assert_eq(pulses, 13)
	assert_eq(a.phase, AlarmLogic.Phase.DEAD)


func test_alarm_dead_battery_never_rings_again() -> void:
	var a := AlarmLogic.new()
	a.start()
	for i in 300:
		a.tick(0.1, 25.0, 2.0)
	assert_eq(a.phase, AlarmLogic.Phase.DEAD)
	assert_eq(a.tick(10.0, 25.0, 2.0), 0)
	assert_true(not a.start(), "vybitá baterie se nespustí")


func test_alarm_idle_makes_no_pulses() -> void:
	var a := AlarmLogic.new()
	assert_eq(a.tick(5.0, 25.0, 2.0), 0)


func test_alarm_big_step_counts_all_pulses_once() -> void:
	var a := AlarmLogic.new()
	a.start()
	assert_eq(a.tick(5.0, 25.0, 2.0), 3, "0, 2 a 4 s")
	assert_eq(a.tick(100.0, 25.0, 2.0), 10, "6 až 24 s a konec")
	assert_eq(a.phase, AlarmLogic.Phase.DEAD)


func test_alarm_triggers_inside_radius_only() -> void:
	assert_true(AlarmLogic.triggers(1.4, 1.5))
	assert_true(AlarmLogic.triggers(1.5, 1.5))
	assert_true(not AlarmLogic.triggers(1.6, 1.5))


func test_distance_to_box_edge_and_inside() -> void:
	var half := Vector2(2.1, 0.9)
	assert_almost_eq(AlarmLogic.distance_to_box(Vector2(0.0, 0.0), half), 0.0, 0.0001, "uvnitř")
	assert_almost_eq(AlarmLogic.distance_to_box(Vector2(0.0, 2.4), half), 1.5, 0.0001, "bok")
	assert_almost_eq(AlarmLogic.distance_to_box(Vector2(5.1, 0.9), half), 3.0, 0.0001, "čelo")
	assert_almost_eq(AlarmLogic.distance_to_box(Vector2(5.1, 4.9), half), 5.0, 0.0001, "roh")


## Pravidlo 27 a 15: hluk okolí jde bez zdroje (null), což zombie čte jako WORLD, a ten CHASE nespustí.
func test_world_noise_is_world_kind_and_never_starts_chase() -> void:
	var brain := preload("res://scripts/zombie/zombie_brain.gd")
	var listener := Node.new()
	var kind: int = brain.noise_source_kind(null, listener)
	listener.free()
	assert_eq(kind, brain.NoiseSource.WORLD)
	assert_true(not brain.step_starts_chase(kind, true, false, 0.0, 10.0))
