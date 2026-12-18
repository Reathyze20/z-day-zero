extends "res://tests/test_case.gd"
## Šíření zón (0.0.9a, sireni.md pravidla 2–11): monotónnost, hystereze, determinismus, osa, kapacita.

const Model := preload("res://scripts/spread/spread_model.gd")
const Sim := preload("res://scripts/spread/spread_sim.gd")
const Graph := preload("res://scripts/spread/zone_graph.gd")
const ZoneTests := preload("res://tests/test_zone_graph.gd")


func _graph(cols: int = 2, rows: int = 2, size: float = 200.0) -> Dictionary:
	return Graph.from_zones(ZoneTests.grid_zones(cols, rows, size))


func test_density_from_dwellings_per_hectare() -> void:
	var p := Model.default_params()
	p["tune_ref_dwellings_ha"] = 40.0
	# 40 bytů/ha = referenční zástavba, f = 1; zóna 200 m = 4 ha.
	assert_almost_eq(Model.zone_f(160, 40000.0, p), 1.0, 0.0001, "160 bytů na 4 ha")
	assert_almost_eq(Model.zone_f(0, 40000.0, p), 0.5, 0.0001, "bez bytů = tune_density_min")
	assert_almost_eq(Model.zone_f(5000, 40000.0, p), 1.5, 0.0001, "horní mez")
	assert_almost_eq(Model.zone_f(10, 0.0, p), 0.5, 0.0001, "nulová plocha nespadne")
	# Hustota: cíl stavu v kruhu 50 m × f / plocha kruhu.
	var circle: float = PI * Model.REF_RADIUS * Model.REF_RADIUS
	assert_almost_eq(Model.zone_density(Model.ZoneState.FALLEN, 160, 40000.0, p) * circle, 5.0, 0.0001, "padlá 5 v kruhu")
	assert_almost_eq(Model.zone_density(Model.ZoneState.CHAOS, 160, 40000.0, p) * circle, 3.0, 0.0001)
	assert_almost_eq(Model.zone_density(Model.ZoneState.NERVOUS, 160, 40000.0, p) * circle, 1.0, 0.0001)
	assert_almost_eq(Model.zone_density(Model.ZoneState.CALM, 160, 40000.0, p), 0.0, 0.0000001, "klid nikdo")
	assert_almost_eq(Model.zone_density(Model.ZoneState.FALLEN, 0, 40000.0, p) * circle, 2.5, 0.0001, "řídká zástavba × 0,5")
	# Číslo zóny = hustota × plocha polygonu (4 ha padlé zóny s f 1 = 5 / 0,785 × 4 = 25,5).
	assert_almost_eq(Model.zone_density(Model.ZoneState.FALLEN, 160, 40000.0, p) * 40000.0, 25.46, 0.01)


func test_next_state_needs_band_and_min_time() -> void:
	var p := Model.default_params()
	assert_eq(Model.next_state(0.06, 0, 1000.0, p), 0, "pod prahem + pásmo")
	assert_eq(Model.next_state(0.071, 0, 1000.0, p), 1, "nad prahem + pásmo")
	assert_eq(Model.next_state(0.5, 1, 5.0, p), 1, "dřív než tune_signal_min_s")
	assert_eq(Model.next_state(0.5, 1, 25.0, p), 2)
	assert_eq(Model.next_state(0.99, 0, 1000.0, p), 1, "nejvýš o stupeň")
	assert_eq(Model.next_state(0.0, 3, 1000.0, p), 3, "padlá se nevrací, ani když p klesne")


func test_p_oscillating_around_threshold_changes_state_at_most_once() -> void:
	var p := Model.default_params()
	var state: int = 0
	var changes: int = 0
	var since: float = 1000.0
	for i in 200:
		var val: float = 0.07 + (0.004 if i % 2 == 0 else -0.004)
		var ns := Model.next_state(val, state, since, p)
		if ns != state:
			changes += 1
			since = 0.0
		else:
			since += 1.0
		state = ns
	assert_true(changes <= 1, "změn: %d" % changes)
	# Vstup klesající pod práh po změně: stav zůstává.
	assert_eq(Model.next_state(0.01, 1, 1000.0, p), 1)


func test_p_never_decreases_and_fallen_stays() -> void:
	var g := _graph()
	var p := Model.default_params()
	var m := Model.new_model(g, 3, &"z_0_0", p)
	var last: Dictionary = m["p"].duplicate()
	for i in 1500:
		Sim.tick(m, g, 1.0, p)
		for id: StringName in Graph.ids(g):
			assert_true(m["p"][id] >= last[id] - 0.000001, "p klesá v %s" % id)
		last = m["p"].duplicate()
	for id: StringName in Graph.ids(g):
		assert_eq(m["state"][id], Model.ZoneState.FALLEN, "padlá %s po 25 min" % id)
	Model.step(m, g, 1.0, p)
	assert_eq(m["state"][&"z_0_0"], Model.ZoneState.FALLEN, "zůstává")


func test_seed_is_deterministic_and_picks_neighbour_candidate() -> void:
	var g := _graph()
	var p := Model.default_params()
	var sources := {}
	for s in 1:
		pass
	var a := Model.new_model(g, 7, &"z_0_0", p)
	var b := Model.new_model(g, 7, &"z_0_0", p)
	assert_eq(a["source"], b["source"])
	assert_eq(a["order_seed"], b["order_seed"])
	for s in range(1, 21):
		sources[Model.new_model(g, s, &"z_0_0", p)["source"]] = true
	assert_true(sources.size() == 2 and not sources.has(&"z_0_0") and not sources.has(&"z_1_1"), "zdroj jen soused: %s" % [sources.keys()])
	var r1 := Sim.run(g, 5, &"z_0_0", p, 20.0)
	var r2 := Sim.run(g, 5, &"z_0_0", p, 20.0)
	assert_eq(r1["events"], r2["events"], "stejný seed, stejná osa")


