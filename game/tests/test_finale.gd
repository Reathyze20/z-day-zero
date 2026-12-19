extends "res://tests/test_case.gd"
## Start a finále (0.0.10, start_a_finale.md).

const Fl := preload("res://scripts/finale/finale_logic.gd")
const Gate := preload("res://scripts/finale/evac_gate.gd")
const CityPlan := preload("res://scripts/city/city_plan.gd")
const Brain := preload("res://scripts/neighbour/neighbour_brain.gd")


func test_evac_opens_at_dawn_after_front_done() -> void:
	assert_eq(Fl.evac_state(100.0, false, false, 1080.0), Fl.EvacState.ANNOUNCED, "před svítáním čeká")
	assert_eq(Fl.evac_state(100.0, true, false, 1080.0), Fl.EvacState.ANNOUNCED, "svítá, ale fronta ještě není")
	assert_eq(Fl.evac_state(100.0, true, true, 1080.0), Fl.EvacState.OPEN, "svítá a fronta skončila")


func test_evac_opens_by_failsafe() -> void:
	assert_eq(Fl.evac_state(1079.0, false, false, 1080.0), Fl.EvacState.ANNOUNCED)
	assert_eq(Fl.evac_state(1080.0, false, false, 1080.0), Fl.EvacState.OPEN, "pojistka otevře i bez svítání")


func test_departed_after_wait() -> void:
	assert_true(not Fl.is_departed(500.0, -1.0, 150.0), "neotevřeno = neodjelo")
	assert_true(not Fl.is_departed(1100.0, 1000.0, 150.0))
	assert_true(Fl.is_departed(1150.0, 1000.0, 150.0))


func test_evac_next_is_one_way() -> void:
	var A: int = Fl.EvacState.ANNOUNCED
	var O: int = Fl.EvacState.OPEN
	var D: int = Fl.EvacState.DEPARTED
	assert_eq(Fl.evac_next(A, 100.0, false, true, -1.0, 1080.0, 150.0), A, "fronta bez svítání čeká")
	assert_eq(Fl.evac_next(A, 100.0, true, false, -1.0, 1080.0, 150.0), A, "svítání bez fronty čeká")
	assert_eq(Fl.evac_next(A, 100.0, true, true, -1.0, 1080.0, 150.0), O, "svítání + fronta otevře")
	assert_eq(Fl.evac_next(A, 1080.0, false, false, -1.0, 1080.0, 150.0), O, "pojistka otevře")
	assert_eq(Fl.evac_next(O, 1100.0, false, false, 1000.0, 1080.0, 150.0), O, "otevřeno ještě čeká")
	assert_eq(Fl.evac_next(O, 1150.0, false, false, 1000.0, 1080.0, 150.0), D, "po čekání odjede")
	assert_eq(Fl.evac_next(D, 0.0, false, false, -1.0, 1080.0, 150.0), D, "odjetí je konečné")
	assert_eq(Fl.evac_next(O, 0.0, false, false, 0.0, 1080.0, 150.0), O, "otevřeno se nevrací zpět")


func test_pick_evac_gate_in_range_else_nearest_to_range() -> void:
	var c := [{"id": 0, "dist": 90.0}, {"id": 1, "dist": 160.0}, {"id": 2, "dist": 230.0}, {"id": 3, "dist": 420.0}]
	assert_eq(Fl.pick_evac_gate(c, 150.0, 300.0), {"id": 2, "fallback": false}, "v rozsahu nejblíž jeho středu")
	assert_eq(Fl.pick_evac_gate([c[0], c[3]], 150.0, 300.0), {"id": 0, "fallback": true}, "mimo rozsah nejblíž k němu")
	assert_eq(Fl.pick_evac_gate([{"id": 5, "dist": 200.0}, {"id": 4, "dist": 250.0}], 150.0, 300.0)["id"], 4,
		"remíza podle id")
	assert_eq(Fl.pick_evac_gate([], 150.0, 300.0), {}, "bez kandidátů nic")


