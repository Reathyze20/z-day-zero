extends "res://tests/test_case.gd"
## Den / noc (docs/design/den_noc.md): hodiny, fáze, ztmavení.

const Graph := preload("res://scripts/spread/zone_graph.gd")
const ZoneTests := preload("res://tests/test_zone_graph.gd")
const Model := preload("res://scripts/spread/spread_model.gd")
const Sim := preload("res://scripts/spread/spread_sim.gd")


func _p() -> Dictionary:
	return DayClock.default_params()


func test_daylight_curve_matches_axis() -> void:
	var p := _p()
	assert_almost_eq(DayClock.daylight(0.0, p), 1.0)
	assert_almost_eq(DayClock.daylight(600.0, p), 1.0)
	assert_almost_eq(DayClock.daylight(660.0, p), 0.5, 0.001, "střed soumraku")
	assert_almost_eq(DayClock.daylight(720.0, p), 0.0)
	assert_almost_eq(DayClock.daylight(840.0, p), 0.0)
	assert_almost_eq(DayClock.daylight(960.0, p), 0.0)
	assert_almost_eq(DayClock.daylight(1050.0, p), 0.5, 0.001, "střed svítání")
	assert_almost_eq(DayClock.daylight(1140.0, p), 1.0)
	assert_almost_eq(DayClock.daylight(5000.0, p), 1.0)


func test_daylight_monotone_in_dusk_and_dawn() -> void:
	var p := _p()
	var prev := 1.0
	for t in range(600, 721):
		var d := DayClock.daylight(float(t), p)
		assert_true(d <= prev + 0.000001, "soumrak klesá, t=%d" % t)
		prev = d
	for t in range(960, 1141):
		var d := DayClock.daylight(float(t), p)
		assert_true(d >= prev - 0.000001, "svítání roste, t=%d" % t)
		prev = d


func test_phase_boundaries_and_never_returns() -> void:
	var p := _p()
	assert_eq(DayClock.phase(0.0, p), DayClock.Phase.DAY)
	assert_eq(DayClock.phase(599.9, p), DayClock.Phase.DAY)
	assert_eq(DayClock.phase(600.0, p), DayClock.Phase.DUSK)
	assert_eq(DayClock.phase(720.0, p), DayClock.Phase.NIGHT)
	assert_eq(DayClock.phase(960.0, p), DayClock.Phase.DAWN)
	assert_eq(DayClock.phase(1140.0, p), DayClock.Phase.DAY)
	var last := -1
	for t in range(0, 1501):
		var ph := DayClock.phase(float(t), p)
		assert_true(ph >= 0, "fáze platná")
		# DEN po svítání je znovu DEN, pořadí se hlídá do konce svítání.
		if t < 1140:
			assert_true(int(ph) >= last, "fáze se nevrací, t=%d" % t)
			last = int(ph)


func test_phase_names() -> void:
	assert_eq(DayClock.phase_name(DayClock.Phase.DUSK), "SOUMRAK")
	assert_eq(DayClock.phase_name(DayClock.Phase.DAWN), "SVÍTÁNÍ")


func test_clock_time_follows_spread() -> void:
	assert_almost_eq(DayClock.clock_time(100.0, 0.0, 2.0, true), 200.0)
	assert_almost_eq(DayClock.clock_time(100.0, 0.0, 2.0, false), 100.0)
	assert_almost_eq(DayClock.clock_time(100.0, 700.0, 1.0, true), 800.0, 0.001, "start v noci")


func test_phase_start_times_for_jumps() -> void:
	var p := _p()
	assert_almost_eq(DayClock.phase_start(DayClock.Phase.DUSK, p), 600.0)
	assert_almost_eq(DayClock.phase_start(DayClock.Phase.NIGHT, p), 720.0)
	assert_almost_eq(DayClock.phase_start(DayClock.Phase.DAWN, p), 960.0)
	for ph in [DayClock.Phase.DUSK, DayClock.Phase.NIGHT, DayClock.Phase.DAWN]:
		assert_eq(DayClock.phase(DayClock.phase_start(ph, p), p), ph, "skok dá stejnou fázi")


