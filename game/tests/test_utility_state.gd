extends "res://tests/test_case.gd"
## Proud a voda podle stavů zón (0.0.9b, proud_a_voda.md pravidla 1–8, 14).

const Graph := preload("res://scripts/spread/zone_graph.gd")
const Model := preload("res://scripts/spread/spread_model.gd")
const Sim := preload("res://scripts/spread/spread_sim.gd")
const Util := preload("res://scripts/spread/utility_state.gd")
const GridTest := preload("res://tests/test_zone_graph.gd")


## Mřížka 3 × 1: z_0_0 – z_1_0 – z_2_0, zdroj = z_0_0, start/domov = z_2_0.
func _setup() -> Array:
	var g := Graph.from_zones(GridTest.grid_zones(3, 1, 100.0))
	var params := Model.default_params()
	var m := Model.new_model(g, 1, &"z_2_0", params, &"z_0_0", &"z_2_0")
	return [g, m, params, Util.default_params()]


func test_grid_p_is_max_over_zone_and_neighbours() -> void:
	var s := _setup()
	var g: Dictionary = s[0]
	var m: Dictionary = s[1]
	m["p"][&"z_0_0"] = 0.6
	m["p"][&"z_1_0"] = 0.1
	assert_almost_eq(Util.grid_p(m, g, &"z_1_0"), 0.6, 0.0001, "sousedův p")
	assert_almost_eq(Util.grid_p(m, g, &"z_2_0"), 0.1, 0.0001, "z_2_0 sousedí jen s z_1_0, zdroj je dvě zóny daleko")
	m["p"][&"z_2_0"] = 0.3
	assert_almost_eq(Util.grid_p(m, g, &"z_2_0"), 0.3, 0.0001)


func test_power_flickers_from_grid_p_and_is_on_before() -> void:
	var s := _setup()
	var g: Dictionary = s[0]
	var m: Dictionary = s[1]
	var up: Dictionary = s[3]
	m["p"][&"z_0_0"] = 0.7
	assert_eq(Util.power_phase(m, g, &"z_1_0", up), Util.Phase.ON, "pod prahem")
	m["p"][&"z_0_0"] = 0.75
	assert_eq(Util.power_phase(m, g, &"z_1_0", up), Util.Phase.FLICKER, "grid_p na prahu")
	assert_eq(Util.power_phase(m, g, &"z_2_0", up), Util.Phase.ON, "dvě zóny od zdroje je grid_p nízké")


func test_power_off_after_delay_when_neighbour_falls_and_never_returns() -> void:
	var s := _setup()
	var g: Dictionary = s[0]
	var m: Dictionary = s[1]
	var up: Dictionary = s[3]
	m["t"] = 100.0
	Model.force_fall(m, &"z_0_0")
	assert_almost_eq(Util.power_off_at(m, g, &"z_1_0", up), 160.0, 0.001, "pád souseda + 60 s")
	m["t"] = 159.0
	assert_eq(Util.power_phase(m, g, &"z_1_0", up), Util.Phase.FLICKER, "před koncem zpoždění bliká (p padlé zóny = 1)")
	m["t"] = 160.0
	assert_eq(Util.power_phase(m, g, &"z_1_0", up), Util.Phase.OFF)
	m["t"] = 5000.0
	assert_eq(Util.power_phase(m, g, &"z_1_0", up), Util.Phase.OFF, "nikdy se nevrátí")
	assert_eq(Util.power_off_at(m, g, &"z_2_0", up), INF, "dvě zóny od pádu proud drží")


func test_own_fall_cuts_power_and_all_water_at_once() -> void:
	var s := _setup()
	var g: Dictionary = s[0]
	var m: Dictionary = s[1]
	var up: Dictionary = s[3]
	m["t"] = 50.0
	Model.force_fall(m, &"z_1_0")
	assert_eq(Util.power_phase(m, g, &"z_1_0", up), Util.Phase.OFF, "vlastní pád = OFF bez zpoždění")
	for f in 5:
		assert_almost_eq(Util.water_off_at(m, g, &"z_1_0", f, up), 50.0, 0.001, "patro %d" % f)
	assert_true(not Util.water_on(m, g, &"z_1_0", 0, up))


func test_water_dries_by_floor() -> void:
	var s := _setup()
	var g: Dictionary = s[0]
	var m: Dictionary = s[1]
	var up: Dictionary = s[3]
	m["t"] = 100.0
	Model.force_fall(m, &"z_0_0")  # proud v z_1_0 padne v 160
	assert_almost_eq(Util.water_off_at(m, g, &"z_1_0", 0, up), 160.0 + 240.0, 0.001, "přízemí rezerva 240 s")
	assert_almost_eq(Util.water_off_at(m, g, &"z_1_0", 1, up), 160.0 + 180.0, 0.001)
	assert_almost_eq(Util.water_off_at(m, g, &"z_1_0", 3, up), 160.0 + 60.0, 0.001)
	assert_almost_eq(Util.water_off_at(m, g, &"z_1_0", 4, up), 160.0, 0.001, "4. patro vyschne s proudem")
	assert_almost_eq(Util.water_off_at(m, g, &"z_1_0", 6, up), 160.0, 0.001, "nikdy před proudem")
	# Stejný čas, jiné patro, jiná voda (pravidlo 14).
	m["t"] = 300.0
	assert_true(Util.water_on(m, g, &"z_1_0", 0, up))
	assert_true(not Util.water_on(m, g, &"z_1_0", 4, up))
	assert_eq(Util.water_off_at(m, g, &"z_2_0", 0, up), INF, "daleká zóna je bez výpadku")


