extends "res://tests/test_case.gd"
## Žízeň, kohoutek, batoh a hledání (0.0.6, docs/design/loot.md, pravidla 4–5, 11, 23–29).

const Thirst := preload("res://scripts/loot/thirst.gd")
const Supply := preload("res://scripts/loot/water_supply.gd")
const Graph := preload("res://scripts/spread/zone_graph.gd")
const Model := preload("res://scripts/spread/spread_model.gd")
const Util := preload("res://scripts/spread/utility_state.gd")
const GridTest := preload("res://tests/test_zone_graph.gd")
const Inv := preload("res://scripts/loot/inventory_logic.gd")
const Search := preload("res://scripts/loot/search_logic.gd")
const LootState := preload("res://scripts/loot/loot_state.gd")
const Carry := preload("res://scripts/items/carry.gd")


func _grow(state: Dictionary, seconds: float) -> Dictionary:
	var s := state
	for i in int(seconds * 10.0):
		s = Thirst.step(s, 0.1, 720.0, 40.0, 75.0)
	return s


func test_thirst_grows_linearly_and_caps() -> void:
	var s := Thirst.initial()
	assert_almost_eq(float(s["value"]), 0.0)
	s = Thirst.step(s, 72.0, 720.0, 40.0, 75.0)
	assert_almost_eq(float(s["value"]), 10.0, 0.001, "100 / 720 za sekundu")
	s = Thirst.step(s, 5000.0, 720.0, 40.0, 75.0)
	assert_almost_eq(float(s["value"]), 100.0, 0.001, "maximum 100")
	assert_eq(int(s["band"]), Thirst.Band.PARCHED, "vyschlý zůstane, žízeň nezabíjí")


func test_bands_thresholds_and_parched_time() -> void:
	var s := _grow(Thirst.initial(), 280.0)
	assert_eq(int(s["band"]), Thirst.Band.FRESH, "před 40 body")
	s = _grow(s, 20.0)
	assert_eq(int(s["band"]), Thirst.Band.THIRSTY, "po 288 s")
	s = _grow(s, 250.0)
	assert_eq(int(s["band"]), Thirst.Band.PARCHED, "po ~9 min")


func test_band_hysteresis_on_drinking() -> void:
	assert_eq(Thirst.band_for(41.0, Thirst.Band.FRESH, 40.0, 75.0), Thirst.Band.THIRSTY)
	assert_eq(Thirst.band_for(38.0, Thirst.Band.THIRSTY, 40.0, 75.0), Thirst.Band.THIRSTY, "5 bodů hystereze")
	assert_eq(Thirst.band_for(34.9, Thirst.Band.THIRSTY, 40.0, 75.0), Thirst.Band.FRESH)
	assert_eq(Thirst.band_for(72.0, Thirst.Band.PARCHED, 40.0, 75.0), Thirst.Band.PARCHED)
	assert_eq(Thirst.band_for(69.0, Thirst.Band.PARCHED, 40.0, 75.0), Thirst.Band.THIRSTY)
	assert_eq(Thirst.band_for(5.0, Thirst.Band.PARCHED, 40.0, 75.0), Thirst.Band.FRESH, "velké napití přes dvě pásma")
	assert_eq(Thirst.band_for(90.0, Thirst.Band.FRESH, 40.0, 75.0), Thirst.Band.PARCHED, "skok nahoru")


func test_drink_lowers_value_not_below_zero() -> void:
	var s := {"value": 80.0, "band": Thirst.Band.PARCHED}
	s = Thirst.drink(s, 35.0, 40.0, 75.0)
	assert_almost_eq(float(s["value"]), 45.0)
	assert_eq(int(s["band"]), Thirst.Band.THIRSTY)
	s = Thirst.drink(s, 100.0, 40.0, 75.0)
	assert_almost_eq(float(s["value"]), 0.0)
	assert_eq(int(s["band"]), Thirst.Band.FRESH)
	var t := Thirst.drink_all({"value": 99.0, "band": Thirst.Band.PARCHED}, 40.0, 75.0)
	assert_almost_eq(float(t["value"]), 0.0, 0.0001, "kohoutek srazí na 0")


