extends "res://tests/test_case.gd"
## Fronta nákazy (0.0.9a, sireni.md pravidla 28–38).

const Model := preload("res://scripts/spread/spread_model.gd")
const Front := preload("res://scripts/spread/front_logic.gd")
const Sim := preload("res://scripts/spread/spread_sim.gd")
const Graph := preload("res://scripts/spread/zone_graph.gd")
const ZoneTests := preload("res://tests/test_zone_graph.gd")
const Brain := preload("res://scripts/zombie/zombie_brain.gd")


func _all_fall(cols: int, rows: int, seed_value: int) -> Dictionary:
	var g := Graph.from_zones(ZoneTests.grid_zones(cols, rows, 100.0))
	var p := Model.default_params()
	p["tune_fall_timeout_s"] = 100000.0  # padnout musí jen fronta, ne pojistka
	var m := Model.new_model(g, seed_value, &"z_0_0", p)
	m["state"][m["source"]] = Model.ZoneState.FALLEN
	m["front"] = Front.new_front(g, m["source"], p)
	var entered: Array = []
	for i in 6000:
		for e: Dictionary in Front.step(m["front"], m, g, 1.0, p):
			if e["type"] == "entered":
				entered.append(e["to"])
	return {"model": m, "entered": entered, "graph": g}


func test_front_passes_all_zones_2x2_and_3x2() -> void:
	for dims: Array in [[2, 2], [3, 2]]:
		for s in range(1, 6):
			var r := _all_fall(dims[0], dims[1], s)
			var n: int = dims[0] * dims[1]
			assert_eq(r["entered"].size(), n - 1, "%dx%d seed %d: fronta vstoupila do všech kromě zdroje" % [dims[0], dims[1], s])
			assert_eq(r["model"]["front"]["phase"], Front.Phase.DONE)
			for id in Graph.ids(r["graph"]):
				assert_true(Model.is_fallen(r["model"], id), "padla %s" % id)


func test_front_waits_gather_then_moves_at_walking_speed() -> void:
	var g := Graph.from_zones(ZoneTests.grid_zones(2, 1, 100.0))
	var p := Model.default_params()
	var m := Model.new_model(g, 1, &"z_0_0", p, &"z_1_0")
	var f := Front.new_front(g, &"z_1_0", p)
	Front.step(f, m, g, 89.0, p)
	assert_eq(f["phase"], Front.Phase.GATHER)
	Front.step(f, m, g, 11.0, p)
	assert_eq(f["phase"], Front.Phase.MOVE)
	assert_almost_eq(f["head"].distance_to(Vector2(150, 50)), 10.0, 0.01, "10 s po vyražení = 10 m")
	Front.step(f, m, g, 10.0, p)
	assert_almost_eq(f["head"].distance_to(Vector2(150, 50)), 20.0, 0.01, "1 m/s od center zdroje")
	assert_eq(f["to"], &"z_0_0")


func test_target_prefers_highest_p_and_ties_follow_seed_order() -> void:
	var g := Graph.from_zones(ZoneTests.grid_zones(3, 1, 100.0))
	var p := Model.default_params()
	var m := Model.new_model(g, 1, &"z_0_0", p, &"z_1_0")
	m["passed"] = true  # pravidlo 28 samotné: zóna hráče už cíl neurčuje (pravidlo 53)
	m["p"][&"z_0_0"] = 0.2
	m["p"][&"z_2_0"] = 0.5
	assert_eq(Front.pick_target(g, m, &"z_1_0"), &"z_2_0")
	m["p"][&"z_2_0"] = 0.2
	var first: StringName = &"z_0_0" if (m["order_seed"] as Array).find(&"z_0_0") < (m["order_seed"] as Array).find(&"z_2_0") else &"z_2_0"
	assert_eq(Front.pick_target(g, m, &"z_1_0"), first, "shoda = pořadí ze seedu")
	Model.force_fall(m, &"z_2_0")
	assert_eq(Front.pick_target(g, m, &"z_1_0"), &"z_0_0", "padlý soused se přeskočí")


func test_target_heads_to_player_zone_until_passed() -> void:
	var g := Graph.from_zones(ZoneTests.grid_zones(3, 1, 100.0))
	var p := Model.default_params()
	var m := Model.new_model(g, 1, &"z_0_0", p, &"z_1_0", &"z_2_0")
	assert_eq(m["player_zone"], &"z_2_0", "bez hráče je zónou hráče domov (sim_spread)")
	m["p"][&"z_0_0"] = 0.5
	m["p"][&"z_2_0"] = 0.1
	assert_eq(Front.pick_target(g, m, &"z_1_0"), &"z_2_0", "méně kroků k zóně hráče má přednost před p")
	m["passed"] = true
	assert_eq(Front.pick_target(g, m, &"z_1_0"), &"z_0_0", "po průchodu kolem hráče jen podle p")


func test_pass_at_street_then_passed_once() -> void:
	var p := Model.default_params()
	var m := {"passed": false}
	var near: float = float(p["tune_front_pass_dist"])
	assert_eq(Front.pass_event(m, near + 15.0, p), &"", "daleko nic")
	assert_eq(Front.pass_event(m, near - 1.0, p), &"at_street", "hlava ≤ tune_front_pass_dist")
	assert_eq(Front.pass_event(m, near - 10.0, p), &"", "at_street jen jednou")
	assert_eq(Front.pass_event(m, near + 19.0, p), &"", "ještě ne + 20 m")
	assert_eq(Front.pass_event(m, near + 21.0, p), &"passed", "vzdálila se na víc než pass_dist + 20")
	assert_true(bool(m["passed"]))
	assert_eq(Front.pass_event(m, 10.0, p), &"", "průchod jednou za běh")


