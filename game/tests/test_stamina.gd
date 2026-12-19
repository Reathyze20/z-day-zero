extends "res://tests/test_case.gd"

const Stamina := preload("res://scripts/player/stamina.gd")
const Ring := preload("res://scripts/player/stamina_ring_logic.gd")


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


## Pravidlo 59: oblouk výdrže je vidět, když výdrž není plná, a zmizí 1 s po naplnění.
func test_ring_shows_when_not_full_and_hides_one_second_after_full() -> void:
	var ring := Ring.initial()
	assert_true(not Ring.is_visible(ring), "na startu je výdrž plná, oblouk skrytý")
	ring = Ring.step(ring, 99.0, Stamina.MAX_VALUE, 0.1)
	assert_true(Ring.is_visible(ring), "výdrž není plná")
	ring = Ring.step(ring, 100.0, Stamina.MAX_VALUE, 0.9)
	assert_true(Ring.is_visible(ring), "plná teprve 0,9 s")
	ring = Ring.step(ring, 100.0, Stamina.MAX_VALUE, 0.2)
	assert_true(not Ring.is_visible(ring), "plná 1,1 s: skrytý")
	ring = Ring.step(ring, 95.0, Stamina.MAX_VALUE, 0.016)
	assert_true(Ring.is_visible(ring), "po výdaji hned zase vidět")


## Pravidlo 59: bílá, pod 30 % oranžová, vyčerpaný červená a pomalu bliká.
func test_ring_color_by_fraction_and_exhaustion() -> void:
	var white := Ring.color(0.5, false, 0.0)
	var orange := Ring.color(0.29, false, 0.0)
	var red := Ring.color(0.1, true, 0.0)
	assert_eq(Ring.color(0.3, false, 0.0), white, "na 30 % ještě bílá")
	assert_true(white.r > 0.9 and white.g > 0.9 and white.b > 0.9, "bílá")
	assert_true(orange.r > 0.9 and orange.g > 0.3 and orange.g < 0.75 and orange.b < 0.3, "oranžová")
	assert_true(red.r > 0.9 and red.g < 0.3 and red.b < 0.3, "červená")
	assert_eq(Ring.color(0.9, false, 0.4), white, "bílá nebliká")
	var alphas: Array[float] = []
	for i in 9:
		alphas.append(Ring.color(0.0, true, i * 0.1).a)
	assert_true(alphas.max() - alphas.min() > 0.3, "vyčerpaný bliká: %s" % [alphas])
	assert_true(Ring.BLINK_HZ <= 2.0, "blikání je pomalé")


## Pravidlo 65: Shift u vyčerpaného hráče oblouk jednou pulzne (zvětší se a vrátí).
func test_ring_pulse_grows_and_returns() -> void:
	assert_almost_eq(Ring.pulse_scale(INF), 1.0)
	assert_almost_eq(Ring.pulse_scale(0.0), 1.0, 0.0001)
	assert_almost_eq(Ring.pulse_scale(Ring.PULSE_TIME * 0.5), Ring.PULSE_SCALE, 0.0001)
	assert_almost_eq(Ring.pulse_scale(Ring.PULSE_TIME), 1.0, 0.0001)
	assert_true(Ring.PULSE_SCALE > 1.1, "pulz je vidět")
