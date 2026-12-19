extends "res://tests/test_case.gd"
## Boj jako volba (0.0.3e, docs/design/boj_jako_volba.md, pravidla 103–117): čas do zásahu, připravenost
## po zásahu, cyklus minutí, buffer, dokročení a tabulka akcí.

const Stats := preload("res://scripts/items/weapon_stats.gd")
const Item := preload("res://scripts/items/item_data.gd")
const Logic := preload("res://scripts/player/melee_logic.gd")
const ItemsTest := preload("res://tests/test_items.gd")


## Pravidlo 105: lehké zbraně (štítek `light_weapon`) mají čas do zásahu ≤ 0,2 s (nůž a láhev 0,13, lať 0,20),
## ostatní beze změny (páčidlo 0,37 s, židle 0,45 s).
func test_light_weapons_hit_within_two_tenths() -> void:
	var all := ItemsTest._all_stats()
	for id: StringName in [&"knife", &"bottle", &"lath"]:
		assert_true(float(all[id]["hit_time"]) <= 0.2001, "%s do zásahu %.3f s" % [id, all[id]["hit_time"]])
	assert_almost_eq(float(all[&"knife"]["hit_time"]), 0.13, 0.005, "nůž")
	assert_almost_eq(float(all[&"lath"]["hit_time"]), 0.20, 0.005, "lať")
	assert_almost_eq(float(all[&"crowbar"]["hit_time"]), 0.37, 0.01, "páčidlo beze změny")
	assert_almost_eq(float(all[&"chair"]["hit_time"]), 0.45, 0.01, "židle beze změny")



## Pravidlo 106: cyklus zásahu (čas do zásahu + připravenost) je u lehkých zbraní nůž 0,39, láhev 0,40, lať 0,62 s,
## u ostatních jako dnes (páčidlo 1,02 s). Připravenost nikdy nekratší než odraz.
func test_hit_cycle_and_rearm() -> void:
	var all := ItemsTest._all_stats()
	assert_almost_eq(float(all[&"knife"]["cycle"]), 0.39, 0.01, "nůž")
	assert_almost_eq(float(all[&"bottle"]["cycle"]), 0.40, 0.01, "láhev")
	assert_almost_eq(float(all[&"lath"]["cycle"]), 0.62, 0.01, "lať")
	assert_almost_eq(float(all[&"crowbar"]["cycle"]), 1.02, 0.01, "páčidlo beze změny")
	for id: StringName in all:
		var s: Dictionary = all[id]
		assert_true(float(s["rearm"]) >= 0.1 - 0.0001, "%s připravenost ≥ odraz" % id)
		assert_almost_eq(float(s["cycle"]), float(s["hit_time"]) + float(s["rearm"]), 0.0001, "%s cyklus" % id)


## Pravidlo 107: cyklus minutí je u všech 8 předmětů delší než cyklus zásahu.
func test_miss_cycle_is_longer_than_hit_cycle() -> void:
	var all := ItemsTest._all_stats()
	assert_eq(all.size(), 8, "8 předmětů")
	for id: StringName in all:
		var s: Dictionary = all[id]
		assert_true(float(s["miss_cycle"]) > float(s["cycle"]) + 0.0001,
			"%s: minutí %.2f s ≤ zásah %.2f s" % [id, s["miss_cycle"], s["cycle"]])


## Pravidlo 112: `tune_hit_ends_swing` 0 vrací chování po pravidle 102 (nápřah i cyklus jako před 103).
func test_ab_switch_restores_rule_102() -> void:
	var p := ItemsTest._params()
	p["hit_ends_swing"] = 0.0
	var knife := Stats.compute(ItemsTest._arena_items()[&"knife"], Stats.material_constants(Item.MaterialKind.STEEL), p)
	assert_almost_eq(float(knife["hit_time"]), 0.28, 0.005, "nůž jako dnes")
	assert_almost_eq(float(knife["cycle"]), 0.38, 0.01, "cyklus jako dnes")
	assert_almost_eq(float(knife["miss_cycle"]), float(knife["cycle"]), 0.0001, "minutí = cyklus")
	assert_true(not bool(knife["hit_ends"]), "vypnuto")


## Pravidlo 110: únava prodlužuje připravenost a cyklus minutí, čas do zásahu ne.
func test_tired_slows_rearm_and_miss_not_hit_time() -> void:
	var all := ItemsTest._all_stats()
	var lath: Dictionary = all[&"lath"]
	var prof := Logic.swing_profile(lath, true, {"tired_damage": 0.5, "tired_slowdown": 1.5})
	assert_almost_eq(float(prof["hit_time"]), float(lath["hit_time"]), 0.0001, "čas do zásahu")
	assert_almost_eq(float(prof["rearm"]), float(lath["rearm"]) * 1.5, 0.0001, "připravenost")
	assert_almost_eq(float(prof["cycle"]), float(lath["hit_time"]) + float(lath["rearm"]) * 1.5, 0.0001, "cyklus zásahu")
	assert_almost_eq(float(prof["miss_cycle"]), float(lath["hit_time"]) + (float(lath["miss_cycle"]) - float(lath["hit_time"])) * 1.5,
		0.0001, "cyklus minutí")