func test_pick_zone_closest_to_target_excluding_start_and_home() -> void:
	var t := {&"a": 100.0, &"b": 560.0, &"c": 600.0, &"d": 900.0}
	assert_eq(Fl.pick_dispensary_zone(t, [], 570.0), &"b")
	assert_eq(Fl.pick_dispensary_zone(t, [&"b"], 570.0), &"c", "vyloučená se přeskočí")
	assert_eq(Fl.pick_dispensary_zone({&"x": 570.0, &"y": 570.0}, [], 570.0), &"x", "remíza abecedně")
	assert_eq(Fl.pick_dispensary_zone({}, [], 570.0), &"", "nic k výběru")


func test_pick_building_nearest_within_range_else_fallback() -> void:
	var bs: Array = [
		{"id": &"b1", "zone": &"z1", "dist": 200.0},
		{"id": &"b2", "zone": &"z1", "dist": 120.0},
		{"id": &"b3", "zone": &"z2", "dist": 90.0},
		{"id": &"b4", "zone": &"z1", "dist": 400.0},
	]
	var r: Dictionary = Fl.pick_dispensary_building(bs, &"z1", [&"home"], 250.0)
	assert_eq(r["id"], &"b2")
	assert_true(not r["fallback"])
	var f: Dictionary = Fl.pick_dispensary_building(bs, &"z1", [&"z2"], 100.0)
	assert_eq(f["id"], &"b2", "mimo dosah: nejbližší v povolené zóně")
	assert_true(f["fallback"])
	assert_true(Fl.pick_dispensary_building([], &"z1", [], 250.0).is_empty())


func test_dispensary_window() -> void:
	assert_true(not Fl.dispensary_open(false, 0, 3), "před hlášením zavřeno")
	assert_true(Fl.dispensary_open(true, 2, 3), "v chaosu ještě otevřeno")
	assert_true(not Fl.dispensary_open(true, 3, 3), "pád zavře")


func test_intro_phase() -> void:
	assert_eq(Fl.intro_phase(0.0, 4.0, 6.0), Fl.IntroPhase.CAPTION)
	assert_eq(Fl.intro_phase(3.9, 4.0, 6.0), Fl.IntroPhase.CAPTION)
	assert_eq(Fl.intro_phase(4.0, 4.0, 6.0), Fl.IntroPhase.HINT)
	assert_eq(Fl.intro_phase(9.9, 4.0, 6.0), Fl.IntroPhase.HINT)
	assert_eq(Fl.intro_phase(10.0, 4.0, 6.0), Fl.IntroPhase.NONE)
	assert_eq(Fl.intro_phase(4.0, 4.0, 0.0), Fl.IntroPhase.NONE, "nápověda vypnutá")


func test_fall_times_from_events() -> void:
	var ev: Array = [{"type": "state", "zone": &"a", "state": 1, "t": 10.0},
		{"type": "state", "zone": &"a", "state": 3, "t": 300.0},
		{"type": "front_entered", "zone": &"b", "t": 400.0},
		{"type": "state", "zone": &"b", "state": 3, "t": 400.0},
		{"type": "state", "zone": &"a", "state": 3, "t": 500.0}]
	var t: Dictionary = Fl.fall_times(ev, 3)
	assert_eq(t.size(), 2, "jen padlé zóny")
	assert_almost_eq(float(t[&"a"]), 300.0, 0.001, "platí první pád")
	assert_almost_eq(float(t[&"b"]), 400.0, 0.001)


func test_choose_dispensary_combines_zone_and_building() -> void:
	var times := {&"start": 100.0, &"home": 560.0, &"z1": 580.0, &"z2": 900.0}
	var bs: Array = [{"id": 1, "zone": &"z1", "dist": 120.0}, {"id": 2, "zone": &"z2", "dist": 50.0}]
	var r: Dictionary = Fl.choose_dispensary(times, bs, &"start", &"home", 570.0, 250.0)
	assert_eq(r["zone"], &"z1", "zóna nejblíž cíli mimo start a domov")
	assert_eq(r["id"], 1)
	assert_true(not r["fallback"])
	var far: Dictionary = Fl.choose_dispensary(times, bs, &"start", &"home", 570.0, 100.0)
	assert_eq(far["id"], 2, "bez budovy v dosahu nejbližší v jiné zóně")
	assert_true(far["fallback"])
	assert_true(Fl.choose_dispensary({}, bs, &"start", &"home", 570.0, 250.0).is_empty(), "bez předpovědi nic")


