extends "res://tests/test_case.gd"
## Procházení zombie (0.0.3b, docs/design/zombie_prochazeni.md): čistá logika úseků,
## paměti, tempa, rozhlížení, vyrušení a zaseknutí.

const Wander := preload("res://scripts/zombie/wander_logic.gd")
const Brain := preload("res://scripts/zombie/zombie_brain.gd")


func test_memory_factor_drops_after_visit_and_recovers_after_decay() -> void:
	assert_almost_eq(Wander.memory_factor(0.0, 120.0, 0.1), 0.1, 0.0001, "právě navštívený")
	assert_almost_eq(Wander.memory_factor(60.0, 120.0, 0.1), 0.55, 0.0001, "v polovině")
	assert_almost_eq(Wander.memory_factor(120.0, 120.0, 0.1), 1.0, 0.0001, "po decay plná")
	assert_almost_eq(Wander.memory_factor(500.0, 120.0, 0.1), 1.0, 0.0001, "dál už neroste")
	assert_almost_eq(Wander.memory_factor(INF, 120.0, 0.1), 1.0, 0.0001, "nenavštívený")


func _weight_params(overrides: Dictionary = {}) -> Dictionary:
	var p := {"gate_bonus": 2.0, "memory_decay": 120.0, "memory_floor": 0.1, "wander_radius": 20.0}
	p.merge(overrides, true)
	return p


func test_poi_weight_combines_type_novelty_home_and_bias() -> void:
	var p := _weight_params()
	assert_almost_eq(Wander.poi_weight("open", INF, 0.0, p), 1.0, 0.0001, "obyčejný doma")
	assert_almost_eq(Wander.poi_weight("gate", INF, 0.0, p), 2.0, 0.0001, "průchod má bonus")
	assert_almost_eq(Wander.poi_weight("open", INF, 20.0, p), 0.3, 0.0001, "na okraji domova 0,3")
	assert_almost_eq(Wander.poi_weight("open", INF, 10.0, p), 0.65, 0.0001, "v půlce domova")
	assert_almost_eq(Wander.poi_weight("gate", 0.0, 0.0, p), 0.2, 0.0001, "právě navštívený průchod")
	assert_almost_eq(Wander.poi_weight("open", INF, 0.0, _weight_params({"bias": 3.0})), 3.0, 0.0001, "směr hluku")


func _rng(seed_value: int = 12345) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func test_pick_poi_is_weighted_and_returns_minus_one_without_weight() -> void:
	var rng := _rng()
	assert_eq(Wander.pick_poi([] as Array[float], rng), -1, "prázdné")
	assert_eq(Wander.pick_poi([0.0, 0.0] as Array[float], rng), -1, "nulové váhy")
	assert_eq(Wander.pick_poi([0.0, 1.0, 0.0] as Array[float], rng), 1, "jediná nenulová")
	var counts := [0, 0]
	for i in 4000:
		counts[Wander.pick_poi([1.0, 3.0] as Array[float], rng)] += 1
	var share := float(counts[1]) / 4000.0
	assert_true(share > 0.72 and share < 0.78, "váha 3:1 dává ~75 %%, bylo %s" % share)


func _filter_params() -> Dictionary:
	return {"leg_min": 5.0, "leg_max": 25.0, "wander_radius": 20.0, "arrive_distance": 1.0}


func test_candidate_respects_leg_length_home_radius_block_and_standing() -> void:
	var p := _filter_params()
	assert_true(Wander.is_candidate(10.0, 5.0, 8.0, false, p), "běžný POI")
	assert_true(not Wander.is_candidate(4.0, 5.0, 4.0, false, p), "úsek kratší než leg_min")
	assert_true(not Wander.is_candidate(26.0, 5.0, 20.0, false, p), "úsek delší než leg_max")
	assert_true(not Wander.is_candidate(-1.0, 5.0, 8.0, false, p), "nedosažitelný")
	assert_true(not Wander.is_candidate(10.0, 21.0, 8.0, false, p), "mimo dosah od home")
	assert_true(not Wander.is_candidate(10.0, 5.0, 8.0, true, p), "zablokovaný po zaseknutí")
	assert_true(not Wander.is_candidate(6.0, 5.0, 0.8, false, p), "zombie u něj stojí")