func test_lighting_luma_never_below_minimum() -> void:
	var p := _p()
	var night := Color("3A4660")
	for t in range(0, 1501):
		var luma := DayClock.lighting_luma(DayClock.daylight(float(t), p), night, 0.28)
		assert_true(luma >= 0.28 - 0.0001, "jas t=%d: %.3f" % [t, luma])
		assert_true(luma <= 1.0001, "jas nad denním t=%d" % t)
	assert_almost_eq(DayClock.lighting_luma(1.0, night, 0.28), 1.0)
	assert_almost_eq(DayClock.lighting_luma(0.0, night, 0.28), 0.28, 0.001)


func test_night_light_color_is_bluish_tint() -> void:
	var c := DayClock.night_tint(Color("3A4660"))
	assert_true(c.b > c.g and c.g > c.r, "šedomodrá")
	assert_almost_eq(maxf(c.r, maxf(c.g, c.b)), 1.0, 0.0001, "odstín bez jasu")


func test_blend_color_endpoints() -> void:
	var day := Color(1.0, 0.95, 0.9)
	var night := Color("3A4660")
	assert_eq(DayClock.light_color(day, night, 1.0, 0.0), day, "den beze změny")
	var n := DayClock.light_color(day, night, 0.0, 0.0)
	assert_true(n.b > n.r, "noc modrá")


func test_shade_tint_shared_with_senses() -> void:
	var player_default := Color(0.10, 0.12, 0.18)
	assert_true(absf(DayClock.SHADE_TINT.r - player_default.r) < 0.01 and absf(DayClock.SHADE_TINT.b - player_default.b) < 0.01,
		"stejný odstín jako ztmavení Smyslů #1A1F2E")


func test_settings_relations() -> void:
	var p := _p()
	var total: float = float(p["dusk_start"]) + float(p["dusk_len"]) + float(p["night_len"]) + float(p["dawn_len"])
	assert_true(total <= 1500.0, "osa do 1500 s")
	assert_true(DayClock.settings_valid({"night_view_factor": 0.6, "night_min_luma": 0.28, "conceal_effect": 0.8,
		"conceal_dark": 0.35, "conceal_still": 0.2, "night_pause": 0.5}))
	assert_true(not DayClock.settings_valid({"night_view_factor": 0.0, "night_min_luma": 0.28, "conceal_effect": 0.8,
		"conceal_dark": 0.35, "conceal_still": 0.2, "night_pause": 0.5}))


func test_front_timing_vs_night() -> void:
	# Pravidlo 3: fronta vyrazí do konce soumraku (je slyšet) a vstoupí do zóny hráče v plné noci.
	var p := _p()
	var g := Graph.from_zones(ZoneTests.grid_zones(2, 2, 200.0))
	var params := Model.default_params()
	for s in [1, 2, 3, 4, 5]:
		var run := Sim.run(g, s, &"z_0_0", params, 20.0)
		var src: StringName = run["model"]["source"]
		var src_fall := _first_time(run["events"], src, Model.ZoneState.FALLEN) * 60.0
		var start_fall := _first_time(run["events"], &"z_0_0", Model.ZoneState.FALLEN) * 60.0
		assert_true(src_fall <= float(p["dusk_start"]) + float(p["dusk_len"]), "fronta vyrazí do konce soumraku: %.0f (seed %d)" % [src_fall, s])
		assert_true(DayClock.phase(start_fall, p) == DayClock.Phase.NIGHT, "vstup do zóny hráče v noci: %.0f s (seed %d)" % [start_fall, s])


func _first_time(events: Array, zone: StringName, state: int) -> float:
	for e: Dictionary in events:
		if e["type"] == "state" and e["zone"] == zone and e["state"] == state:
			return float(e["t"]) / 60.0
	return -1.0


# --- Krok 2: dohled, skrytost, aktivita ---------------------------------------

func _conceal_p() -> Dictionary:
	return {"conceal_dark": 0.35, "conceal_still": 0.2}