func test_place_label_and_close_condition() -> void:
	assert_eq(Fl.place_label("Konzum", "Husova"), "Konzum", "jméno budovy má přednost")
	assert_eq(Fl.place_label("", "Husova"), "budova v ulici Husova")
	assert_eq(Fl.place_label("", ""), "budova civilní obrany")
	assert_true(Fl.can_close(false, false), "nikdo uvnitř, mimo záběr")
	assert_true(not Fl.can_close(true, false), "hráč uvnitř")
	assert_true(not Fl.can_close(false, true), "pulty v záběru")


func test_evac_gate_cut_and_trigger() -> void:
	# Zátaras na západní hranici výřezu (x = 0), uvnitř je +x.
	var box := CityPlan.segment_box("barricade", Vector2(0.6, -4.0), Vector2(0.6, 4.0))
	var slice := Rect2(0.0, -50.0, 100.0, 100.0)
	var parts := Gate.cut_gap(box, 3.0)
	assert_eq(parts.size(), 2, "zátaras se rozdělí na dva kusy")
	assert_almost_eq(float(parts[0]["length"]) + float(parts[1]["length"]), 5.0, 0.001, "mezera 3 m")
	assert_eq(parts[0]["kind"], &"barricade")
	var gate := Gate.from_box(box, slice, 3.0)
	assert_true((gate["inward"] as Vector2).is_equal_approx(Vector2(1.0, 0.0)), "dovnitř výřezu")
	assert_true(Gate.in_trigger(gate, Vector2(0.4, 1.0)), "v mezeře je spouštěcí plocha")
	assert_true(not Gate.in_trigger(gate, Vector2(2.0, 0.0)), "před zátarasem ještě ne")
	assert_true(not Gate.in_trigger(gate, Vector2(0.4, 2.0)), "za krajem mezery ne")
	assert_true(not Gate.in_trigger(gate, Vector2(-5.0, 0.0)), "daleko za zátarasem už ne (plocha má hloubku)")
	assert_eq(Gate.cut_gap(CityPlan.segment_box("barricade", Vector2.ZERO, Vector2(0.0, 3.0)), 3.0).size(), 0,
		"krátký zátaras zmizí celý")


func test_evac_label() -> void:
	assert_eq(Fl.evac_label("Pražská"), "zátaras v ulici Pražská")
	assert_eq(Fl.evac_label(""), "zátaras na okraji města")


func test_outcome_title_for_end_screen() -> void:
	assert_eq(Fl.outcome_title(Brain.Outcome.EVACUATED), "Evakuován")
	assert_eq(Fl.outcome_title(Brain.Outcome.DEAD), "Kousnut")
	assert_eq(Fl.outcome_title(Brain.Outcome.STAYED), "Zůstal ve městě")
	assert_eq(Fl.outcome_title(Brain.Outcome.RUNNING), "", "běh bez konce obrazovku nemá")


func test_end_summary_lines() -> void:
	var lines := Fl.end_summary("CZ-7K3QX", 725.4, true, false)
	assert_eq(lines.size(), 4)
	assert_eq(lines[0], "Seed: CZ-7K3QX")
	assert_eq(lines[1], "Doba běhu: 12:05")
	assert_eq(lines[2], "Ve výdejně: ano")
	assert_eq(lines[3], "Frontu přečkal doma: ne")
	assert_eq(Fl.end_summary("CZ-AAAAA", 3725.0, false, true)[1], "Doba běhu: 62:05", "minuty se nepřetáčejí")
	assert_eq(Fl.end_summary("CZ-AAAAA", 5.0, false, true)[3], "Frontu přečkal doma: ano")


## BUG-42: výdejna porovnává časy pádu s `tune_opportunity_close_target_s` (osa), proto je převádí na osu.
func test_fall_times_on_axis_scale_with_spread_speed() -> void:
	var ev: Array = [{"type": "state", "zone": &"a", "state": 3, "t": 285.0}]
	assert_almost_eq(float(Fl.fall_times(ev, 3, 2.0)[&"a"]), 570.0, 0.001, "285 s reálně při rychlosti 2 je 570 s osy")