func test_memory_keeps_last_eight_visits_with_time() -> void:
	var memory: Array[Dictionary] = []
	assert_eq(Wander.memory_age(memory, 3, 10.0), INF, "prázdná paměť")
	memory = Wander.memory_visit(memory, 3, 10.0)
	assert_almost_eq(Wander.memory_age(memory, 3, 25.0), 15.0)
	memory = Wander.memory_visit(memory, 3, 30.0)
	assert_eq(memory.size(), 1, "opakovaná návštěva přepíše čas, nezdvojí záznam")
	assert_almost_eq(Wander.memory_age(memory, 3, 31.0), 1.0)
	for i in 8:
		memory = Wander.memory_visit(memory, 10 + i, 40.0 + i)
	assert_eq(memory.size(), Wander.MEMORY_SIZE)
	assert_eq(Wander.memory_age(memory, 3, 100.0), INF, "nejstarší vypadl")
	assert_almost_eq(Wander.memory_age(memory, 17, 50.0), 3.0)


func test_in_direction_within_45_degrees_of_noise() -> void:
	var half := deg_to_rad(45.0)
	assert_true(Wander.in_direction(Vector3.ZERO, Vector3(10, 0, 1), Vector3(20, 0, 0), half), "skoro rovně")
	assert_true(Wander.in_direction(Vector3.ZERO, Vector3(10, 0, 9), Vector3(20, 0, 0), half), "42°")
	assert_true(not Wander.in_direction(Vector3.ZERO, Vector3(10, 0, 11), Vector3(20, 0, 0), half), "48°")
	assert_true(not Wander.in_direction(Vector3.ZERO, Vector3(-10, 0, 0), Vector3(20, 0, 0), half), "opačně")


## Čtyři POI v kříži kolem zombie v počátku (domov = počátek), přímé vzdálenosti = délky cest.
func _ctx(overrides: Dictionary = {}) -> Dictionary:
	var positions: Array[Vector3] = [Vector3(10, 0, 0), Vector3(-10, 0, 0), Vector3(0, 0, 10), Vector3(0, 0, -10)]
	var types: Array[String] = ["open", "open", "open", "open"]
	var lengths: Array[float] = [10.0, 10.0, 10.0, 10.0]
	var blocked: Array[bool] = [false, false, false, false]
	var memory: Array[Dictionary] = []
	var ctx := {
		"positions": positions, "types": types, "path_lengths": lengths, "blocked": blocked,
		"zombie_pos": Vector3.ZERO, "home": Vector3.ZERO, "memory": memory, "now": 0.0,
		"prev_poi": -1, "last_backtrack": false, "bias_active": false, "bias_toward": Vector3.ZERO,
	}
	ctx.merge(overrides, true)
	return ctx


func _leg_params(overrides: Dictionary = {}) -> Dictionary:
	var p := _filter_params()
	p.merge(_weight_params(), true)
	p.merge({"backtrack_chance": 0.12, "noise_bias": 3.0}, true)
	p.merge(overrides, true)
	return p


func test_choose_leg_skips_poi_outside_home_radius() -> void:
	var rng := _rng()
	var lengths: Array[float] = [10.0, 10.0, 10.0, 10.0]
	var ctx := _ctx({"home": Vector3(-10, 0, 0), "path_lengths": lengths})
	# Domov u POI 1: POI 0 je 20 m od domova, s radius 15 nesmí padnout nikdy.
	for i in 300:
		var leg := Wander.choose_leg(ctx, _leg_params({"wander_radius": 15.0}), rng)
		assert_true(int(leg["index"]) != 0, "POI mimo radius")


func test_choose_leg_backtracks_but_never_twice_in_a_row() -> void:
	var rng := _rng()
	var always := _leg_params({"backtrack_chance": 1.0})
	var leg := Wander.choose_leg(_ctx({"prev_poi": 2}), always, rng)
	assert_eq(int(leg["index"]), 2, "návrat na předchozí POI")
	assert_true(bool(leg["backtrack"]))
	for i in 200:
		var again := Wander.choose_leg(_ctx({"prev_poi": 2, "last_backtrack": true}), always, rng)
		assert_true(not bool(again["backtrack"]), "dvakrát po sobě se nevrací")
	var blocked: Array[bool] = [false, false, true, false]
	var no_back := Wander.choose_leg(_ctx({"prev_poi": 2, "blocked": blocked}), always, rng)
	assert_true(not bool(no_back["backtrack"]) and int(no_back["index"]) != 2, "zablokovaný předchozí POI se nevrací")