func test_view_range_factor_blends_with_night() -> void:
	assert_almost_eq(DayClock.view_range_factor(1.0, 0.6), 1.0, 0.0001, "den bez změny")
	assert_almost_eq(DayClock.view_range_factor(0.0, 0.6), 0.6, 0.0001)
	assert_almost_eq(DayClock.view_range_factor(0.5, 0.6), 0.8, 0.0001)
	assert_almost_eq(DayClock.view_range_factor(0.0, 1.0), 1.0, 0.0001, "1,0 = bez efektu")


func test_effective_view_range_light_cancels_factor() -> void:
	assert_almost_eq(DayClock.effective_view_range(14.0, 0.6, false), 8.4, 0.0001)
	assert_almost_eq(DayClock.effective_view_range(14.0, 0.6, true), 14.0, 0.0001, "osvětlená postava plný dosah")
	assert_almost_eq(DayClock.effective_view_range(14.0, 1.0, false), 14.0, 0.0001)


func test_conceal_matrix() -> void:
	var p := _conceal_p()
	# Den: skrytost 0 při všech pozicích a rychlostech, ať je hráč ve světle, nebo ne.
	for still in [false, true]:
		for lit in [false, true]:
			assert_almost_eq(DayClock.conceal(1.0, still, lit, p), 0.0, 0.0001, "den still=%s lit=%s" % [still, lit])
	var night_moving := DayClock.conceal(0.0, false, false, p)
	var night_still := DayClock.conceal(0.0, true, false, p)
	assert_almost_eq(night_moving, 0.35, 0.0001)
	assert_almost_eq(night_still, 0.55, 0.0001)
	assert_true(night_still > night_moving, "stojí = nejvyšší")
	assert_almost_eq(DayClock.conceal(0.0, true, true, p), 0.0, 0.0001, "ve světle nula")
	for d in [0.0, 0.25, 0.5, 0.75, 1.0]:
		for still in [false, true]:
			var c := DayClock.conceal(d, still, false, p)
			assert_true(c >= 0.0 and c <= 1.0, "rozsah 0–1")


func test_conceal_capped_at_one() -> void:
	assert_almost_eq(DayClock.conceal(0.0, true, false, {"conceal_dark": 0.9, "conceal_still": 0.9}), 1.0, 0.0001)


func test_hide_spot_raises_concealment_within_one_meter() -> void:
	assert_almost_eq(DayClock.with_hide_spot(0.1, 0.8, 0.5), 0.8, 0.0001)
	assert_almost_eq(DayClock.with_hide_spot(0.1, 0.8, 1.5), 0.1, 0.0001, "dál než metr se nečte")
	assert_almost_eq(DayClock.with_hide_spot(0.9, 0.3, 0.5), 0.9, 0.0001, "nesnižuje")


func test_effective_sight_shortens_range_only() -> void:
	assert_almost_eq(DayClock.effective_sight(14.0, 0.0, 0.8), 14.0, 0.0001, "ve dne nic")
	assert_almost_eq(DayClock.effective_sight(14.0, 0.55, 0.8), 14.0 * (1.0 - 0.44), 0.0001)
	assert_true(DayClock.effective_sight(14.0, 1.0, 1.0) >= 0.0, "nikdy záporný dosah")
	# Blízký smysl a zorný úhel zůstanou: s dosahem 0 vidí `can_see` jen v `sense_radius`.
	var Brain := preload("res://scripts/zombie/zombie_brain.gd")
	var short := DayClock.effective_sight(14.0, 1.0, 1.0)
	assert_true(Brain.can_see(Vector3.ZERO, 0.0, Vector3(0, 0, -1.0), short, 0.78, 1.5, false), "dotek zůstává")
	assert_true(not Brain.can_see(Vector3.ZERO, 0.0, Vector3(0, 0, -6.0), short, 0.78, 1.5, false), "dosah zkrácen")


