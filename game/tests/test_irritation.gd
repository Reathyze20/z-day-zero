extends "res://tests/test_case.gd"
## Podráždění zombie (docs/design/zivy_svet.md, B, pravidla 9–17). Výchozí hodnoty: okno 6 s,
## podrážděná 12 s, násobič zóny 1,5.

const Irritation := preload("res://scripts/zombie/irritation_logic.gd")
const Brain := preload("res://scripts/zombie/zombie_brain.gd")

const WINDOW: float = 6.0
const HOLD: float = 12.0


func test_first_stimulus_raises_to_alert() -> void:
	var r := Irritation.step(0, 0.0, true, WINDOW, HOLD, 0.0)
	assert_eq(r["level"], 1, "první podnět 0 → 1")
	assert_almost_eq(float(r["timer"]), WINDOW, 0.0001, "úroveň 1 drží okno")


func test_second_stimulus_in_window_irritates() -> void:
	var r := Irritation.step(1, 2.0, true, WINDOW, HOLD, 0.1)
	assert_eq(r["level"], 2, "druhý podnět v okně 1 → 2")
	assert_almost_eq(float(r["timer"]), HOLD, 0.0001, "úroveň 2 drží `hold`")
	r = Irritation.step(2, 3.0, true, WINDOW, HOLD, 0.1)
	assert_eq(r["level"], 2, "další podnět na úrovni 2 ji jen obnoví")
	assert_almost_eq(float(r["timer"]), HOLD, 0.0001)


func test_alert_decays_to_calm_after_window() -> void:
	var r := Irritation.step(1, WINDOW, false, WINDOW, HOLD, 5.9)
	assert_eq(r["level"], 1, "okno ještě běží")
	assert_almost_eq(float(r["timer"]), 0.1, 0.0001)
	r = Irritation.step(1, 0.1, false, WINDOW, HOLD, 0.2)
	assert_eq(r["level"], 0, "bez druhého podnětu klesne na 0 (pravidlo 12)")


func test_irritated_falls_back_to_alert_then_calm() -> void:
	var r := Irritation.step(2, 0.05, false, WINDOW, HOLD, 0.1)
	assert_eq(r["level"], 1, "po `hold` klesne 2 → 1 (pravidlo 14)")
	assert_almost_eq(float(r["timer"]), WINDOW, 0.0001, "a dál běží okno úrovně 1")
	r = Irritation.step(1, float(r["timer"]), true, WINDOW, HOLD, 0.1)
	assert_eq(r["level"], 2, "podnět v novém okně ji vrátí na 2")


func test_calm_stays_calm_without_stimulus() -> void:
	var r := Irritation.step(0, 0.0, false, WINDOW, HOLD, 1.0)
	assert_eq(r["level"], 0)
	assert_almost_eq(float(r["timer"]), 0.0, 0.0001)


func test_window_grows_in_nervous_and_chaos_zone() -> void:
	assert_almost_eq(Irritation.window(WINDOW, SpreadModel.ZoneState.CALM, 1.5), 6.0, 0.0001, "CALM beze změny")
	assert_almost_eq(Irritation.window(WINDOW, SpreadModel.ZoneState.NERVOUS, 1.5), 9.0, 0.0001, "NERVOUS × 1,5")
	assert_almost_eq(Irritation.window(WINDOW, SpreadModel.ZoneState.CHAOS, 1.5), 9.0, 0.0001, "CHAOS × 1,5")
	assert_almost_eq(Irritation.window(WINDOW, SpreadModel.ZoneState.FALLEN, 1.5), 6.0, 0.0001, "FALLEN beze změny")
	assert_almost_eq(Irritation.window(WINDOW, -1, 1.5), 6.0, 0.0001, "bez šíření (aréna) beze změny")


func test_irritated_step_range_only_on_level_two() -> void:
	assert_almost_eq(Irritation.step_chase_range(2.5, 6.0, 0), 2.5, 0.0001, "klid: běžný dosah kroku")
	assert_almost_eq(Irritation.step_chase_range(2.5, 6.0, 1), 2.5, 0.0001, "ostražitá: běžný dosah kroku")
	assert_almost_eq(Irritation.step_chase_range(2.5, 6.0, 2), 6.0, 0.0001, "podrážděná: 6 m (pravidlo 15)")
	assert_almost_eq(Irritation.step_chase_range(3.0, 2.5, 2), 3.0, 0.0001, "nikdy menší než běžný dosah")


## Mez (pravidlo 15): ani na úrovni 2 nespustí CHASE hluk jiné zombie, okolí, plížení ani světlo.
func test_irritation_never_starts_chase_from_noise_or_light() -> void:
	var range_m := Irritation.step_chase_range(2.5, 6.0, 2)
	assert_true(Brain.step_starts_chase(Brain.NoiseSource.PLAYER, true, false, 5.0, range_m), "krok hráče do 6 m ano")
	assert_true(not Brain.step_starts_chase(Brain.NoiseSource.PLAYER, true, true, 2.0, range_m), "plížení ne")
	assert_true(not Brain.step_starts_chase(Brain.NoiseSource.ZOMBIE, true, false, 1.0, range_m), "hluk zombie ne")
	assert_true(not Brain.step_starts_chase(Brain.NoiseSource.WORLD, true, false, 1.0, range_m), "okolí ne")
	assert_true(not Brain.step_starts_chase(Brain.NoiseSource.OTHER, true, false, 1.0, range_m), "dveře ne")
	# Světlo (a každý hluk bez kroku) jde do mozku jen jako `heard_noise`, nikdy jako `heard_step`.
	for from in [Brain.State.WANDER, Brain.State.INVESTIGATE, Brain.State.SEARCH]:
		var r := Brain.next_state(from, {"sees_target": false, "notice_progress": 0.0, "notice_time": 1.0,
			"heard_noise": true, "heard_step": false, "arrived": false, "search_time_left": 5.0,
			"lost_time": 0.0, "lose_sight_time": 3.0, "distance_to_target": INF, "attack_distance": 1.0,
			"attack_time_left": 0.0})
		assert_eq(r["state"], Brain.State.INVESTIGATE, "hluk / světlo z %s jen do INVESTIGATE" % from)


func test_new_reasons_have_names() -> void:
	assert_eq(Brain.reason_name(Brain.Reason.IRRITATED), "podráždění")
	assert_eq(Brain.reason_name(Brain.Reason.PULLED), "strhnutí")


func test_source_name() -> void:
	assert_eq(Irritation.source_name(Brain.NoiseSource.PLAYER, Brain.Lure.NOISE), &"player")
	assert_eq(Irritation.source_name(Brain.NoiseSource.ZOMBIE, Brain.Lure.NOISE), &"zombie")
	assert_eq(Irritation.source_name(Brain.NoiseSource.WORLD, Brain.Lure.NOISE), &"world")
	assert_eq(Irritation.source_name(Brain.NoiseSource.OTHER, Brain.Lure.NOISE), &"other")
	assert_eq(Irritation.source_name(Brain.NoiseSource.PLAYER, Brain.Lure.LIGHT), &"light", "světlo přebíjí druh")
