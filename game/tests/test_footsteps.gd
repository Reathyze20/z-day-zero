extends "res://tests/test_case.gd"

const Footsteps := preload("res://scripts/player/footsteps.gd")
const Stamina := preload("res://scripts/player/stamina.gd")


func test_walking_steps_every_055_seconds() -> void:
	var result := Footsteps.step(0.0, Stamina.Mode.WALK, 0.5)
	assert_true(not result["stepped"], "po 0,5 s ještě ne")
	result = Footsteps.step(result["timer"], Stamina.Mode.WALK, 0.1)
	assert_true(result["stepped"], "po 0,6 s krok")
	assert_almost_eq(result["timer"], 0.05, 0.0001, "přebytek se přenáší do dalšího kroku")


func test_sprint_steps_every_032_and_sneak_every_08_seconds() -> void:
	assert_true(Footsteps.step(0.0, Stamina.Mode.SPRINT, 0.32)["stepped"], "sprint po 0,32 s")
	assert_true(not Footsteps.step(0.0, Stamina.Mode.SPRINT, 0.3)["stepped"], "sprint po 0,3 s ne")
	assert_true(Footsteps.step(0.0, Stamina.Mode.SNEAK, 0.8)["stepped"], "plížení po 0,8 s")
	assert_true(not Footsteps.step(0.0, Stamina.Mode.SNEAK, 0.7)["stepped"], "plížení po 0,7 s ne")


func test_standing_still_never_steps_and_resets_the_timer() -> void:
	var result := Footsteps.step(0.4, Stamina.Mode.IDLE, 5.0)
	assert_true(not result["stepped"], "ve stoje se nevysílá nic")
	assert_almost_eq(result["timer"], 0.0, 0.0001, "časovač se vynuluje")


func test_noise_radius_by_mode() -> void:
	assert_almost_eq(Footsteps.radius(Stamina.Mode.IDLE), 0.0)
	assert_almost_eq(Footsteps.radius(Stamina.Mode.SNEAK), 2.0)
	assert_almost_eq(Footsteps.radius(Stamina.Mode.WALK), 8.0)
	assert_almost_eq(Footsteps.radius(Stamina.Mode.SPRINT), 18.0)


## BUG-25: poloměr kroku plížení jde ladit (`Player.tune_sneak_step_noise`), ostatní režimy ne.
func test_sneak_radius_is_tunable() -> void:
	assert_almost_eq(Footsteps.radius(Stamina.Mode.SNEAK, 1.3), 1.3)
	assert_almost_eq(Footsteps.radius(Stamina.Mode.WALK, 1.3), 8.0)
	assert_almost_eq(Footsteps.radius(Stamina.Mode.IDLE, 1.3), 0.0)


## Tělo a útěk, pravidlo 2: krok běhu 12 m po 0,42 s; obojí laditelné hráčem.
func test_run_steps_every_042_s_with_12_m_noise() -> void:
	assert_true(Footsteps.step(0.0, Stamina.Mode.RUN, 0.42)["stepped"], "běh po 0,42 s")
	assert_true(not Footsteps.step(0.0, Stamina.Mode.RUN, 0.4)["stepped"], "běh po 0,4 s ne")
	assert_almost_eq(Footsteps.radius(Stamina.Mode.RUN), 12.0)
	assert_true(Footsteps.step(0.0, Stamina.Mode.RUN, 0.36, 0.35)["stepped"], "laditelný interval")
	assert_almost_eq(Footsteps.radius(Stamina.Mode.RUN, 2.0, 10.0), 10.0, 0.0001, "laditelný hluk")


## Tělo a útěk, pravidlo 58: unavený běh dělá kroky stejně hlasitě a často jako běh.
func test_tired_run_steps_like_run() -> void:
	assert_almost_eq(Footsteps.interval(Stamina.Mode.TIRED_RUN, 0.4), 0.4)
	assert_almost_eq(Footsteps.radius(Stamina.Mode.TIRED_RUN, 2.0, 13.0), 13.0)


## Pravidlo 72: krok jen při skutečné rychlosti aspoň `min_speed` (proti zdi se „neběží na místě“).
func test_no_steps_below_real_minimum_speed() -> void:
	var blocked := Footsteps.step(0.3, Stamina.Mode.RUN, 1.0, Footsteps.RUN_INTERVAL, 0.2, 0.5)
	assert_true(not blocked["stepped"], "proti zdi bez kroku")
	assert_almost_eq(float(blocked["timer"]), 0.0, 0.0001)
	var moving := Footsteps.step(0.0, Stamina.Mode.RUN, 0.42, Footsteps.RUN_INTERVAL, 4.5, 0.5)
	assert_true(moving["stepped"], "v běhu krok po 0,42 s")


## Pravidla 77 a 78: hlasitost zvuku kroku podle režimu proti základu a dopad unaveného přeskoku.
func test_step_volume_by_mode_and_tired_landing_is_louder() -> void:
	assert_almost_eq(Footsteps.volume_db(Stamina.Mode.SNEAK, -12.0), -30.0, 0.0001)
	assert_almost_eq(Footsteps.volume_db(Stamina.Mode.WALK, -12.0), -18.0, 0.0001)
	assert_almost_eq(Footsteps.volume_db(Stamina.Mode.RUN, -12.0), -12.0, 0.0001)
	assert_almost_eq(Footsteps.volume_db(Stamina.Mode.TIRED_RUN, -12.0), -12.0, 0.0001)
	assert_almost_eq(Footsteps.volume_db(Stamina.Mode.SPRINT, -12.0), -9.0, 0.0001)
	assert_almost_eq(Footsteps.landing_volume_db(-8.0, false), -8.0, 0.0001)
	assert_almost_eq(Footsteps.landing_volume_db(-8.0, true), -4.0, 0.0001)