func test_activity_multipliers() -> void:
	assert_almost_eq(DayClock.wander_speed_mult(1.0, 1.25), 1.0, 0.0001)
	assert_almost_eq(DayClock.wander_speed_mult(0.0, 1.25), 1.25, 0.0001)
	assert_almost_eq(DayClock.wander_speed_mult(0.5, 1.25), 1.125, 0.0001)
	assert_almost_eq(DayClock.pause_mult(1.0, 0.5), 1.0, 0.0001)
	assert_almost_eq(DayClock.pause_mult(0.0, 0.5), 0.5, 0.0001)
	assert_almost_eq(DayClock.activity(1.0), 0.0, 0.0001)
	assert_almost_eq(DayClock.activity(0.0), 1.0, 0.0001)


func test_night_adds_no_zombies() -> void:
	# Pravidlo 22: cílové počty (kruh 50 m, hustota zóny, kvóty kruhu) na `daylight` nezávisejí.
	var Budget := preload("res://scripts/spread/spawn_budget.gd")
	var p := Model.default_params()
	var expected := {&"a": 2.6, &"b": 1.4}
	var day := [Model.circle_target(Model.ZoneState.CHAOS, p),
		Model.zone_density(Model.ZoneState.CHAOS, 412, 40000.0, p), Budget.circle_quotas(expected)]
	Events.daylight = 0.0
	var night := [Model.circle_target(Model.ZoneState.CHAOS, p),
		Model.zone_density(Model.ZoneState.CHAOS, 412, 40000.0, p), Budget.circle_quotas(expected)]
	Events.daylight = 1.0
	assert_eq(night, day, "stejné cílové počty ve dne i v noci")


func test_night_wander_stays_below_investigate_speed() -> void:
	# Noční bloudění (×1,25 i s rozptylem tempa) nesmí předehnat šetření, jinak by zombie neměla kam zrychlit.
	var Wander := preload("res://scripts/zombie/wander_logic.gd")
	var Z := preload("res://scenes/zombie/zombie.gd")
	var z: Variant = Z.new()
	var top: float = Wander.max_leg_speed(float(z.tune_wander_speed) * 1.25, float(z.tune_pace_variation))
	assert_true(top < float(z.tune_investigate_speed), "noční bloudění %.2f < šetření %.2f" % [top, z.tune_investigate_speed])
	z.free()


func test_view_reason_tma_when_only_night_hides() -> void:
	var View := preload("res://scripts/player/view_logic.gd")
	var eye := Vector3(0, 1, 0)
	var day := View.view_params(45.0, 100.0, 14.0, 7.0, 1.5)
	var dark := View.view_params(45.0, 100.0, 14.0 * 0.6, 7.0 * 0.6, 1.5)
	var target := Vector3(0, 0, -11.0)
	var z_day := View.view_zone(eye, 0.0, target, day)
	var z_dark := View.view_zone(eye, 0.0, target, dark)
	assert_true(View.is_seen(z_day) and not View.is_seen(z_dark), "11 m: ve dne vidět, v noci ne")
	assert_eq(View.night_zone(z_dark, z_day), View.Reason.TMA)
	assert_eq(View.reason_name(View.Reason.TMA), "TMA")
	# Skrytá i ve dne (za zády) zůstává ÚHEL, ne TMA.
	var behind := Vector3(0, 0, 8.0)
	assert_eq(View.night_zone(View.view_zone(eye, 0.0, behind, dark), View.view_zone(eye, 0.0, behind, day)),
		View.Reason.ANGLE)
	# Vidět v noci zůstává vidět.
	var near := Vector3(0, 0, -5.0)
	assert_eq(View.night_zone(View.view_zone(eye, 0.0, near, dark), View.view_zone(eye, 0.0, near, day)),
		View.view_zone(eye, 0.0, near, dark))


func test_sight_factor_matches_effective_sight() -> void:
	assert_almost_eq(DayClock.sight_factor(0.0, 0.8), 1.0, 0.0001)
	assert_almost_eq(DayClock.sight_factor(0.55, 0.8), 0.56, 0.0001)
	assert_almost_eq(DayClock.sight_factor(1.0, 0.8), 0.2, 0.0001)


# --- Krok 3: baterka a světlo --------------------------------------------------

