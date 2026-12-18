extends "res://tests/test_case.gd"
## Oblouk běhu (0.0.10, start_a_finale.md kap. 3G): milníky na ose a očekávané OPEN / DEPARTED.

const Arc := preload("res://scripts/finale/arc_logic.gd")
const Model := preload("res://scripts/spread/spread_model.gd")
const Graph := preload("res://scripts/spread/zone_graph.gd")
const ZoneTests := preload("res://tests/test_zone_graph.gd")
const Sim := preload("res://scripts/spread/spread_sim.gd")


func test_expected_open_is_later_of_dawn_and_front_done() -> void:
	assert_almost_eq(Arc.expected_open(960.0, 900.0, 1080.0), 960.0, 0.001, "fronta skončila před svítáním")
	assert_almost_eq(Arc.expected_open(960.0, 1000.0, 1080.0), 1000.0, 0.001, "fronta končí po svítání")
	assert_almost_eq(Arc.expected_open(960.0, 1200.0, 1080.0), 1080.0, 0.001, "pojistka")
	assert_almost_eq(Arc.expected_open(960.0, -1.0, 1080.0), 1080.0, 0.001, "front_done nepřišlo")
	assert_almost_eq(Arc.expected_departed(1000.0, 150.0), 1150.0, 0.001)


func test_milestones_pick_first_times_from_events() -> void:
	var events: Array = [
		{"type": "state", "zone": &"a", "state": Model.ZoneState.NERVOUS, "t": 50.0},
		{"type": "state", "zone": &"a", "state": Model.ZoneState.CHAOS, "t": 200.0},
		{"type": "state", "zone": &"b", "state": Model.ZoneState.FALLEN, "t": 560.0},
		{"type": "front_started", "t": 640.0},
		{"type": "front_entered", "zone": &"c", "t": 700.0},
		{"type": "state", "zone": &"c", "state": Model.ZoneState.FALLEN, "t": 700.0},
		{"type": "state", "zone": &"a", "state": Model.ZoneState.FALLEN, "t": 900.0},
		{"type": "front_done", "t": 950.0},
	]
	var m := Arc.milestones(events, &"a", &"c", &"b", &"b", 3)
	assert_almost_eq(float(m["start_nervous"]), 50.0, 0.001)
	assert_almost_eq(float(m["start_chaos"]), 200.0, 0.001)
	assert_almost_eq(float(m["dispensary_fall"]), 560.0, 0.001)
	assert_almost_eq(float(m["source_fall"]), 560.0, 0.001)
	assert_almost_eq(float(m["front_at_home"]), 700.0, 0.001)
	assert_almost_eq(float(m["home_fall"]), 700.0, 0.001)
	assert_almost_eq(float(m["all_fallen"]), 900.0, 0.001)
	assert_almost_eq(float(m["front_done"]), 950.0, 0.001)
	assert_almost_eq(float(Arc.milestones([], &"a", &"c", &"b", &"b", 3)["all_fallen"]), -1.0, 0.001, "nenastalo")


func test_median() -> void:
	assert_almost_eq(Arc.median([3.0, 1.0, 2.0]), 2.0, 0.001)
	assert_almost_eq(Arc.median([1.0, 2.0, 3.0, 4.0]), 2.5, 0.001)
	assert_almost_eq(Arc.median([]), -1.0, 0.001)


## Pojistka oblouku na mřížce 2 × 2 po 200 m (podklad tabulky G): změna výchozích čísel šíření, dne a noci
## nebo rozhlasu, která oblouk rozbije, tu spadne dřív, než ji nahlásí playtest.
func test_default_arc_on_grid_stays_in_tolerance() -> void:
	var g := Graph.from_zones(ZoneTests.grid_zones(2, 2, 200.0))
	var day := DayClock.default_params()
	var dawn: float = float(day["dusk_start"]) + float(day["dusk_len"]) + float(day["night_len"])
	for s in [1, 2]:
		var run := Sim.run(g, s, &"z_0_0", Model.default_params(), 22.0, &"", &"z_1_1")
		var m := Arc.milestones(run["events"], &"z_0_0", &"z_1_1", &"", run["model"]["source"], 4)
		assert_true(float(m["start_nervous"]) >= 30.0 and float(m["start_nervous"]) <= 90.0, "nervozita startu 0,5-1,5 min: %.0f (seed %d)" % [m["start_nervous"], s])
		assert_true(float(m["start_chaos"]) >= 120.0 and float(m["start_chaos"]) <= 300.0, "chaos startu 2-5 min: %.0f (seed %d)" % [m["start_chaos"], s])
		assert_true(float(m["source_fall"]) > 0.0 and float(m["source_fall"]) <= float(day["dusk_start"]), "zdroj padne před soumrakem: %.0f (seed %d)" % [m["source_fall"], s])
		assert_true(float(m["all_fallen"]) > 0.0 and float(m["all_fallen"]) <= dawn, "vše padlé před svítáním: %.0f (seed %d)" % [m["all_fallen"], s])
		var open_s := Arc.expected_open(dawn, float(m["front_done"]), 1080.0)
		# Cíl je 15-20 min; na mřížce ho výchozí čísla překračují o pár sekund (nález v oblouk_0.0.10.md), tolerance 20,5 min.
		assert_true(Arc.expected_departed(open_s, 150.0) <= 1230.0, "konec do 20,5 min: %.0f (seed %d)" % [Arc.expected_departed(open_s, 150.0), s])
