extends "res://tests/test_case.gd"
## Agregát (0.0.9b P1, proud_a_voda.md pravidla 21–29).

const Gen := preload("res://scripts/spread/generator_logic.gd")


func _fueled() -> Dictionary:
	return Gen.refuel(Gen.new_state(), Gen.default_params())


func test_empty_press_denies_and_stays_empty() -> void:
	var r := Gen.press(Gen.new_state(), Gen.default_params())
	assert_true(bool(r["deny"]), "bez paliva gesto nejde")
	assert_eq(int(r["state"]["mode"]), Gen.Mode.EMPTY)


func test_refuel_makes_off_and_press_starts() -> void:
	var st := _fueled()
	assert_eq(int(st["mode"]), Gen.Mode.OFF)
	assert_almost_eq(float(st["fuel"]), 240.0)
	var r := Gen.press(st, Gen.default_params())
	assert_eq(int(r["state"]["mode"]), Gen.Mode.STARTING)
	assert_eq(String(r["event"]), Gen.EV_STARTED)


func test_starting_becomes_running_after_start_time_and_only_then_powers() -> void:
	var p := Gen.default_params()
	var st: Dictionary = Gen.press(_fueled(), p)["state"]
	st = Gen.step(st, 1.0, p)["state"]
	assert_false_powers(st)
	st = Gen.step(st, 1.1, p)["state"]
	assert_true(Gen.powers(st), "po rozběhu napájí")


func assert_false_powers(st: Dictionary) -> void:
	assert_true(not Gen.powers(st), "rozběh ještě nenapájí")


func test_press_during_start_stops_immediately() -> void:
	var p := Gen.default_params()
	var st: Dictionary = Gen.press(_fueled(), p)["state"]
	var r := Gen.press(st, p)
	assert_eq(int(r["state"]["mode"]), Gen.Mode.OFF)
	assert_almost_eq(float(r["state"]["stop_left"]), 0.5)


func test_no_pulse_when_off_or_empty() -> void:
	var p := Gen.default_params()
	assert_eq((Gen.step(Gen.new_state(), 30.0, p)["events"] as Array).size(), 0, "EMPTY")
	assert_eq((Gen.step(_fueled(), 30.0, p)["events"] as Array).size(), 0, "OFF")


func test_running_pulses_and_burns_fuel() -> void:
	var p := Gen.default_params()
	var st: Dictionary = Gen.press(_fueled(), p)["state"]
	st = Gen.step(st, 2.0, p)["state"]
	var pulses := 0
	for i in 13:
		var r := Gen.step(st, 0.1, p)
		st = r["state"]
		pulses += (r["events"] as Array).count(Gen.EV_PULSE)
	assert_eq(pulses, 1, "jeden puls za 1,2 s")
	assert_almost_eq(float(st["fuel"]), 238.7, 0.001)


func test_fuel_runs_out() -> void:
	var p := Gen.default_params()
	var st: Dictionary = Gen.press(_fueled(), p)["state"]
	st["fuel"] = 1.0
	st = Gen.step(st, 2.0, p)["state"]
	var r := Gen.step(st, 1.5, p)
	assert_eq(int(r["state"]["mode"]), Gen.Mode.EMPTY)
	assert_true((r["events"] as Array).has(Gen.EV_RAN_OUT))


func test_off_burns_no_fuel() -> void:
	var st := Gen.step(_fueled(), 60.0, Gen.default_params())["state"] as Dictionary
	assert_almost_eq(float(st["fuel"]), 240.0)


func test_cannot_refuel_full_tank() -> void:
	var p := Gen.default_params()
	assert_true(not Gen.can_refuel(_fueled(), p))
	assert_true(Gen.can_refuel(Gen.new_state(), p))


func test_spot_is_inside_rect_and_not_next_to_door() -> void:
	var rect := Rect2(0.0, 0.0, 10.0, 8.0)
	var door := Vector2(0.0, 0.0)
	for s in 12:
		var at := Gen.spot(rect, door, s)
		assert_true(rect.has_point(at), "uvnitř")
		assert_true(at.distance_to(door) > 3.0, "ne u dveří")
	assert_eq(Gen.spot(rect, door, 5), Gen.spot(rect, door, 5), "deterministické")