func test_in_flashlight_cone_range_and_wall() -> void:
	var o := Vector3.ZERO
	assert_true(DayClock.in_flashlight(o, 0.0, Vector3(0, 0, -8), 50.0, 12.0, false), "před hráčem")
	assert_true(not DayClock.in_flashlight(o, 0.0, Vector3(0, 0, -13), 50.0, 12.0, false), "za dosahem")
	assert_true(not DayClock.in_flashlight(o, 0.0, Vector3(0, 0, 8), 50.0, 12.0, false), "za zády")
	assert_true(not DayClock.in_flashlight(o, 0.0, Vector3(8, 0, -8), 50.0, 12.0, false), "45° mimo kužel 25°")
	assert_true(DayClock.in_flashlight(o, 0.0, Vector3(3, 0, -8), 50.0, 12.0, false), "20° uvnitř")
	assert_true(not DayClock.in_flashlight(o, 0.0, Vector3(0, 0, -8), 50.0, 12.0, true), "zeď")
	assert_true(DayClock.in_flashlight(o, 0.0, Vector3(0.2, 0, 0.2), 50.0, 12.0, true), "hráč sám je ve světle")
	# Otočení pohledu: yaw 90° míří na −X.
	assert_true(DayClock.in_flashlight(o, PI * 0.5, Vector3(-8, 0, 0), 50.0, 12.0, false), "yaw otáčí kužel")


func test_battery_drains_and_stops_at_zero() -> void:
	assert_almost_eq(DayClock.battery_step(1.0, 15.0, 150.0, true), 0.9, 0.0001)
	assert_almost_eq(DayClock.battery_step(1.0, 15.0, 150.0, false), 1.0, 0.0001, "vypnutá nespotřebuje")
	assert_almost_eq(DayClock.battery_step(0.05, 100.0, 150.0, true), 0.0, 0.0001, "nikdy záporná")


func test_flicker_only_below_threshold_and_repeatable() -> void:
	for i in 200:
		assert_true(not DayClock.flicker_off(0.5, float(i) * 0.1, 3), "nad 15 % nebliká")
	assert_true(DayClock.flicker_off(0.0, 1.0, 3), "na nule nesvítí")
	var off := 0
	for i in 400:
		if DayClock.flicker_off(0.07, float(i) * 0.05, 3):
			off += 1
	assert_true(off > 0 and off < 400, "bliká, ale ne pořád (%d z 400)" % off)
	assert_eq(DayClock.flicker_off(0.07, 4.2, 3), DayClock.flicker_off(0.07, 4.2, 3), "deterministické")


func test_light_lures_only_at_night_when_on() -> void:
	assert_true(not DayClock.light_lures(1.0, 0.3, true), "ve dne neláká")
	assert_true(DayClock.light_lures(0.0, 0.3, true), "v noci láká")
	assert_true(not DayClock.light_lures(0.0, 0.3, false), "vypnutá neláká")
	assert_true(not DayClock.light_lures(0.8, 0.3, true), "n = 0,2 pod prahem")


func test_in_pool_is_flat_circle() -> void:
	assert_true(DayClock.in_pool(Vector3(10, 0, 10), Vector3(13, 5, 12), 5.0), "výška se nepočítá")
	assert_true(not DayClock.in_pool(Vector3(10, 0, 10), Vector3(16, 0, 10), 5.0))


func test_light_never_starts_chase() -> void:
	# Světelný zdroj není hráč ani zombie, takže mozek ho bere jako OTHER: krok hráče (CHASE) se z něj nespustí.
	var Brain := preload("res://scripts/zombie/zombie_brain.gd")
	var src := Node.new()
	assert_eq(Brain.noise_source_kind(src, null), Brain.NoiseSource.OTHER)
	assert_true(not Brain.step_starts_chase(Brain.NoiseSource.OTHER, true, false, 1.0, 5.0))
	src.free()


func test_lure_enum_values() -> void:
	var Brain := preload("res://scripts/zombie/zombie_brain.gd")
	assert_eq(Brain.Lure.NONE, 0)
	assert_true(Brain.Lure.NOISE != Brain.Lure.LIGHT)
	assert_eq(Brain.lure_name(Brain.Lure.LIGHT), "světlo")