## BUG-12 (kritérium 4): žádný POI třikrát v 6 po sobě jdoucích úsecích, ani návratem.
func test_choose_leg_never_makes_third_visit_in_six_legs() -> void:
	var rng := _rng()
	var recent: Array[int] = [2, 0, 2, 1, 3]
	var always := _leg_params({"backtrack_chance": 1.0})
	for i in 300:
		var leg := Wander.choose_leg(_ctx({"prev_poi": 2, "recent": recent}), always, rng)
		assert_true(int(leg["index"]) != 2, "třetí návštěva v okně")
	# Jen 2 (a ne 3) navštívené v okně: návrat smí.
	var ok_recent: Array[int] = [2, 0, 1, 3, 1]
	assert_eq(int(Wander.choose_leg(_ctx({"prev_poi": 2, "recent": ok_recent}), always, rng)["index"]), 2)
	# Když pravidlo vyřadí všechny kandidáty, rozhodne se bez něj (zombie nesmí zůstat stát).
	var only_three: Array[float] = [-1.0, -1.0, -1.0, 10.0]
	var three_twice: Array[int] = [3, 0, 3, 1, 2]
	assert_eq(int(Wander.choose_leg(_ctx({"path_lengths": only_three, "recent": three_twice}), _leg_params(), rng)["index"]), 3)
	assert_eq(Wander.recent_after_visit(recent, 4), [0, 2, 1, 3, 4] as Array[int], "pamatuje posledních 5 úseků")


func test_choose_leg_returns_minus_one_without_candidates() -> void:
	var lengths: Array[float] = [-1.0, 3.0, 30.0, -1.0]
	var leg := Wander.choose_leg(_ctx({"path_lengths": lengths}), _leg_params(), _rng())
	assert_eq(int(leg["index"]), -1)


func test_choose_leg_noise_bias_favours_direction() -> void:
	var rng := _rng()
	var plain := 0
	var biased := 0
	for i in 2000:
		if int(Wander.choose_leg(_ctx(), _leg_params(), rng)["index"]) == 0:
			plain += 1
		var ctx := _ctx({"bias_active": true, "bias_toward": Vector3(30, 0, 0)})
		if int(Wander.choose_leg(ctx, _leg_params(), rng)["index"]) == 0:
			biased += 1
	# Bez biasu 1/4, s biasem 3 / (3 + 1 + 1 + 1) = 1/2.
	assert_true(plain > 400 and plain < 600, "bez biasu ~25 %%, bylo %d" % plain)
	assert_true(biased > 900 and biased < 1100, "s biasem ~50 %%, bylo %d" % biased)


func test_leg_speed_varies_within_pace_variation() -> void:
	var rng := _rng()
	var lo := INF
	var hi := 0.0
	for i in 500:
		var s := Wander.leg_speed(1.0, 0.3, rng)
		lo = minf(lo, s)
		hi = maxf(hi, s)
	assert_true(lo >= 0.7 - 0.0001 and hi <= 1.3 + 0.0001, "v intervalu ±30 %%: %s–%s" % [lo, hi])
	assert_true(lo < 0.85 and hi > 1.15, "rozpětí aspoň ±15 %% (kritérium 5): %s–%s" % [lo, hi])
	assert_almost_eq(Wander.leg_speed(1.0, 0.0, rng), 1.0, 0.0001, "bez variace")
	assert_almost_eq(Wander.max_leg_speed(1.0, 0.3), 1.3)


func test_default_wander_max_speed_keeps_speed_order() -> void:
	var zombie := preload("res://scenes/zombie/zombie.gd").new()
	var player: Player = preload("res://scenes/player/player.gd").new()
	var top := Wander.max_leg_speed(zombie.tune_wander_speed, zombie.tune_pace_variation)
	assert_almost_eq(top, 1.3, 0.0001, "1,0 × (1 + 0,3)")
	assert_true(Brain.speeds_are_ordered(top, zombie.tune_investigate_speed, player.tune_walk_speed,
		zombie.tune_chase_speed, zombie.tune_burst_speed, player.tune_sprint_speed), "pořadí rychlostí")
	assert_true(not Brain.speeds_are_ordered(Wander.max_leg_speed(1.5, 0.5), 2.2, 3.5, 4.5, 6.0, 6.5),
		"maximum procházení nad šetřením se pozná")
	assert_almost_eq(zombie.tune_wander_radius, 20.0, 0.0001, "nový výchozí dosah domova")
	zombie.free()
	player.free()


## BUG-9: vyrušení čekající na další snímek se při odchodu z WANDER zahodí, ať se po návratu
## (SEARCH → WANDER) neotočí ke starému hluku.
func test_leaving_wander_drops_pending_glance() -> void:
	var zombie := preload("res://scenes/zombie/zombie.gd").new()
	zombie.state = Brain.State.WANDER
	zombie._glance_requested = true
	zombie._bias_left = 20.0
	zombie._enter_state(Brain.State.SEARCH, Brain.State.WANDER, null)
	assert_eq(zombie.state, Brain.State.SEARCH)
	assert_true(not zombie._glance_requested, "čekající vyrušení zahozeno")
	assert_almost_eq(zombie._bias_left, 0.0, 0.0001, "zvýhodnění směru ke starému hluku končí")
	zombie.free()


