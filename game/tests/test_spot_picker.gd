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


func _house(type: String, x0: float, y0: float, x1: float, y1: float) -> Dictionary:
	return {"type": type, "ring": PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)])}


func test_dog_falls_back_to_yard_of_house_near_route() -> void:
	var plan := _plan([])
	plan["buildings"] = [_house("rodinny_dum", 90, 4, 110, 14)]
	var dogs: Array = SpotPicker.pick(plan)["dog"]
	assert_eq(dogs.size(), 1, "bez plotu se pes postaví ke dvoru domu")
	var p: Vector2 = dogs[0]["pos"]
	assert_true(p.y < 4.0 and p.y >= 4.0 - 2.0, "pes je 1,2 až 2 m od zdi na straně trasy: %s" % p)
	assert_true(absf(p.y) <= SpotPicker.YARD_MAX_FROM_ROUTE, "dosah štěkání")
	assert_true(absf(p.y) >= SpotPicker.YARD_MIN_FROM_ROUTE, "pes nestojí na trase")


func test_dog_yard_ignores_panelak_and_far_houses() -> void:
	var plan := _plan([])
	plan["buildings"] = [_house("panelak", 90, 4, 110, 14), _house("rodinny_dum", 90, 40, 110, 50)]
	assert_eq((SpotPicker.pick(plan)["dog"] as Array).size(), 0)


func test_dog_yard_stays_off_roads_and_other_buildings() -> void:
	var plan := _plan([])
	plan["buildings"] = [_house("rodinny_dum", 90, 4, 110, 14), _house("jina", 85, -2, 115, 3.0)]
	plan["streets"] = [{"pts": PackedVector2Array([Vector2(80, 16), Vector2(120, 16)]), "w": 6.0, "cls": "residential"}]
	var dogs: Array = SpotPicker.pick(plan)["dog"]
	for dog: Dictionary in dogs:
		var p: Vector2 = dog["pos"]
		for b: Dictionary in plan["buildings"]:
			assert_true(not Geometry2D.is_point_in_polygon(p, b["ring"]), "pes není v budově")
		assert_true(absf(p.y - 16.0) >= 3.0, "pes není na silnici")


func test_fence_beats_yard() -> void:
	var plan := _plan([_fence(100, 8)])
	plan["buildings"] = [_house("rodinny_dum", 140, 4, 160, 14)]
	var dogs: Array = SpotPicker.pick(plan)["dog"]
	assert_eq(dogs.size(), 1)
	assert_true((dogs[0]["pos"] as Vector2).x < 120.0, "bere se pes za plotem")


func test_dog_yard_is_deterministic_and_follows_real_route() -> void:
	var plan := _plan([])
	plan["buildings"] = [_house("rodinny_dum", 90, 4, 110, 14), _house("rodinny_dum", 90, 54, 110, 64)]
	plan["routes"] = [PackedVector2Array([Vector2(0, 0), Vector2(100, 50), Vector2(200, 0)])]
	var first := SpotPicker.pick(plan)
	assert_eq(str(first), str(SpotPicker.pick(plan.duplicate(true))))
	var dogs: Array = first["dog"]
	assert_eq(dogs.size(), 1)
	assert_true((dogs[0]["pos"] as Vector2).y > 40.0, "pes je u domu na skutečné trase, ne u úsečky start-domov")