## Pravidlo 111 a test 70: cesta „kopnutí podrazí a dobije se hlava ležící“ trvá u všech 8 předmětů aspoň 2 s
## (cyklus kopnutí + (rány − 1) × cyklus zásahu + čas do zásahu), nejen minimum přes všechny cesty.
func test_pillar_two_kick_then_finish_head() -> void:
	var p := ItemsTest._pillar_params()
	var health := float(p["health"])
	var kick := Stats.kick(p)
	var after_kick := health - float(Logic.kick_hit(p, false, false, false)["damage"])
	var items := ItemsTest._arena_items()
	for id: StringName in items:
		var item: ItemData = items[id]
		var s := Stats.compute(item, Stats.material_constants(item.material), p)
		var head := float(Logic.zone_hit(s, Logic.Zone.HEAD, item.sharpness, false, false, p)["damage"])
		var hits := Stats.hits_to_kill(head, after_kick)
		var t := float(kick["cycle"]) + Stats.kill_time(hits, float(s["cycle"]), float(s["hit_time"]))
		assert_true(t >= 2.0, "%s: kop + %d× hlava = %.2f s" % [id, hits, t])
		assert_true(Stats.min_kill_time(item, p) >= 2.0, "%s: nejkratší zabití" % id)


## Pravidla 103 a 104: po zásahu je pohyb zpomalený jen po odraz, pak volný. Bez zásahu (minutí, švih do zásahu)
## zpomalení trvá celý švih.
func test_move_slowed_only_until_rebound_after_hit() -> void:
	assert_true(Logic.move_slowed(false, 0.0, 0.1), "švih do zásahu")
	assert_true(Logic.move_slowed(false, 5.0, 0.1), "minutí: celý cyklus")
	assert_true(Logic.move_slowed(true, 0.05, 0.1), "odraz")
	assert_true(not Logic.move_slowed(true, 0.1, 0.1), "po odrazu volný")
	assert_true(not Logic.move_slowed(true, 0.3, 0.1), "v připravenosti volný")


## Pravidla 108 a 109: jeden stisk se zapamatuje, druhý ne; okno dokročení se počítá od konce odrazu.
func test_hit_buffer_keeps_first_press_and_counts_window_from_rebound_end() -> void:
	var empty := Logic.hit_buffer_state()
	var early := Logic.hit_buffer_press(empty, 0.04, 0.1, 0.5)
	assert_true(bool(early["pending"]) and bool(early["ok"]), "stisk v odrazu = 0 s od jeho konce")
	var late := Logic.hit_buffer_press(empty, 0.7, 0.1, 0.5)
	assert_true(bool(late["pending"]) and not bool(late["ok"]), "0,6 s od konce odrazu je mimo okno 0,5 s")
	var edge := Logic.hit_buffer_press(empty, 0.6, 0.1, 0.5)
	assert_true(bool(edge["ok"]), "přesně na okraji okna")
	var second := Logic.hit_buffer_press(early, 0.7, 0.1, 0.5)
	assert_true(bool(second["ok"]), "druhý stisk první nepřepíše")
	assert_true(not bool(Logic.hit_buffer_press(empty, 0.1, 0.1, 0.0)["ok"]), "okno 0 = dokročení vypnuto")


## Pravidlo 114: kop zombii ve výpadu (nápřah nebo skok) nepodrazí ani nezapotácí; ležící, hráčův klik
## ani zombie mimo výpad se nemění.
func test_kick_does_not_stop_lunge() -> void:
	assert_true(Logic.kick_holds_lunge(true, 0.3), "kop do výpadu je pozdě")
	assert_true(not Logic.kick_holds_lunge(true, 0.0), "zombie mimo výpad se kopem podrazí")
	assert_true(not Logic.kick_holds_lunge(false, 0.3), "klik rozhoduje jiné pravidlo, kop se ho netýká")
	assert_almost_eq(Logic.kick_lunge_stagger(Logic.kick_holds_lunge(true, 0.3), 0.25), 0.0, 0.0001, "bez zapotácení ani podlahy")
	assert_almost_eq(Logic.kick_lunge_stagger(Logic.kick_holds_lunge(false, 0.3), 0.25), 0.25, 0.0001, "klik do výpadu zapotácí jako dřív")


## Pravidlo 115: minutý kop stojí navíc `tune_miss_recovery`, zásah ne.
func test_missed_kick_costs_extra_recovery() -> void:
	assert_almost_eq(Logic.kick_cycle(1.25, false, 0.3), 1.55, 0.0001, "minutý kop")
	assert_almost_eq(Logic.kick_cycle(1.25, true, 0.3), 1.25, 0.0001, "zásah beze změny")


## Pravidlo 116: podražení kopem nehlídá zapotácení ani jeho imunitu, jen ležení a imunitu po vstání.
func test_kick_trips_even_while_stagger_immune() -> void:
	var params := ItemsTest._params()
	var imp := float(params["kick_impulse"])
	var trip := float(ItemsTest._pillar_params()["trip_impulse"])
	assert_true(Logic.knocks_down(Logic.Zone.LEGS, imp, trip, 99.0, false, 0.0), "kop podrazí (imunita zapotácení se do rozhodnutí nepočítá)")
	assert_true(not Logic.knocks_down(Logic.Zone.LEGS, imp, trip, 99.0, true, 0.0), "ležící se nepodráží")


## Producent 2026-12-17: cyklus minutí podle tabulky specifikace (nůž 0,52, láhev 0,55, lať 0,82, páčidlo 1,32 s).
func test_miss_cycle_matches_spec_table() -> void:
	var all := ItemsTest._all_stats()
	var table := {&"knife": 0.52, &"bottle": 0.55, &"lath": 0.82, &"crowbar": 1.32}
	for id: StringName in table:
		assert_almost_eq(float(all[id]["miss_cycle"]), float(table[id]), 0.02, "%s miss_cycle" % id)