func test_look_sequence_alternates_sides_within_angle() -> void:
	var rng := _rng()
	for n in 50:
		var looks := Wander.look_sequence(rng, 3, 70.0)
		assert_eq(looks.size(), 3)
		for i in looks.size():
			var deg := absf(rad_to_deg(looks[i]))
			assert_true(deg >= 20.0 - 0.001 and deg <= 70.0 + 0.001, "úhel 20–70°, byl %s" % deg)
			if i > 0:
				assert_true(signf(looks[i]) != signf(looks[i - 1]), "strany se střídají")
	var narrow := Wander.look_sequence(rng, 1, 10.0)
	assert_almost_eq(absf(rad_to_deg(narrow[0])), 20.0, 0.001, "pod 20° se drží minimum")


func test_look_count_is_more_at_gates() -> void:
	var rng := _rng()
	var seen := {}
	for i in 300:
		var plain := Wander.look_count(false, rng)
		var gate := Wander.look_count(true, rng)
		assert_true(plain >= 1 and plain <= 3)
		assert_true(gate >= 2 and gate <= 3, "u průchodu 2–3krát")
		seen[plain] = true
	assert_eq(seen.size(), 3, "1, 2 i 3 pohledy")


func test_is_stuck_by_displacement_in_window() -> void:
	assert_true(Wander.is_stuck(0.1, 0.3), "skoro se nehnula")
	assert_true(not Wander.is_stuck(0.5, 0.3), "ušla dost")
	assert_true(not Wander.is_stuck(0.3, 0.3), "přesně na prahu ještě ne")


func test_distant_noise_is_only_band_between_hearing_and_factor() -> void:
	assert_true(not Wander.distant_noise(7.0, 8.0, 1.6), "slyší (řeší pravidla 0.0.3)")
	assert_true(Wander.distant_noise(10.0, 8.0, 1.6), "tuší")
	assert_true(Wander.distant_noise(12.8, 8.0, 1.6), "na hraně pásma")
	assert_true(not Wander.distant_noise(13.0, 8.0, 1.6), "za pásmem")
	assert_true(not Wander.distant_noise(10.0, 8.0, 1.0), "faktor 1 funkci vypne")
	assert_true(not Wander.distant_noise(1.0, 0.0, 1.6), "nulový poloměr")


func test_turn_in_place_above_60_degrees() -> void:
	assert_true(not Wander.must_turn_in_place(deg_to_rad(50.0)))
	assert_true(Wander.must_turn_in_place(deg_to_rad(70.0)))
	assert_true(Wander.must_turn_in_place(deg_to_rad(-120.0)), "obě strany")


func test_head_target_leads_body_within_limit() -> void:
	var limit := deg_to_rad(50.0)
	assert_almost_eq(Wander.head_target(0.0, deg_to_rad(30.0), limit), deg_to_rad(30.0), 0.0001, "pohled v dosahu hlavy")
	assert_almost_eq(Wander.head_target(0.0, deg_to_rad(80.0), limit), limit, 0.0001, "zbytek dotočí tělo")
	assert_almost_eq(Wander.head_target(0.0, deg_to_rad(-80.0), limit), -limit, 0.0001)
	assert_almost_eq(Wander.head_target(0.0, deg_to_rad(80.0), 0.0), 0.0, 0.0001, "bez kosti hlavy jen tělo")
	assert_almost_eq(Wander.head_target(deg_to_rad(170.0), deg_to_rad(-170.0), limit), deg_to_rad(20.0), 0.0001,
		"přes ±180° nejkratší cestou")


func test_pause_ends_at_planned_time_or_hard_cap() -> void:
	assert_true(not Wander.pause_done(1.0, 2.0, false, 3.5), "plánovaný čas neuplynul")
	assert_true(Wander.pause_done(2.0, 2.0, false, 3.5), "uplynul a žádný pohled neběží")
	assert_true(not Wander.pause_done(2.5, 2.0, true, 3.5), "dokončí rozběhnutý pohled")
	assert_true(Wander.pause_done(3.5, 2.0, true, 3.5), "tvrdý strop")


