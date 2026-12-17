extends "res://tests/test_case.gd"
## Rytmus intenzity (0.0.9a, sireni.md pravidla 39–42).

const Intensity := preload("res://scripts/spread/intensity_logic.gd")


func test_intensity_never_falls_during_attack() -> void:
	var i: float = 0.5
	for k in 100:
		var ni := Intensity.next_intensity(i, {"hunted": true}, 0.1)
		assert_true(ni >= i, "honění")
		i = ni
	assert_true(Intensity.next_intensity(0.6, {"grabbed": true}, 0.1) >= 0.6)
	assert_true(Intensity.next_intensity(0.6, {"hurt": true}, 0.1) > 0.6)
	assert_true(Intensity.next_intensity(0.6, {}, 1.0) < 0.6, "v klidu klesá")


func test_phase_cycle_build_peak_fade_relax() -> void:
	var p := Intensity.default_params()
	var s := Intensity.new_state()
	assert_eq(s["phase"], Intensity.Phase.BUILD)
	var guard: int = 0
	while s["phase"] != Intensity.Phase.PEAK and guard < 200:
		Intensity.step(s, {"hunted": true}, 0.1, p)
		guard += 1
	assert_eq(s["phase"], Intensity.Phase.PEAK)
	guard = 0
	while s["phase"] != Intensity.Phase.RELAX and guard < 2000:
		Intensity.step(s, {}, 0.1, p)
		guard += 1
	assert_eq(s["phase"], Intensity.Phase.RELAX, "doznění vede do oddechu")
	var t: float = 0.0
	while s["phase"] == Intensity.Phase.RELAX and t < 100.0:
		Intensity.step(s, {}, 0.5, p)
		t += 0.5
	assert_almost_eq(t, 35.0, 1.0, "oddech trvá tune_relax_s")
	assert_eq(s["phase"], Intensity.Phase.BUILD)


func test_no_refill_during_relax_or_near_front() -> void:
	var p := Intensity.default_params()
	var s := Intensity.new_state()
	assert_true(Intensity.allow_refill(s, false))
	assert_true(not Intensity.allow_refill(s, true), "hlava fronty blízko")
	s["phase"] = Intensity.Phase.RELAX
	assert_true(not Intensity.allow_refill(s, false), "v oddechu žádný spawn")
	s["phase"] = Intensity.Phase.PEAK
	assert_true(not Intensity.allow_refill(s, false))
	Intensity.relax_after_front(s, p)
	assert_almost_eq(s["relax_left"], 60.0, 0.001)
	assert_eq(s["phase"], Intensity.Phase.RELAX)
