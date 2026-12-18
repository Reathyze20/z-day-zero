extends "res://tests/test_case.gd"
## Tělo a útěk, pravidla 8–12: výklad Shiftu a směrů na požadovaný režim (varianty A a B).

const SprintInput := preload("res://scripts/player/sprint_input.gd")
const Stamina := preload("res://scripts/player/stamina.gd")

const DT: float = 1.0 / 60.0
const UP: int = SprintInput.DIR_FORWARD


## Pustí `frames` snímků se stejným vstupem a vrátí stav po nich.
func _run(state: Dictionary, frames: int, scheme: int, shift: bool, dirs: int, sneak: bool = false) -> Dictionary:
	for i in frames:
		state = SprintInput.tick(state, scheme, shift, dirs, sneak, DT, 0.2, 0.3)
	return state


func test_scheme_a_short_tap_toggles_run() -> void:
	var s := SprintInput.initial()
	s = _run(s, 30, SprintInput.SCHEME_A, false, UP)
	assert_eq(s["mode"], Stamina.Mode.WALK, "bez Shiftu chůze")
	s = _run(s, 6, SprintInput.SCHEME_A, true, UP)  # 0,1 s ťuk
	s = _run(s, 1, SprintInput.SCHEME_A, false, UP)
	assert_eq(s["mode"], Stamina.Mode.RUN, "ťuk zapne běh a sprint skončí")
	s = _run(s, 120, SprintInput.SCHEME_A, false, UP)
	assert_eq(s["mode"], Stamina.Mode.RUN, "běh drží bez Shiftu")
	s = _run(s, 6, SprintInput.SCHEME_A, true, UP)
	s = _run(s, 1, SprintInput.SCHEME_A, false, UP)
	assert_eq(s["mode"], Stamina.Mode.WALK, "druhý ťuk běh vypne")


func test_scheme_a_hold_sprints_then_returns_to_toggle_state() -> void:
	# Pravidlo 68: sprint od prvního snímku stisku, i v okně ťuku.
	var s := _run(SprintInput.initial(), 1, SprintInput.SCHEME_A, true, UP)
	assert_eq(s["mode"], Stamina.Mode.SPRINT, "sprint hned při stisku")
	s = _run(s, 5, SprintInput.SCHEME_A, true, UP)
	assert_eq(s["mode"], Stamina.Mode.SPRINT, "v okně ťuku taky sprint")
	s = _run(s, 12, SprintInput.SCHEME_A, true, UP)  # 0,3 s držení
	assert_eq(s["mode"], Stamina.Mode.SPRINT, "držený Shift = sprint")
	s = _run(s, 1, SprintInput.SCHEME_A, false, UP)
	assert_eq(s["mode"], Stamina.Mode.WALK, "po puštění zpět chůze, přepínač se nezměnil")
	s = _run(s, 6, SprintInput.SCHEME_A, true, UP)
	s = _run(s, 1, SprintInput.SCHEME_A, false, UP)  # ťuk: běh
	s = _run(s, 60, SprintInput.SCHEME_A, true, UP)
	assert_eq(s["mode"], Stamina.Mode.SPRINT)
	s = _run(s, 1, SprintInput.SCHEME_A, false, UP)
	assert_eq(s["mode"], Stamina.Mode.RUN, "po sprintu zpět běh z přepínače")


func test_scheme_a_toggle_turns_off_after_one_second_standing() -> void:
	var s := _run(SprintInput.initial(), 6, SprintInput.SCHEME_A, true, UP)
	s = _run(s, 1, SprintInput.SCHEME_A, false, UP)
	s = _run(s, 54, SprintInput.SCHEME_A, false, 0)  # 0,9 s stání
	assert_eq(s["mode"], Stamina.Mode.IDLE)
	s = _run(s, 1, SprintInput.SCHEME_A, false, UP)
	assert_eq(s["mode"], Stamina.Mode.RUN, "krátké zastavení přepínač drží")
	s = _run(s, 66, SprintInput.SCHEME_A, false, 0)  # 1,1 s stání
	s = _run(s, 1, SprintInput.SCHEME_A, false, UP)
	assert_eq(s["mode"], Stamina.Mode.WALK, "po 1 s stání přepínač vypnutý")


func test_sneak_has_priority_over_run_and_sprint() -> void:
	var s := _run(SprintInput.initial(), 30, SprintInput.SCHEME_A, true, UP, true)
	assert_eq(s["mode"], Stamina.Mode.SNEAK)
	s = _run(SprintInput.initial(), 30, SprintInput.SCHEME_B, true, UP, true)
	assert_eq(s["mode"], Stamina.Mode.SNEAK)