## BUG-11, pravidlo 19: pauza + otočení na místě + rozjezd nad práh stání se vejde do
## `pause_max` + 2 s v celém rozsahu `tune_wander_turn_speed` (1-6) a `tune_wander_accel` (0,5-6).
func test_pause_cap_keeps_rule_19_for_whole_turn_and_accel_range() -> void:
	for pause_max: float in [1.0, 3.0, 4.5, 6.0]:
		for turn: float in [1.0, 1.5, 2.5, 6.0]:
			for accel: float in [0.5, 2.0, 6.0]:
				var cap := Wander.pause_hard_cap(pause_max, turn, accel)
				var total := cap + Wander.stand_overhead(turn, accel)
				assert_true(total <= pause_max + 2.0 + 0.0001,
					"max %.1f, otáčení %.1f, zrychlení %.1f: %.2f s" % [pause_max, turn, accel, total])
				assert_true(cap <= pause_max + Wander.PAUSE_OVERRUN + 0.0001, "nad max jen o dokončení pohledu")
	# Otočení o 180° na 60° rychlostí 1 rad/s trvá ~2,1 s, pauza se proto zkrátí pod pause_max.
	assert_true(Wander.pause_hard_cap(3.0, 1.0, 2.0) < 3.0, "pomalé otáčení zkrátí pauzu")
	assert_almost_eq(Wander.pause_hard_cap(3.0, 2.5, 2.0), 3.0 + Wander.PAUSE_OVERRUN, 0.0001, "výchozí hodnoty")


## Cesta do L: 4 m na +X, pak 3 m na +Z.
func _l_path() -> PackedVector3Array:
	return PackedVector3Array([Vector3(0, 0.2, 0), Vector3(4, 0.2, 0), Vector3(4, 0.2, 3)])


func test_path_length_is_horizontal() -> void:
	assert_almost_eq(Wander.path_length(_l_path()), 7.0)
	assert_almost_eq(Wander.path_length(PackedVector3Array()), -1.0, 0.0001, "prázdná cesta = nedosažitelný")
	var climb := PackedVector3Array([Vector3(0, 0, 0), Vector3(3, 5, 4)])
	assert_almost_eq(Wander.path_length(climb), 5.0, 0.0001, "výška se nepočítá")


func test_path_progress_and_lookahead_round_corners() -> void:
	var path := _l_path()
	var on_first := Wander.path_progress(path, 0, Vector3(1, 0, 0.3))
	assert_eq(int(on_first["seg"]), 0)
	assert_almost_eq(float(on_first["remaining"]), 6.0, 0.0001, "zbývá 3 + 3 m")
	var carrot := Wander.path_carrot(path, on_first, 1.0)
	assert_vec_almost_eq(Vector3(carrot.x, 0, carrot.z), Vector3(2, 0, 0), 0.0001, "1 m vpřed po cestě")
	# Těsně před rohem míří předhled už za roh (zaoblení), ne do rohu.
	var near_corner := Wander.path_progress(path, 0, Vector3(3.6, 0, 0))
	var c2 := Wander.path_carrot(path, near_corner, 1.0)
	assert_true(c2.z > 0.5 and absf(c2.x - 4.0) < 0.0001, "předhled za rohem: %s" % c2)
	# Zombie, která roh seřízla, se posune na další segment a nemíří zpátky.
	var cut := Wander.path_progress(path, 0, Vector3(3.8, 0, 0.6))
	assert_eq(int(cut["seg"]), 1)
	var c3 := Wander.path_carrot(path, cut, 1.0)
	assert_true(c3.z > 1.4, "míří dál po cestě: %s" % c3)
	var at_end := Wander.path_progress(path, 1, Vector3(4, 0, 3))
	assert_almost_eq(float(at_end["remaining"]), 0.0, 0.0001)
	assert_vec_almost_eq(Wander.path_carrot(path, at_end, 1.0), path[2], 0.0001, "za koncem cesty míří na konec")


func test_fallback_target_in_radius_and_at_least_leg_min_away() -> void:
	var rng := _rng()
	var home := Vector3(2, 0, -3)
	var from := Vector3(4, 0, -1)
	for i in 200:
		var t := Wander.pick_fallback_target(home, 20.0, from, 5.0, rng)
		assert_true(Wander.flat_distance(home, t) <= 20.0001, "v kruhu tune_wander_radius")
		assert_true(Wander.flat_distance(from, t) >= 5.0, "úsek aspoň tune_leg_min")
	# Když delší úsek v kruhu nejde (malý radius), vrátí aspoň bod v kruhu (hra se nezasekne).
	var small := Wander.pick_fallback_target(home, 1.0, home, 5.0, rng)
	assert_true(Wander.flat_distance(home, small) <= 1.0001)


