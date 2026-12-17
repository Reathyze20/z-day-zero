extends "res://tests/test_case.gd"

const Stamina := preload("res://scripts/player/stamina.gd")


## Pravidlo 61: sprint čerpá 15/s (z plné asi 7 s).
func test_sprint_drains_15_per_second() -> void:
	var state := Stamina.initial()
	state = Stamina.step(state, Stamina.Mode.SPRINT, 1.0)
	assert_almost_eq(state["value"], 85.0)


## Pravidla 58 a 61: po vyčerpání sprintem držený sprint je unavený běh (bez čerpání i obnovy);
## chůze vydýchá po prodlevě 0,5 s a na 15 se sprint odemkne.
func test_sprint_is_locked_after_exhaustion_until_stamina_reaches_unlock() -> void:
	var state := Stamina.initial()
	state = Stamina.step(state, Stamina.Mode.SPRINT, 7.0)  # 100 - 105 → 0, vyčerpání
	assert_true(state["exhausted"])
	state = Stamina.step(state, Stamina.Mode.SPRINT, 3.0)
	assert_almost_eq(state["value"], 0.0, 0.0001, "vyčerpaný sprint nečerpá ani nedoplňuje")
	state = Stamina.step(state, Stamina.Mode.WALK, 1.0)  # prodleva už uběhla v unaveném běhu: 1 s × 15
	assert_almost_eq(state["value"], 15.0, 0.0001)
	state = Stamina.step(state, Stamina.Mode.SPRINT, 0.5)
	assert_almost_eq(state["value"], 7.5, 0.0001, "po odemčení sprint vybíjí")


func test_sneaking_drains_3_per_second_and_never_regenerates() -> void:
	var state := Stamina.initial()
	state = Stamina.step(state, Stamina.Mode.SPRINT, 1.0)  # 85
	state = Stamina.step(state, Stamina.Mode.SNEAK, 3.0)  # -9, žádná obnova
	assert_almost_eq(state["value"], 76.0)


func test_sneaking_is_locked_after_exhaustion_until_stamina_reaches_unlock() -> void:
	var state := Stamina.initial()
	state = Stamina.step(state, Stamina.Mode.SNEAK, 34.0)  # 100 - 102 → 0, zámek
	# Držené plížení se při zámku chová jako chůze a obnovuje: 1 s × 15 = 15.
	assert_eq(Stamina.effective_mode(state, Stamina.Mode.SNEAK), Stamina.Mode.WALK)
	state = Stamina.step(state, Stamina.Mode.SNEAK, 1.0)
	assert_almost_eq(state["value"], 15.0, 0.0001, "zamčené plížení musí obnovovat")
	state = Stamina.step(state, Stamina.Mode.SNEAK, 1.0)
	assert_almost_eq(state["value"], 12.0, 0.0001, "po odemčení plížení zase ubírá")


## Pravidlo 61: obnova 15/s až po prodlevě 0,5 s.
func test_walking_regenerates_15_per_second_after_half_second_delay() -> void:
	var state := Stamina.initial()
	state = Stamina.step(state, Stamina.Mode.SPRINT, 1.0)  # 85
	state = Stamina.step(state, Stamina.Mode.WALK, 0.5)  # prodleva, stále 85
	assert_almost_eq(state["value"], 85.0)
	state = Stamina.step(state, Stamina.Mode.WALK, 0.5)  # +7,5
	assert_almost_eq(state["value"], 92.5)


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
	# Zamčená stamina nestačí ani na levný úder, dokud neodemkne (15).
	state["value"] = 12.0
	assert_true(not Stamina.can_afford(state, 6.0), "zamčená")


## Tělo a útěk, pravidlo 3: běh čerpá 2/s a výdrž se během něj nedoplňuje (ani po prodlevě).
func test_run_drains_2_per_second_without_regen() -> void:
	var state := Stamina.initial()
	state = Stamina.step(state, Stamina.Mode.SPRINT, 1.0)  # 85, prodleva 0,5 s
	state = Stamina.step(state, Stamina.Mode.RUN, 5.0)  # -10, žádná obnova
	assert_almost_eq(state["value"], 75.0)


## Pravidlo 58 (nahrazuje 5): na nule je z běhu unavený běh, chůze vydýchá do `unlock_at`.
func test_run_is_tired_after_exhaustion_until_unlock() -> void:
	var state := Stamina.initial()
	state = Stamina.step(state, Stamina.Mode.RUN, 50.0)  # 100 - 100 → 0, vyčerpání
	assert_true(state["exhausted"], "běh vyčerpal")
	assert_eq(Stamina.effective_mode(state, Stamina.Mode.RUN), Stamina.Mode.TIRED_RUN)
	state = Stamina.step(state, Stamina.Mode.WALK, 1.0)  # hned obnova 1 × 15 (prodleva po běhu není)
	assert_almost_eq(state["value"], 15.0, 0.0001)
	assert_eq(Stamina.effective_mode(state, Stamina.Mode.RUN), Stamina.Mode.RUN, "na 15 odemčeno")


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
	assert_eq(Stamina.effective_mode(state, Stamina.Mode.SPRINT), Stamina.Mode.TIRED_RUN, "pod 50 sprint nejde")
	assert_almost_eq(Stamina.step(state, Stamina.Mode.SPRINT, 1.0, p)["value"], 40.0, 0.0001,
		"unavený běh nečerpá")


## Pravidlo 58: vyčerpaný hráč místo běhu i sprintu běží unaveně; výdrž se nečerpá ani nedoplňuje,
## dokud nepřejde do chůze nebo nezastaví. Vyčerpání trvá do `unlock_at`.
func test_exhausted_run_or_sprint_is_tired_run_without_drain_or_regen() -> void:
	var state := Stamina.initial()
	state["value"] = 0.0
	state["exhausted"] = true
	assert_eq(Stamina.effective_mode(state, Stamina.Mode.RUN), Stamina.Mode.TIRED_RUN)
	assert_eq(Stamina.effective_mode(state, Stamina.Mode.SPRINT), Stamina.Mode.TIRED_RUN, "vyčerpaný nesprintuje")
	state = Stamina.step(state, Stamina.Mode.SPRINT, 5.0)
	assert_almost_eq(state["value"], 0.0, 0.0001, "unavený běh nedoplňuje")
	assert_true(state["exhausted"], "pořád vyčerpaný")
	state = Stamina.step(state, Stamina.Mode.WALK, 1.0)  # bez prodlevy: 1 s × 15
	assert_almost_eq(state["value"], 15.0, 0.0001, "chůze vydýchá")
	assert_true(not state["exhausted"], "na 15 (unlock_at) vyčerpání končí")
	assert_eq(Stamina.effective_mode(state, Stamina.Mode.SPRINT), Stamina.Mode.SPRINT)