func test_front_reaches_home_zone_in_2x2_for_every_home() -> void:
	var g := Graph.from_zones(ZoneTests.grid_zones(2, 2, 200.0))
	var p := Model.default_params()
	# Výchozí čísla včetně pojistky: zónu domova, kam fronta míří, nesmí shodit pojistka dřív (diagonální domov).
	for home: StringName in Graph.ids(g):
		for s in range(1, 6):
			var run := Sim.run(g, s, &"z_0_0", p, 40.0, &"", home)
			assert_true(run["model"]["source"] != home, "zdroj není domov %s, seed %d" % [home, s])
			var reached: bool = false
			for e: Dictionary in run["events"]:
				if e["type"] == "front_entered" and e["zone"] == home:
					reached = true
			assert_true(reached, "fronta došla do zóny domova %s, seed %d" % [home, s])


func test_zombie_noise_does_not_pull_front() -> void:
	assert_true(not Front.noise_can_pull(Brain.NoiseSource.ZOMBIE), "hluk zombie frontu nestrhne")
	assert_true(not Front.noise_can_pull(Brain.NoiseSource.SELF))
	assert_true(Front.noise_can_pull(Brain.NoiseSource.PLAYER), "hluk hráče ano")
	assert_true(Front.noise_can_pull(Brain.NoiseSource.OTHER), "hluk bariéry ano")
	assert_almost_eq(Front.attenuate(20.0, 0, 0.5), 20.0, 0.0001)
	assert_almost_eq(Front.attenuate(20.0, 1, 0.5), 10.0, 0.0001)
	assert_almost_eq(Front.attenuate(20.0, 3, 0.5), 2.5, 0.0001, "po generacích slábne")
	assert_almost_eq(Front.attenuate(20.0, 2, 0.0), 0.0, 0.0001)


func test_rejoin_pull_drop_and_member_spread() -> void:
	var p := Model.default_params()
	assert_true(Front.should_rejoin(24.0, p))
	assert_true(not Front.should_rejoin(26.0, p))
	assert_true(Front.should_pull(10.0, 14, 30, p))
	assert_true(not Front.should_pull(16.0, 14, 30, p), "mimo poloměr")
	assert_true(not Front.should_pull(10.0, 30, 30, p), "plno")
	p["tune_front_pull_radius"] = 0.0
	assert_true(not Front.should_pull(1.0, 5, 30, p), "0 = pevná velikost")
	assert_eq(Front.drop_count(14, Model.default_params()), 4)
	for i in 14:
		assert_true(absf(Front.member_offset(i, 8.0)) <= 4.0)
		assert_true(Front.member_speed_factor(i) >= 0.95 and Front.member_speed_factor(i) <= 1.05)
	var t0 := Front.member_target(Vector2(100, 100), Vector2.RIGHT, 0, 8.0)
	var t1 := Front.member_target(Vector2(100, 100), Vector2.RIGHT, 1, 8.0)
	assert_true(t0.distance_to(t1) > 0.5, "členové nejdou v řadě")


func test_keep_out_moves_target_out_of_home() -> void:
	var home := [Rect2(0, 0, 10, 8)]
	assert_eq(Front.keep_out(Vector2(20, 20), home, 1.5), Vector2(20, 20), "venku beze změny")
	assert_eq(Front.keep_out(Vector2(5, 1), home, 1.5), Vector2(5, -1.5))
	assert_eq(Front.keep_out(Vector2(9, 4), home, 1.5), Vector2(11.5, 4))
	assert_true(not Front.inside_any(Front.keep_out(Vector2(5, 4), home, 1.5), home), "výsledek je venku")
	assert_true(Front.inside_any(Vector2(5, 4), home))



## Kolo 2 (rozhodnutí producenta): člen, kterého fronta nechá (pád zóny, odpadnutí, konec fronty), zůstane
## rezidentem jen do kvóty zóny; přebytek jde dál trasou a mizí mimo dohled.
func test_member_stays_resident_only_below_zone_quota() -> void:
	assert_true(Front.stays_resident(2, 3), "v zóně 2 rezidenti z kvóty 3: zůstane")
	assert_true(not Front.stays_resident(3, 3), "kvóta plná: odejde")
	assert_true(not Front.stays_resident(0, 0), "zóna mimo aktivní oblast (kvóta 0): odejde")


## Čísla (virtuální členové) zvednou bonus zóny nejvýš na číslo z hustoty, číslo zóny tedy přes hustotu nepřeroste.
func test_capped_bonus_never_above_density_target() -> void:
	assert_eq(Front.capped_bonus(0, 4, 10.0), 4, "pod hustotou celé")
	assert_eq(Front.capped_bonus(8, 5, 10.0), 10, "nad hustotu ne")
	assert_eq(Front.capped_bonus(12, 3, 10.0), 12, "dřívější bonus se nesnižuje")
	assert_eq(Front.capped_bonus(0, 3, 6.4), 3, "necelá hustota se zaokrouhlí nahoru")