func test_nearest_poi_after_search_ignores_leg_min() -> void:
	var lengths: Array[float] = [12.0, 3.0, -1.0, 2.0]
	var here: Array[float] = [10.0, 3.0, 2.0, 0.5]
	var blocked: Array[bool] = [false, false, false, false]
	assert_eq(Wander.nearest_poi(lengths, here, blocked, 1.0), 1, "nejbližší dosažitelný, na kterém nestojí")
	blocked[1] = true
	assert_eq(Wander.nearest_poi(lengths, here, blocked, 1.0), 0, "zablokovaný se přeskočí")
	assert_eq(Wander.nearest_poi([-1.0] as Array[float], [5.0] as Array[float], [false] as Array[bool], 1.0), -1)


func test_octant_and_sector_for_stats() -> void:
	# Oktant 0 = -Z (sever), po směru hodinových ručiček při pohledu shora (+X = východ = 2).
	assert_eq(Wander.octant(Vector3(0, 0, -1)), 0)
	assert_eq(Wander.octant(Vector3(1, 0, -1)), 1)
	assert_eq(Wander.octant(Vector3(1, 0, 0)), 2)
	assert_eq(Wander.octant(Vector3(0, 0, 1)), 4)
	assert_eq(Wander.octant(Vector3(-1, 0, 0)), 6)
	assert_eq(Wander.octant(Vector3(-1, 0, -1)), 7)
	# Sektory 3 × 3 po řádcích od severozápadu: 0 1 2 / 3 4 5 / 6 7 8.
	assert_eq(Wander.sector(Vector3(-12, 0, -12), 15.0), 0)
	assert_eq(Wander.sector(Vector3(0, 0, 0), 15.0), 4)
	assert_eq(Wander.sector(Vector3(12, 0, 12), 15.0), 8)
	assert_eq(Wander.sector(Vector3(-9, 0, 6), 15.0), 6)
	assert_eq(Wander.sector(Vector3(99, 0, -99), 15.0), 2, "mimo arénu se ořízne")


## Délky cest mezi POI arény (index 0..n-1) a z bodu `start` (index n) po mřížce 0,25 m kolem zdí
## nafouknutých o poloměr navmesh agenta 0,5 m (AStarGrid2D, náhrada navmesh, která v testech bez
## snímků nejde napéct).
func _arena_path_lengths(points: Array[Vector3]) -> Array:
	var arena := preload("res://scenes/level/zombie_arena.gd")
	var cell := 0.25
	var half: float = arena.HALF
	var cells := int(2.0 * half / cell)
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, cells + 1, cells + 1)
	grid.cell_size = Vector2(cell, cell)
	grid.offset = Vector2(-half, -half)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for gx in cells + 1:
		for gz in cells + 1:
			var x := -half + gx * cell
			var z := -half + gz * cell
			for w: Array in arena.WALLS:
				if absf(x - float(w[0])) < float(w[2]) * 0.5 + 0.5 and absf(z - float(w[1])) < float(w[3]) * 0.5 + 0.5:
					grid.set_point_solid(Vector2i(gx, gz))
					break
	var ids: Array[Vector2i] = []
	for p in points:
		ids.append(Vector2i(roundi((p.x + half) / cell), roundi((p.z + half) / cell)))
	var table: Array = []
	for a in ids.size():
		var row: Array[float] = []
		for b in ids.size():
			var path := grid.get_point_path(ids[a], ids[b])
			var length := 0.0
			for k in range(1, path.size()):
				length += path[k - 1].distance_to(path[k])
			row.append(length if not path.is_empty() else -1.0)
		table.append(row)
	return table


## Výchozí nastavení zombie a místo aktivace z reálné arény (zombie_arena.tscn): soused stojí na místě
## proměny a předá ho do `activate()`, domov procházení určí zombie (BUG-8).
func _arena_setup() -> Dictionary:
	var scene: Node = load("res://scenes/level/zombie_arena.tscn").instantiate()
	var zombie := scene.get_node("Zombie")
	var at: Vector3 = (scene.get_node("Neighbour") as Node3D).position
	var setup := {
		"start": Vector3(at.x, 0.0, at.z),
		"home": Wander.wander_home(Vector3(at.x, 0.0, at.z), zombie.fixed_wander_home, zombie.wander_home),
		"pause_chance": zombie.tune_pause_chance, "pause_min": zombie.tune_wander_pause_min,
		"pause_max": zombie.tune_wander_pause_max, "speed": zombie.tune_wander_speed,
		"pace": zombie.tune_pace_variation, "params": {
			"leg_min": zombie.tune_leg_min, "leg_max": zombie.tune_leg_max,
			"wander_radius": zombie.tune_wander_radius, "arrive_distance": zombie.tune_arrive_distance,
			"gate_bonus": zombie.tune_poi_gate_bonus, "memory_decay": zombie.tune_memory_decay,
			"memory_floor": zombie.tune_memory_floor, "backtrack_chance": zombie.tune_backtrack_chance,
			"noise_bias": zombie.tune_noise_bias,
		},
	}
	scene.free()
	return setup