func _first_time(events: Array, zone: StringName, state: int) -> float:
	for e: Dictionary in events:
		if e["type"] == "state" and e["zone"] == zone and e["state"] == state:
			return float(e["t"]) / 60.0
	return -1.0


func test_axis_20_minutes_default_windows() -> void:
	var g := _graph()
	var p := Model.default_params()
	for s in range(1, 6):
		var r := Sim.run(g, s, &"z_0_0", p, 20.0)
		var ev: Array = r["events"]
		var src: StringName = r["model"]["source"]
		var nervous := _first_time(ev, &"z_0_0", Model.ZoneState.NERVOUS)
		var chaos := _first_time(ev, &"z_0_0", Model.ZoneState.CHAOS)
		var src_fall := _first_time(ev, src, Model.ZoneState.FALLEN)
		var start_fall := _first_time(ev, &"z_0_0", Model.ZoneState.FALLEN)
		assert_true(nervous > 0.0 and nervous <= 1.0, "nervozita start do 1 min: %.2f (seed %d)" % [nervous, s])
		assert_true(chaos >= 2.0 and chaos <= 4.0, "chaos start kolem 3 min: %.2f (seed %d)" % [chaos, s])
		assert_true(src_fall >= 8.0 and src_fall <= 10.0, "zdroj padne kolem 9: %.2f (seed %d)" % [src_fall, s])
		assert_true(start_fall >= 12.0 and start_fall <= 16.0, "fronta v zóně hráče 12–16: %.2f (seed %d)" % [start_fall, s])
		var last_fall: float = 0.0
		for id in Graph.ids(g):
			last_fall = maxf(last_fall, _first_time(ev, id, Model.ZoneState.FALLEN))
		assert_true(last_fall > 0.0 and last_fall <= 19.0, "vše padlo do 19: %.2f (seed %d)" % [last_fall, s])


func test_spread_speed_halves_axis() -> void:
	var g := _graph()
	var p := Model.default_params()
	var a := Sim.run(g, 2, &"z_0_0", p, 20.0)
	p["tune_spread_speed"] = 2.0
	var b := Sim.run(g, 2, &"z_0_0", p, 20.0)
	var src: StringName = a["model"]["source"]
	var ta := _first_time(a["events"], src, Model.ZoneState.FALLEN)
	var tb := _first_time(b["events"], src, Model.ZoneState.FALLEN)
	assert_true(tb < ta * 0.7, "rychlost 2 zkrátí osu: %.1f → %.1f" % [ta, tb])


## Kolo 2 (rozhodnutí producenta): boti berou seedy s navzájem různým pořadím pádu zón, jinak by pět seedů
## nebylo pět nezávislých pokusů (v kole 1 daly seedy 1–5 jen dva průběhy).
func test_distinct_seeds_have_distinct_fall_order() -> void:
	var g := _graph(3, 2)
	var p := Model.default_params()
	p["tune_spread_speed"] = 2.0
	var seeds := Sim.distinct_seeds(g, &"z_0_0", &"z_2_1", 3, p, 30.0)
	assert_true(seeds.size() >= 2, "aspoň dva různé průběhy")
	assert_eq(seeds[0], 1, "první je seed 1")
	var seen: Dictionary = {}
	for s in seeds:
		var sig := Sim.fall_order(g, s, &"z_0_0", p, 30.0, &"", &"z_2_1")
		assert_true(not seen.has(sig), "seed %d má jiné pořadí pádu než předchozí (%s)" % [s, sig])
		seen[sig] = true


## Když různých průběhů není dost (město 2 × 2 má jen 2 kandidáty zdroje), doplní se seedy střídavě po průbězích.
func test_distinct_seeds_fill_round_robin_when_orders_run_out() -> void:
	var g := _graph()
	var p := Model.default_params()
	p["tune_spread_speed"] = 2.0
	var seeds := Sim.distinct_seeds(g, &"z_0_0", &"z_1_1", 5, p, 30.0, &"", 40)
	assert_eq(seeds.size(), 5, "pět seedů i při dvou průbězích")
	var per: Dictionary = {}
	for s in seeds:
		var sig := Sim.fall_order(g, s, &"z_0_0", p, 30.0, &"", &"z_1_1")
		per[sig] = int(per.get(sig, 0)) + 1
	var counts: Array = per.values()
	assert_true(per.size() >= 2, "oba průběhy zastoupené")
	assert_true(int(counts.max()) - int(counts.min()) <= 1, "průběhy rovnoměrně: %s" % str(per))


## BUG-42: časy osy (spec start_a_finale ř. 30) běží `tune_spread_speed`krát rychleji než reálné `t` modelu.
func test_axis_time_scales_model_time_by_spread_speed() -> void:
	var m: Dictionary = {"t": 300.0}
	assert_almost_eq(Model.axis_time(m, 2.0), 600.0, 0.001, "při rychlosti 2 je 300 s reálně 600 s osy")
	assert_almost_eq(Model.axis_time(m, 1.0), 300.0, 0.001, "při rychlosti 1 se osa kryje s reálným časem")
	assert_almost_eq(Model.axis_time({}, 2.0), 0.0, 0.001, "prázdný model (před sestavením) je na začátku osy")
