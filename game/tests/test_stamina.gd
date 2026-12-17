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


## Úder (0.0.3d, pravidlo 14): stojí staminu a nastaví prodlevu obnovy jako sprint.
func test_spend_takes_cost_and_sets_regen_delay() -> void:
	var state := Stamina.spend(Stamina.initial(), 19.4)
	assert_almost_eq(state["value"], 80.6, 0.0001)
	assert_almost_eq(state["delay"], Stamina.REGEN_DELAY)
	assert_true(not state["exhausted"], "zbývá dost, nezamyká")
	assert_true(Stamina.can_afford(state, 80.6), "přesně na nulu ještě stačí")
	assert_true(not Stamina.can_afford(state, 81.0))


## Unavený úder: když stamina nestačí (nebo je zamčená), klesne na 0 a zamkne se jako po sprintu.
func test_spend_without_enough_stamina_empties_and_locks() -> void:
	var state := Stamina.initial()
	state["value"] = 5.0
	state = Stamina.spend(state, 10.0)
	assert_almost_eq(state["value"], 0.0)
	assert_true(state["exhausted"], "zámek jako po sprintu")
	assert_almost_eq(state["delay"], Stamina.REGEN_DELAY)
	# Zamčená stamina nestačí ani na levný úder, dokud neodemkne (30).
	state["value"] = 25.0
	assert_true(not Stamina.can_afford(state, 6.0), "zamčená")


## Tělo a útěk, pravidlo 3: běh čerpá 2/s a výdrž se během něj nedoplňuje (ani po prodlevě).
func test_run_drains_2_per_second_without_regen() -> void:
	var state := Stamina.initial()
	state = Stamina.step(state, Stamina.Mode.SPRINT, 1.0)  # 75, prodleva 1 s
	state = Stamina.step(state, Stamina.Mode.RUN, 5.0)  # -10, žádná obnova
	assert_almost_eq(state["value"], 65.0)


## Pravidlo 5: na nule běh přejde do chůze a obnovuje, dokud výdrž nedosáhne zámku (30).
func test_run_is_locked_after_exhaustion_until_unlock() -> void:
	var state := Stamina.initial()
	state = Stamina.step(state, Stamina.Mode.RUN, 50.0)  # 100 - 100 → 0, zámek
	assert_true(state["exhausted"], "běh vyčerpal")
	assert_eq(Stamina.effective_mode(state, Stamina.Mode.RUN), Stamina.Mode.WALK)
	state = Stamina.step(state, Stamina.Mode.RUN, 2.0)  # chůze: hned obnova 2 × 15 (prodleva už uběhla)
	assert_almost_eq(state["value"], 30.0, 0.0001, "zamčený běh obnovuje jako chůze")
	assert_eq(Stamina.effective_mode(state, Stamina.Mode.RUN), Stamina.Mode.RUN, "na 30 odemčeno")


## Pravidlo 4: čísla jdou z `params` (laditelné hodnoty hráče), ne z konstant.
func test_step_uses_tunable_params() -> void:
	var p := Stamina.params(4.0, 30.0, 10.0, 0.5, 50.0)
	var state := Stamina.step(Stamina.initial(), Stamina.Mode.RUN, 1.0, p)
	assert_almost_eq(state["value"], 96.0)
	state = Stamina.step(state, Stamina.Mode.SPRINT, 1.0, p)
	assert_almost_eq(state["value"], 66.0)
	assert_almost_eq(state["delay"], 0.5)
	state = Stamina.step(state, Stamina.Mode.WALK, 1.5, p)  # 0.5 s prodleva + 1 s × 10
	assert_almost_eq(state["value"], 76.0)
	state["value"] = 0.0
	state["exhausted"] = true
	state = Stamina.step(state, Stamina.Mode.WALK, 4.0, p)  # zamčeno, 40 < 50
	assert_true(Stamina.step(state, Stamina.Mode.SPRINT, 0.01, p)["value"] > 40.0, "pod 50 sprint nečerpá")