## Simulace procházení nad POI arény bez fyziky (spec sekce 8): délky cest po mřížce kolem zdí, čas úseku
## = délka / tempo + pauza podle výchozích `tune_*` zombie. Vrací seznam úseků {"poi", "from", "to", "t_end"}.
func _simulate(seed_value: int, duration: float, setup: Dictionary, table: Array) -> Array[Dictionary]:
	var arena := preload("res://scenes/level/zombie_arena.gd")
	var positions: Array[Vector3] = []
	var types: Array[String] = []
	var blocked: Array[bool] = []
	for poi: Array in arena.POIS:
		positions.append(Vector3(poi[0], 0.0, poi[1]))
		types.append(String(poi[2]))
		blocked.append(false)
	var params: Dictionary = setup["params"]
	var rng := _rng(seed_value)
	var memory: Array[Dictionary] = []
	var recent: Array[int] = []
	var pos: Vector3 = setup["start"]
	var at := positions.size()  # řádek tabulky: start
	var now := 0.0
	var prev := -1
	var cur := -1
	var last_back := false
	var legs: Array[Dictionary] = []
	while now < duration:
		var lengths: Array[float] = []
		lengths.assign(table[at].slice(0, positions.size()))
		var ctx := {
			"positions": positions, "types": types, "path_lengths": lengths, "blocked": blocked,
			"zombie_pos": pos, "home": setup["home"], "memory": memory, "now": now,
			"prev_poi": prev, "last_backtrack": last_back, "bias_active": false, "bias_toward": Vector3.ZERO,
			"recent": recent,
		}
		var leg := Wander.choose_leg(ctx, params, rng)
		var idx: int = leg["index"]
		assert_true(idx >= 0, "v aréně se vždy najde kandidát")
		if idx < 0:
			break
		now += lengths[idx] / Wander.leg_speed(setup["speed"], setup["pace"], rng)
		if rng.randf() < float(setup["pause_chance"]):
			now += rng.randf_range(setup["pause_min"], setup["pause_max"]) + 0.5
		legs.append({"poi": idx, "from": pos, "to": positions[idx], "t_end": now})
		memory = Wander.memory_visit(memory, idx, now)
		recent = Wander.recent_after_visit(recent, idx)
		prev = cur
		cur = idx
		last_back = bool(leg["backtrack"])
		pos = positions[idx]
		at = idx
	return legs


## Sektory, kterými úseky do času `until` prošly (vzorkováno po 0,5 m po přímce).
func _sectors(legs: Array[Dictionary], until: float) -> Dictionary:
	var seen := {}
	for leg in legs:
		if float(leg["t_end"]) > until:
			break
		var a: Vector3 = leg["from"]
		var b: Vector3 = leg["to"]
		var steps := maxi(int(a.distance_to(b) / 0.5), 1)
		for s in steps + 1:
			seen[Wander.sector(a.lerp(b, float(s) / steps), 15.0)] = true
	return seen


