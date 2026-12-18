extends "res://tests/test_case.gd"

const SpotPicker := preload("res://scripts/world/spot_picker.gd")


func _car(x: float, y: float) -> Dictionary:
	return {"kind": &"car", "pos": Vector2(x, y), "dir": Vector2.RIGHT, "yaw": 0.0, "length": 4.2, "thickness": 1.8,
		"height": 1.5}


func _fence(x: float, y: float) -> Dictionary:
	return {"kind": &"fence", "pos": Vector2(x, y), "dir": Vector2.RIGHT, "yaw": 0.0, "length": 8.0, "thickness": 0.2,
		"height": 1.0}


func _plan(boxes: Array) -> Dictionary:
	return {"start": Vector2(0, 0), "home": Vector2(200, 0), "boxes": boxes, "buildings": []}


func test_alarm_cars_skip_start_and_far_from_route() -> void:
	var picks := SpotPicker.pick(_plan([_car(5, 2), _car(100, 40), _car(100, 3)]))
	var alarms: Array = picks["alarm"]
	assert_eq(alarms.size(), 1, "u startu a daleko od trasy se auto nebere")
	assert_eq((alarms[0]["pos"] as Vector2), Vector2(100, 3))


func test_alarm_picks_at_most_two_spaced_cars() -> void:
	var picks := SpotPicker.pick(_plan([_car(80, 2), _car(85, 2), _car(140, 2), _car(150, 2)]))
	var alarms: Array = picks["alarm"]
	assert_eq(alarms.size(), 2)
	assert_true((alarms[0]["pos"] as Vector2).distance_to(alarms[1]["pos"]) >= SpotPicker.ALARM_SPACING)


func test_dog_stands_behind_fence_away_from_route() -> void:
	var picks := SpotPicker.pick(_plan([_fence(100, 8)]))
	var dogs: Array = picks["dog"]
	assert_eq(dogs.size(), 1)
	var p: Vector2 = dogs[0]["pos"]
	assert_true(p.y > 8.0, "pes je na druhé straně plotu než trasa (y = 0)")
	assert_true(p.y < 12.0)


func test_dog_not_inside_building() -> void:
	var plan := _plan([_fence(100, 8)])
	plan["buildings"] = [{"ring": PackedVector2Array([Vector2(90, 9), Vector2(110, 9), Vector2(110, 20), Vector2(90, 20)])}]
	assert_eq((SpotPicker.pick(plan)["dog"] as Array).size(), 0)


func test_pick_without_home_is_empty() -> void:
	var plan := _plan([_car(100, 2)])
	plan.erase("home")
	assert_eq((SpotPicker.pick(plan)["alarm"] as Array).size(), 0)


func test_pick_is_deterministic() -> void:
	var plan := _plan([_car(120, 2), _car(80, 3), _fence(60, 6), _fence(150, -7)])
	assert_eq(str(SpotPicker.pick(plan)), str(SpotPicker.pick(plan.duplicate(true))))
