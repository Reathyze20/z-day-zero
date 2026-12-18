extends "res://tests/test_case.gd"
## Pád o zeď nebo roh (docs/design/zivy_svet.md, pravidla 1 až 5).

const Fall := preload("res://scripts/zombie/fall_logic.gd")
const Brain := preload("res://scripts/zombie/zombie_brain.gd")


func _params() -> Dictionary:
	return {"base": 0.15, "max_chance": 0.35, "min_speed": 3.0, "burst_speed": 6.0,
		"turn_weight": 1.0, "crowd_weight": 1.0}


func test_chance_is_base_times_speed_turn_and_crowd() -> void:
	# v = 4,5 → s = 0,5; úhel 45° → t = 1,5; 2 sousedky → c = 1 + 2/3.
	var p := Fall.chance(4.5, 45.0, 2, _params())
	assert_almost_eq(p, 0.15 * 0.5 * 1.5 * (1.0 + 2.0 / 3.0), 0.0001)


func test_chance_clamps_speed_turn_crowd_and_cap() -> void:
	var p := _params()
	assert_almost_eq(Fall.chance(2.9, 90.0, 3, p), 0.0, 0.0001, "pod min_speed nepadá")
	assert_almost_eq(Fall.chance(3.0, 90.0, 3, p), 0.0, 0.0001, "s = 0 přesně na min_speed")
	p["base"] = 0.05
	assert_almost_eq(Fall.chance(9.0, 0.0, 0, p), 0.05, 0.0001, "s oříznuté na 1")
	assert_almost_eq(Fall.chance(9.0, 400.0, 0, p), 0.10, 0.0001, "t nejvýš 1 + turn_weight")
	assert_almost_eq(Fall.chance(9.0, 0.0, 9, p), 0.10, 0.0001, "hlouček nejvýš 3")
	p["base"] = 0.15
	assert_almost_eq(Fall.chance(9.0, 180.0, 3, p), 0.35, 0.0001, "strop max_chance")


func test_opportunity_needs_speed_and_wall_touch_or_sharp_turn_near_wall() -> void:
	assert_true(Fall.is_opportunity(3.5, 3.0, true, 0.0, false), "dotek zdi v rychlosti")
	assert_true(Fall.is_opportunity(3.5, 3.0, false, 61.0, true), "ostrá zatáčka u zdi")
	assert_true(not Fall.is_opportunity(2.9, 3.0, true, 90.0, true), "pomalá ne")
	assert_true(not Fall.is_opportunity(3.5, 3.0, false, 59.0, true), "mírná zatáčka u zdi ne")
	assert_true(not Fall.is_opportunity(3.5, 3.0, false, 120.0, false), "ostrá zatáčka daleko od zdi ne")


func test_eligible_only_in_chase_or_irritated_investigate_and_rule5_exceptions() -> void:
	var chase := Brain.State.CHASE
	assert_true(Fall.eligible(chase, false, false, false, true, 10.0, 25.0), "hon")
	assert_true(Fall.eligible(Brain.State.INVESTIGATE, true, false, false, true, 10.0, 25.0), "podrážděné INVESTIGATE")
	assert_true(not Fall.eligible(Brain.State.INVESTIGATE, false, false, false, true, 10.0, 25.0), "klidné INVESTIGATE")
	assert_true(not Fall.eligible(Brain.State.WANDER, true, false, false, true, 10.0, 25.0), "bloudí")
	assert_true(not Fall.eligible(Brain.State.ATTACK, true, false, false, true, 10.0, 25.0), "ATTACK")
	assert_true(not Fall.eligible(Brain.State.FEEDING, true, false, false, true, 10.0, 25.0), "FEEDING")
	assert_true(not Fall.eligible(chase, false, true, false, true, 10.0, 25.0), "výpad před chycením")
	assert_true(not Fall.eligible(chase, false, false, true, true, 10.0, 25.0), "přelézá")
	assert_true(not Fall.eligible(chase, false, false, false, false, 10.0, 25.0), "tělo není volné (leží, potácí se)")
	assert_true(not Fall.eligible(chase, false, false, false, true, 25.1, 25.0), "dál než radius od hráčů")


func test_roll_is_deterministic_per_seed_and_index() -> void:
	assert_almost_eq(Fall.roll(1234, 5), Fall.roll(1234, 5), 0.0, "stejný seed a pořadí = stejný hod (replay)")
	var same := 0
	for i in 50:
		if is_equal_approx(Fall.roll(1234, i), Fall.roll(98765, i)):
			same += 1
	assert_true(same < 3, "jiný seed = jiné hody (%d shod)" % same)
	var r := Fall.roll(7, 0)
	assert_true(r >= 0.0 and r < 1.0, "hod v [0, 1)")


func test_falls_follow_chance_over_many_rolls() -> void:
	# Rozložení (pravidla 3 a 4): podíl pádů na 4000 příležitostí odpovídá šanci, napříč seedy i pořadím.
	var p := Fall.chance(4.5, 45.0, 2, _params())
	var falls := 0
	var n := 4000
	for i in n:
		if Fall.falls(Fall.roll(i % 40, floori(i / 40.0)), p):
			falls += 1
	assert_almost_eq(float(falls) / float(n), p, 0.03, "podíl pádů ≈ šance %.3f" % p)
	assert_true(not Fall.falls(0.0, 0.0), "šance 0 nikdy")
	assert_true(Fall.falls(0.999, 1.0), "šance 1 vždy")


func test_opportunity_gap_own_and_global_cooldown() -> void:
	# Pravidlo 2: další příležitost nejdřív za 1 s; pravidlo 4: vlastní a globální cooldown po pádu.
	assert_true(Fall.can_try(10.0, -INF, -INF, -INF), "nic neblokuje")
	assert_true(not Fall.can_try(10.0, 10.5, -INF, -INF), "méně než 1 s od minulé příležitosti")
	assert_true(not Fall.can_try(10.0, -INF, 30.0, -INF), "vlastní cooldown po pádu")
	assert_true(not Fall.can_try(10.0, -INF, -INF, 60.0), "globální cooldown po cizím pádu")
	assert_true(Fall.can_try(60.0, 11.0, 40.0, 60.0), "vše vypršelo")
	assert_almost_eq(Fall.OPPORTUNITY_GAP, 1.0, 0.0)


func test_turn_is_largest_heading_change_within_window() -> void:
	# Pravidlo 3: úhel změny směru za posledních 0,3 s.
	var h := PackedVector3Array()
	h = Fall.record(h, Vector2(1.0, 0.0), 0.0, 0.3)
	h = Fall.record(h, Vector2(1.0, 1.0), 0.1, 0.3)
	h = Fall.record(h, Vector2(0.0, 1.0), 0.2, 0.3)
	assert_almost_eq(Fall.turn_deg(h, Vector2(0.0, 1.0)), 90.0, 0.01, "z +x na +z za 0,2 s")
	h = Fall.record(h, Vector2(0.0, 1.0), 0.45, 0.3)
	assert_almost_eq(Fall.turn_deg(h, Vector2(0.0, 1.0)), 0.0, 0.01, "starší než 0,3 s se zapomíná")
	h = Fall.record(h, Vector2(0.0, -1.0), 0.5, 0.3)
	assert_almost_eq(Fall.turn_deg(h, Vector2(0.0, -1.0)), 180.0, 0.01, "otočka čelem vzad")
	assert_eq(h.size(), 3, "v okně jen vzorky za 0,3 s")
	assert_almost_eq(Fall.turn_deg(PackedVector3Array(), Vector2(1.0, 0.0)), 0.0, 0.0, "bez historie 0")