func test_simulated_wander_covers_arena_and_varies_directions() -> void:
	var arena := preload("res://scenes/level/zombie_arena.gd")
	var setup := _arena_setup()
	var points: Array[Vector3] = []
	for poi: Array in arena.POIS:
		points.append(Vector3(poi[0], 0.0, poi[1]))
	points.append(setup["start"])
	var table := _arena_path_lengths(points)
	for row: Array in table:
		for length: float in row:
			assert_true(length >= 0.0, "každý POI je z místa proměny dosažitelný")
	var seeds := 20
	var ok_2min := 0
	var ok_5min := 0
	var ok_room := 0
	var ok_octants := 0
	var windows := 0
	var bad_windows := 0
	for s in seeds:
		var legs := _simulate(1000 + s, 300.0, setup, table)
		if _sectors(legs, 120.0).size() >= 4:
			ok_2min += 1
		if _sectors(legs, 300.0).size() >= 7:
			ok_5min += 1
		var room := false
		var gate := false
		var octants := [0, 0, 0, 0, 0, 0, 0, 0]
		for i in legs.size():
			var poi: int = legs[i]["poi"]
			room = room or poi in [3, 4, 5]
			gate = gate or poi in [0, 1]
			octants[Wander.octant(Vector3(legs[i]["to"]) - Vector3(legs[i]["from"]))] += 1
			if i > 0:
				assert_true(poi != int(legs[i - 1]["poi"]), "stejný POI dvakrát po sobě")
			if i >= 5:
				windows += 1
				var counts := {}
				for j in range(i - 5, i + 1):
					counts[legs[j]["poi"]] = int(counts.get(legs[j]["poi"], 0)) + 1
				if counts.values().max() > 2:
					bad_windows += 1
		if room and gate:
			ok_room += 1
		var used := 0
		for c: int in octants:
			if c > 0:
				used += 1
		if used >= 6 and float(octants.max()) / legs.size() <= 0.35:
			ok_octants += 1
	print("    simulace %d seedů: 2 min >=4 sektory %d, 5 min >=7 sektorů %d, místnost+průchod %d, oktanty %d, okna >2 návštěvy %d/%d"
		% [seeds, ok_2min, ok_5min, ok_room, ok_octants, bad_windows, windows])
	assert_true(ok_2min >= seeds * 0.9, "kritérium 1 (2 min): %d/%d" % [ok_2min, seeds])
	assert_true(ok_5min >= seeds * 0.9, "kritérium 1 (5 min): %d/%d" % [ok_5min, seeds])
	assert_true(ok_room >= seeds * 0.9, "místnost i průchod za 5 min: %d/%d" % [ok_room, seeds])
	assert_true(ok_octants >= seeds * 0.8, "kritérium 4 (oktanty): %d/%d" % [ok_octants, seeds])
	assert_eq(bad_windows, 0, "kritérium 4 (<=2 návštěvy v 6 úsecích): %d/%d" % [bad_windows, windows])


## BUG-16 kolo 2 (0.0.3d): vzdálené otočení za zvukem spouští jen hluk s poloměrem
## ≥ `tune_glance_min_radius` (3 m). Krok plížení (2 m) zombii mimo slyšení neotočí,
## chůze (8 m) a sprint (18 m) ano.
func test_glance_needs_loud_enough_noise() -> void:
	assert_true(not Wander.glance_noise(2.0, 3.0), "krok plížení neotočí")
	assert_true(Wander.glance_noise(3.0, 3.0), "na hraně ano")
	assert_true(Wander.glance_noise(8.0, 3.0), "krok chůze")
	assert_true(Wander.glance_noise(18.0, 3.0), "krok sprintu")
	assert_true(Wander.glance_noise(2.0, 0.0), "0 = jako v 0.0.3b")


## Město 0.0.4b, pravidlo 31: domov procházení je zóna vzniku, bere jen POI se stejným `zone_id`.
func test_poi_in_home_zone_filters_by_zone_id() -> void:
	assert_true(Wander.poi_in_home_zone(&"z_0_1", &"z_0_1"))
	assert_true(not Wander.poi_in_home_zone(&"z_1_1", &"z_0_1"), "POI z jiné zóny")
	assert_true(Wander.poi_in_home_zone(&"z_1_1", &""), "bez zóny domova (aréna) platí všechna POI")
	assert_true(Wander.poi_in_home_zone(&"", &""), "aréna: POI bez zóny")
	assert_true(not Wander.poi_in_home_zone(&"", &"z_0_0"), "POI bez zóny do zóny nepatří")


## BUG-37 (sireni.md Výkon, `tune_paths_per_frame`): hledání cest jde frontou, nejvýš `budget` dotazů
## za fyzikální snímek pro všechny zombie dohromady; nový snímek počítá od nuly, rozpočet 0 = bez omezení.
func test_path_slots_limit_queries_per_physics_frame() -> void:
	var s: Dictionary = Wander.take_path_slots(10, -1, 0, 4, 3)
	assert_eq(s["granted"], 3, "první zombie ve snímku dostane, co chce")
	s = Wander.take_path_slots(10, s["frame"], s["used"], 4, 3)
	assert_eq(s["granted"], 1, "druhá dostane jen zbytek rozpočtu")
	var third: Dictionary = Wander.take_path_slots(10, s["frame"], s["used"], 4, 2)
	assert_eq(third["granted"], 0, "třetí čeká na další snímek")
	assert_eq(third["used"], 4, "odmítnutá nic nespotřebuje")
	var next: Dictionary = Wander.take_path_slots(11, third["frame"], third["used"], 4, 2)
	assert_true(next["granted"] == 2 and next["used"] == 2, "nový snímek, nový rozpočet")
	var free: Dictionary = Wander.take_path_slots(11, 11, 50, 0, 7)
	assert_eq(free["granted"], 7, "rozpočet 0 = bez omezení")