func test_scheme_b_shift_runs_and_double_tap_of_same_direction_sprints() -> void:
	var b := SprintInput.SCHEME_B
	var s := _run(SprintInput.initial(), 30, b, false, UP)
	assert_eq(s["mode"], Stamina.Mode.WALK, "bez Shiftu chůze")
	s = _run(s, 30, b, true, UP)
	assert_eq(s["mode"], Stamina.Mode.RUN, "držený Shift = běh (i déle než ťuk)")
	s = _run(s, 6, b, true, 0)  # puštění směru na 0,1 s
	s = _run(s, 1, b, true, UP)  # druhý stisk 0,1 s po puštění, ale přes 1 s po prvním stisku
	assert_eq(s["mode"], Stamina.Mode.RUN, "dvojité ťuknutí počítá od stisku ke stisku")
	s = _run(s, 6, b, true, 0)
	s = _run(s, 1, b, true, UP)  # stisk 0,12 s po předchozím stisku
	assert_eq(s["mode"], Stamina.Mode.SPRINT, "dvojité ťuknutí = sprint")
	s = _run(s, 60, b, true, UP | SprintInput.DIR_LEFT)
	assert_eq(s["mode"], Stamina.Mode.SPRINT, "dokud drží ten směr (i s dalším)")
	s = _run(s, 1, b, true, SprintInput.DIR_LEFT)
	assert_eq(s["mode"], Stamina.Mode.RUN, "puštění směru sprint končí")


func test_scheme_b_releasing_shift_walks_and_ends_sprint() -> void:
	var b := SprintInput.SCHEME_B
	var s := _run(SprintInput.initial(), 10, b, true, UP)
	s = _run(s, 3, b, true, 0)
	s = _run(s, 1, b, true, UP)
	assert_eq(s["mode"], Stamina.Mode.SPRINT)
	s = _run(s, 1, b, false, UP)
	assert_eq(s["mode"], Stamina.Mode.WALK, "puštění Shiftu = chůze")
	s = _run(s, 1, b, true, UP)
	assert_eq(s["mode"], Stamina.Mode.RUN, "znovu Shift = běh, sprint se neobnoví sám")


func test_scheme_b_double_tap_of_different_directions_does_not_sprint() -> void:
	var b := SprintInput.SCHEME_B
	var s := _run(SprintInput.initial(), 3, b, true, UP)
	s = _run(s, 3, b, true, 0)
	s = _run(s, 1, b, true, SprintInput.DIR_LEFT)
	assert_eq(s["mode"], Stamina.Mode.RUN)


## Pravidlo 12: přepnutí varianty platí hned (stav je společný, výklad se mění).
func test_switching_scheme_applies_immediately() -> void:
	var s := _run(SprintInput.initial(), 30, SprintInput.SCHEME_A, true, UP)
	assert_eq(s["mode"], Stamina.Mode.SPRINT)
	s = _run(s, 1, SprintInput.SCHEME_B, true, UP)
	assert_eq(s["mode"], Stamina.Mode.RUN)
	s = _run(s, 1, SprintInput.SCHEME_A, true, UP)
	assert_eq(s["mode"], Stamina.Mode.SPRINT)


func test_scheme_hold_shift_runs_without_toggle_or_sprint() -> void:
	# Režisér 2026-12-18: jen dva stupně, držený Shift = běh, bez Shiftu chůze.
	var s := _run(SprintInput.initial(), 30, SprintInput.SCHEME_HOLD, true, UP)
	assert_eq(s["mode"], Stamina.Mode.RUN, "držený Shift = běh")
	s = _run(s, 1, SprintInput.SCHEME_HOLD, false, UP)
	assert_eq(s["mode"], Stamina.Mode.WALK, "puštěný Shift = chůze")
	s = _run(s, 6, SprintInput.SCHEME_HOLD, true, UP)  # 0,1 s ťuk
	s = _run(s, 30, SprintInput.SCHEME_HOLD, false, UP)
	assert_eq(s["mode"], Stamina.Mode.WALK, "ťuk běh nepřepne")
	s = _run(s, 1, SprintInput.SCHEME_HOLD, true, UP)
	s = _run(s, 3, SprintInput.SCHEME_HOLD, true, 0)
	s = _run(s, 3, SprintInput.SCHEME_HOLD, true, UP)  # dvojí ťuk směru se Shiftem
	assert_eq(s["mode"], Stamina.Mode.RUN, "dvojí ťuk směru sprint nezapne")