func test_water_warning_only_in_last_seconds_and_after_flicker_started() -> void:
	var s := _setup()
	var g: Dictionary = s[0]
	var m: Dictionary = s[1]
	var up: Dictionary = s[3]
	m["t"] = 100.0
	Model.force_fall(m, &"z_0_0")  # z_1_0: proud OFF v 160, voda v patře 0 v 400
	m["t"] = 384.0
	assert_true(not Util.water_warning(m, g, &"z_1_0", 0, up), "16 s předem ještě ne")
	m["t"] = 385.0
	assert_true(Util.water_warning(m, g, &"z_1_0", 0, up), "posledních 15 s")
	m["t"] = 400.0
	assert_true(not Util.water_warning(m, g, &"z_1_0", 0, up), "už neteče")
	# Syčení nezačne dřív než blikání: čistě ON fáze varování nedá.
	var s2 := _setup()
	var m2: Dictionary = s2[1]
	assert_true(not Util.water_warning(m2, s2[0], &"z_1_0", 0, s2[3]))


func test_blink_is_seeded_irregular_and_bounded() -> void:
	var dark := 0
	var first_dark := -1.0
	var prev_dark := false
	var starts: Array[float] = []
	var t := 0.0
	while t < 200.0:
		var d := Util.blink_dark(7, t, 25.0)
		assert_eq(d, Util.blink_dark(7, t, 25.0), "deterministické")
		if d:
			dark += 1
			if first_dark < 0.0:
				first_dark = t
		if d and not prev_dark:
			starts.append(t)
		prev_dark = d
		t += 0.1
	assert_true(first_dark >= 25.0 * 0.6 - 0.1, "první bliknutí nejdřív za 60 % intervalu")
	assert_true(starts.size() >= 4 and starts.size() <= 12, "bliknutí za 200 s: %d" % starts.size())
	assert_true(dark > 0 and dark < 400, "zhasnuto je jen zlomek času")
	assert_true(not Util.blink_dark(7, -1.0, 25.0), "před začátkem blikání svítí")
	var other := false
	for i in 400:
		if Util.blink_dark(7, i * 0.5, 25.0) != Util.blink_dark(8, i * 0.5, 25.0):
			other = true
	assert_true(other, "jiný salt = jiný průběh")


func test_same_seed_and_time_give_same_power_and_water() -> void:
	var g := Graph.from_zones(GridTest.grid_zones(2, 2, 200.0))
	var params := Model.default_params()
	var up := Util.default_params()
	var a := Sim.run(g, 3, &"z_0_0", params, 14.0, &"", &"z_0_0")
	var b := Sim.run(g, 3, &"z_0_0", params, 14.0, &"", &"z_0_0")
	for id: StringName in Graph.ids(g):
		assert_eq(Util.power_off_at(a["model"], g, id, up), Util.power_off_at(b["model"], g, id, up), String(id))
		for f in 5:
			assert_eq(Util.water_off_at(a["model"], g, id, f, up), Util.water_off_at(b["model"], g, id, f, up))


func test_power_off_next_to_source_lands_in_10_to_12_minutes() -> void:
	# Osa plan-vyvoje.md: „10–12 min soumrak, v sousední zóně vypadne proud“ (pravidlo 8), mřížka 2×2 po 200 m.
	var g := Graph.from_zones(GridTest.grid_zones(2, 2, 200.0))
	var params := Model.default_params()
	var up := Util.default_params()
	for seed_value in range(1, 9):
		var r := Sim.run(g, seed_value, &"z_0_0", params, 14.0, &"", &"z_0_0")
		var model: Dictionary = r["model"]
		var src: StringName = model["source"]
		for n: StringName in Graph.neighbors(g, src):
			var minutes := Util.power_off_at(model, g, n, up) / 60.0
			assert_true(minutes >= 10.0 and minutes <= 12.0, "seed %d, zóna %s: proud OFF v %.1f min" % [seed_value, n, minutes])


## Scénář F6 „Proud padá“: vynucený výpadek bez šíření (svítí, pak bliká `lead` s, pak je tma navždy).
func test_forced_phase_runs_on_flicker_off() -> void:
	assert_eq(Util.forced_phase(0.0, INF, 8.0), Util.Phase.ON, "bez naplánovaného výpadku svítí")
	assert_eq(Util.forced_phase(10.0, 60.0, 8.0), Util.Phase.ON, "daleko před výpadkem svítí")
	assert_eq(Util.forced_phase(52.0, 60.0, 8.0), Util.Phase.FLICKER, "posledních 8 s bliká")
	assert_eq(Util.forced_phase(59.9, 60.0, 8.0), Util.Phase.FLICKER)
	assert_eq(Util.forced_phase(60.0, 60.0, 8.0), Util.Phase.OFF, "v čase výpadku je tma")
	assert_eq(Util.forced_phase(500.0, 60.0, 8.0), Util.Phase.OFF, "proud se nevrací")