func test_effects_on_stamina_only() -> void:
	assert_almost_eq(Thirst.regen_mult(Thirst.Band.FRESH, 0.85, 0.7), 1.0)
	assert_almost_eq(Thirst.regen_mult(Thirst.Band.THIRSTY, 0.85, 0.7), 0.85)
	assert_almost_eq(Thirst.regen_mult(Thirst.Band.PARCHED, 0.85, 0.7), 0.7)
	assert_almost_eq(Thirst.stamina_cap(Thirst.Band.THIRSTY, 70.0), 100.0)
	assert_almost_eq(Thirst.stamina_cap(Thirst.Band.PARCHED, 70.0), 70.0)


func test_cough_interval_is_seeded_within_thirty_percent() -> void:
	for i in 30:
		var a := Thirst.cough_interval(5, i, 30.0)
		assert_eq(a, Thirst.cough_interval(5, i, 30.0), "stejný seed, stejný interval")
		assert_true(a >= 21.0 and a <= 39.0, "±30 %% (%.1f)" % a)
	assert_true(Thirst.cough_interval(5, 0, 30.0) != Thirst.cough_interval(5, 1, 30.0))


func test_cough_step_only_when_parched_and_telegraphs() -> void:
	var r := Thirst.cough_step(10.0, 1.0, Thirst.Band.THIRSTY)
	assert_almost_eq(float(r["left"]), 10.0, 0.0001, "časovač stojí")
	assert_true(not bool(r["cough"]))
	r = Thirst.cough_step(0.3, 0.1, Thirst.Band.PARCHED)
	assert_true(bool(r["telegraph"]), "0,25 s před hlukem se ohlásí")
	assert_true(not bool(r["cough"]))
	r = Thirst.cough_step(0.1, 0.2, Thirst.Band.PARCHED)
	assert_true(bool(r["cough"]))
	r = Thirst.cough_step(5.0, 0.1, Thirst.Band.PARCHED)
	assert_true(not bool(r["telegraph"]) and not bool(r["cough"]))


func test_water_supply_follows_zone_state() -> void:
	# Bez šíření rozhoduje příznak (aréna), s šířením stav zóny a patro (0.0.9b).
	assert_true(Supply.is_on(&"x", 0, 9999.0), "bez modelu teče vždy")
	assert_true(not Supply.is_on(&"x", 0, 0.0, {}, false), "příznak „neteče“")
	var g := Graph.from_zones(GridTest.grid_zones(2, 1, 100.0))
	var up := Util.default_params()
	var m := Model.new_model(g, 1, &"z_1_0", Model.default_params(), &"z_0_0", &"z_1_0")
	m["t"] = 100.0
	Model.force_fall(m, &"z_0_0")  # proud v z_1_0 padne ve 160 s
	var ctx := {"model": m, "graph": g, "params": up}
	assert_true(Supply.is_on(&"z_1_0", 0, 399.0, ctx))
	assert_true(not Supply.is_on(&"z_1_0", 0, 400.0, ctx), "přízemí vyschne 160 + 240")
	assert_true(not Supply.is_on(&"z_1_0", 4, 160.0, ctx), "4. patro bez rezervy")
	assert_true(not Supply.is_on(&"z_0_0", 0, 100.0, ctx), "padlá zóna bez vody ihned")


func test_inventory_pickup_routes() -> void:
	var slots := Inv.empty_slots(2)
	# Prázdná ruka bere první (zbraň po ruce jako v 0.0.3d).
	var r := Inv.pickup("nuz", Carry.Class.PACK, slots, null, true)
	assert_eq(r["result"], &"hand")
	assert_eq(r["hand"], "nuz")
	# Ruka plná: pack-věc do prvního volného místa.
	r = Inv.pickup("voda", Carry.Class.PACK, r["slots"], "nuz", true)
	assert_eq(r["result"], &"slot")
	assert_eq(r["slot"], 0)
	r = Inv.pickup("kompot", Carry.Class.PACK, r["slots"], "nuz", true)
	assert_eq(r["slot"], 1)
	# Plno i ruka: výměna s rukou, stará věc spadne.
	r = Inv.pickup("bateri", Carry.Class.PACK, r["slots"], "nuz", true)
	assert_eq(r["result"], &"swap")
	assert_eq(r["dropped"], "nuz")
	assert_eq(r["hand"], "bateri")
	assert_eq(Inv.count(r["slots"]), 2, "batoh se nezměnil")


