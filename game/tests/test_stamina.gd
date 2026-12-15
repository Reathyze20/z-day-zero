extends "res://tests/test_case.gd"

const Stamina := preload("res://scripts/player/stamina.gd")


func test_sprint_drains_25_per_second() -> void:
	var state := Stamina.initial()
	state = Stamina.step(state, Stamina.Mode.SPRINT, 1.0)
	assert_almost_eq(state["value"], 75.0)


func test_sprint_is_locked_after_exhaustion_until_stamina_reaches_30() -> void:
	var state := Stamina.initial()
	state = Stamina.step(state, Stamina.Mode.SPRINT, 4.0)  # 0, zámek
	# Držený sprint se při zámku chová jako chůze: 1 s prodleva + 2 s obnovy = 30.
	state = Stamina.step(state, Stamina.Mode.SPRINT, 3.0)
	assert_almost_eq(state["value"], 30.0, 0.0001, "zamčený sprint nesmí vybíjet")
	# Na 30 se sprint odemkne a zase vybíjí.
	state = Stamina.step(state, Stamina.Mode.SPRINT, 1.0)
	assert_almost_eq(state["value"], 5.0, 0.0001, "po odemčení sprint vybíjí")


func test_sneaking_drains_3_per_second_and_never_regenerates() -> void:
	var state := Stamina.initial()
	state = Stamina.step(state, Stamina.Mode.SPRINT, 1.0)  # 75
	state = Stamina.step(state, Stamina.Mode.SNEAK, 3.0)  # -9, žádná obnova
	assert_almost_eq(state["value"], 66.0)


func test_sneaking_is_locked_after_exhaustion_until_stamina_reaches_30() -> void:
	var state := Stamina.initial()
	state = Stamina.step(state, Stamina.Mode.SNEAK, 34.0)  # 100 - 102 → 0, zámek
	# Držené plížení se při zámku chová jako chůze a obnovuje: 2 s × 15 = 30.
	state = Stamina.step(state, Stamina.Mode.SNEAK, 2.0)
	assert_almost_eq(state["value"], 30.0, 0.0001, "zamčené plížení musí obnovovat")
	state = Stamina.step(state, Stamina.Mode.SNEAK, 1.0)
	assert_almost_eq(state["value"], 27.0, 0.0001, "po odemčení plížení zase ubírá")


func test_walking_regenerates_15_per_second_after_one_second_delay() -> void:
	var state := Stamina.initial()
	state = Stamina.step(state, Stamina.Mode.SPRINT, 1.0)  # 75
	state = Stamina.step(state, Stamina.Mode.WALK, 1.0)  # prodleva, stále 75
	state = Stamina.step(state, Stamina.Mode.WALK, 1.0)  # +15
	assert_almost_eq(state["value"], 90.0)