func test_inventory_hands_class_and_push() -> void:
	var slots := Inv.empty_slots(2)
	var r := Inv.pickup("kanystr", Carry.Class.HANDS, slots, "nuz", true)
	assert_eq(r["result"], &"hand", "velká věc do rukou")
	assert_eq(r["hand"], "kanystr")
	assert_eq(r["slots"][0], "nuz", "nůž z ruky se uložil do batohu")
	r = Inv.pickup("prkna", Carry.Class.HANDS, [null], "lat", false)
	assert_eq(r["result"], &"swap", "lať nejde do batohu: výměna")
	assert_eq(r["dropped"], "lat")
	r = Inv.pickup("agregat", Carry.Class.PUSH, slots, null, true)
	assert_eq(r["result"], &"deny", "příliš těžké")
	assert_eq(r["hand"], null)


func test_inventory_slot_keys() -> void:
	var slots: Array = ["voda", null, "nuz"]
	var r := Inv.swap_slot(slots, null, true, 0)
	assert_true(bool(r["ok"]))
	assert_eq(r["hand"], "voda", "prázdná ruka vezme")
	assert_eq(r["slots"][0], null)
	r = Inv.swap_slot(slots, "pan", true, 1)
	assert_eq(r["slots"][1], "pan", "prázdné místo uloží")
	assert_eq(r["hand"], null)
	r = Inv.swap_slot(slots, "pan", true, 2)
	assert_eq(r["hand"], "nuz", "vymění")
	assert_eq(r["slots"][2], "pan")
	r = Inv.swap_slot(slots, null, true, 1)
	assert_true(not bool(r["ok"]), "prázdná ruka i místo = gesto nejde")
	r = Inv.swap_slot(slots, "kanystr", false, 0)
	assert_true(not bool(r["ok"]), "náklad do batohu nejde")
	r = Inv.swap_slot(slots, null, true, 7)
	assert_true(not bool(r["ok"]), "mimo batoh")
	assert_eq(slots[0], "voda", "vstupní pole se nemění")


func test_search_progress_holds_when_paused() -> void:
	var r := Search.step(0.0, 0.5, true, 2.0)
	assert_almost_eq(float(r["progress"]), 0.25)
	assert_true(bool(r["started"]) and not bool(r["done"]))
	var paused := Search.step(float(r["progress"]), 1.0, false, 2.0)
	assert_almost_eq(float(paused["progress"]), 0.25, 0.0001, "postup se drží")
	assert_true(not bool(paused["started"]))
	r = Search.step(float(paused["progress"]), 1.5, true, 2.0)
	assert_true(bool(r["done"]))
	assert_almost_eq(float(r["progress"]), 1.0)
	assert_true(not bool(Search.step(1.0, 1.0, true, 2.0)["done"]), "hotovo se nehlásí dvakrát")


func test_search_time_noise_and_nearest() -> void:
	assert_almost_eq(Search.duration(2.0, 1.5), 3.0)
	assert_almost_eq(Search.noise_radius(5.0, 1.3), 6.5)
	assert_true(Search.moving(1.0) and not Search.moving(0.1))
	var pts: Array[Vector3] = [Vector3(5, 0, 0), Vector3(1, 3, 0.5), Vector3(0, 0, 4)]
	assert_eq(Search.nearest(Vector3.ZERO, pts, 1.5), 1, "výška se ignoruje")
	assert_eq(Search.nearest(Vector3(10, 0, 10), pts, 1.5), -1)


func test_loot_state_tracks_containers() -> void:
	LootState.reset()
	assert_eq(LootState.state_of("a"), LootState.State.CLOSED)
	assert_true(LootState.set_state("a", LootState.State.SEARCHED, ["voda"]))
	assert_true(not LootState.set_state("a", LootState.State.SEARCHED, ["voda"]), "beze změny")
	assert_eq(LootState.state_of("a"), LootState.State.SEARCHED)
	assert_eq(LootState.items_of("a"), ["voda"])
	assert_eq(LootState.searched_count(), 1)
	LootState.reset()
	assert_eq(LootState.searched_count(), 0)
