extends "res://tests/test_case.gd"
## Boj zblízka (0.0.3d, docs/design/obrana.md, pravidla 5, 10–21, 25).

const Melee := preload("res://scripts/player/melee_logic.gd")
const Stamina := preload("res://scripts/player/stamina.gd")
const ZombieBrain := preload("res://scripts/zombie/zombie_brain.gd")
const Stats := preload("res://scripts/items/weapon_stats.gd")


## Pravidlo 12: nejbližší cíl v kuželu do dosahu, bez zdi; zasáhne nejvýš jeden.
func test_select_target_picks_nearest_in_arc_and_reach() -> void:
	# Hráč v počátku hledí do -Z (yaw 0), kužel 90° (±45°), dosah 1,5 m.
	var positions: Array[Vector3] = [Vector3(0, 0, -1.4), Vector3(0.3, 0, -1.0), Vector3(0, 0, 1.0)]
	var blocked: Array = [false, false, false]
	assert_eq(Melee.select_target(Vector3.ZERO, 0.0, positions, blocked, 1.5, 90.0), 1, "nejbližší v kuželu")
	blocked = [false, true, false]
	assert_eq(Melee.select_target(Vector3.ZERO, 0.0, positions, blocked, 1.5, 90.0), 0, "za zdí ne")
	assert_eq(Melee.select_target(Vector3.ZERO, 0.0, positions, blocked, 1.2, 90.0), -1, "mimo dosah")
	var behind: Array[Vector3] = [Vector3(0, 0, 1.0), Vector3(1.0, 0, -0.5)]
	assert_eq(Melee.select_target(Vector3.ZERO, 0.0, behind, [false, false], 1.5, 90.0), -1,
		"za zády a 63° do strany mimo kužel")
	assert_eq(Melee.select_target(Vector3.ZERO, 0.0, behind, [false, false], 1.5, 150.0), 1, "širší kužel trefí")


## Kolo 2, pravidlo 37: cíl do dosahu + tolerance (0,2 m) v kuželu 120°.
func test_select_target_forgives_reach_with_tolerance() -> void:
	# Nůž: dosah 1,0 m. Zombie 1,15 m před hráčem a 1,0 m 55° do strany.
	var near_miss: Array[Vector3] = [Vector3(0, 0, -1.15)]
	assert_eq(Melee.select_target(Vector3.ZERO, 0.0, near_miss, [false], 1.0, 120.0), -1, "bez tolerance mine")
	assert_eq(Melee.select_target(Vector3.ZERO, 0.0, near_miss, [false], 1.0, 120.0, 0.2), 0, "s tolerancí trefí")
	var too_far: Array[Vector3] = [Vector3(0, 0, -1.25)]
	assert_eq(Melee.select_target(Vector3.ZERO, 0.0, too_far, [false], 1.0, 120.0, 0.2), -1, "tolerance má mez")
	var side := Vector3(-sin(deg_to_rad(55.0)), 0.0, -cos(deg_to_rad(55.0)))
	var wide: Array[Vector3] = [side]
	assert_eq(Melee.select_target(Vector3.ZERO, 0.0, wide, [false], 1.0, 90.0, 0.2), -1, "90° nestačí")
	assert_eq(Melee.select_target(Vector3.ZERO, 0.0, wide, [false], 1.0, 120.0, 0.2), 0, "120° stačí")


## Pravidlo 5: do poloměru má přednost nejbližší předmět ve směru natočení (±90°), jinak nejbližší.
func test_choose_pickup_prefers_items_in_front() -> void:
	# Hledí do -Z. Vzadu blíž (0,5 m), vpředu dál (1,2 m), mimo poloměr (2 m).
	var positions: Array[Vector3] = [Vector3(0, 0, 0.5), Vector3(0.2, 0, -1.2), Vector3(0, 0, -2.0)]
	assert_eq(Melee.choose_pickup(Vector3.ZERO, 0.0, positions, 1.5), 1, "vpředu má přednost")
	var only_behind: Array[Vector3] = [Vector3(0, 0, 1.4), Vector3(0, 0, 0.6)]
	assert_eq(Melee.choose_pickup(Vector3.ZERO, 0.0, only_behind, 1.5), 1, "jinak nejbližší vůbec")
	var far: Array[Vector3] = [Vector3(0, 0, -2.0)]
	assert_eq(Melee.choose_pickup(Vector3.ZERO, 0.0, far, 1.5), -1, "nic v dosahu")


## BUG-18: předmět za zdí (příčkou) sebrat nejde, ani když je nejblíž.
func test_choose_pickup_skips_items_behind_wall() -> void:
	var positions: Array[Vector3] = [Vector3(0, 0, -0.6), Vector3(0.5, 0, -1.2)]
	assert_eq(Melee.choose_pickup(Vector3.ZERO, 0.0, positions, 1.5, [true, false]), 1, "za zdí se přeskočí")
	assert_eq(Melee.choose_pickup(Vector3.ZERO, 0.0, positions, 1.5, [true, true]), -1, "všechno za zdí")


## BUG-18: upuštění jde na první volné místo (před hráčem, k nohám, kousek dozadu);
## když není volné žádné, leží u nohou.
func test_drop_point_avoids_walls() -> void:
	var candidates := Melee.drop_candidates(Vector3(1, 0, 1), 0.0, 0.5)
	assert_vec_almost_eq(candidates[0], Vector3(1, 0, 0.5), 0.001, "před hráčem")
	assert_vec_almost_eq(candidates[1], Vector3(1, 0, 1), 0.001, "u nohou")
	assert_true(candidates.size() >= 3, "aspoň jedno místo za zády")
	assert_true(candidates[2].z > 1.0, "za zády = proti natočení")
	assert_vec_almost_eq(Melee.pick_drop_point(candidates, [false, false, false]), candidates[0], 0.001, "volno")
	assert_vec_almost_eq(Melee.pick_drop_point(candidates, [true, false, false]), candidates[1], 0.001, "zeď před")
	assert_vec_almost_eq(Melee.pick_drop_point(candidates, [true, true, false]), candidates[2], 0.001, "i u nohou")
	var all_blocked: Array = []
	all_blocked.resize(candidates.size())
	all_blocked.fill(true)
	assert_vec_almost_eq(Melee.pick_drop_point(candidates, all_blocked), candidates[1], 0.001, "nic volného")


## Pravidla 14 a 18: unavený úder zraňuje méně a má delší cyklus; nic netušící zombie dostane víc.
func test_swing_profile_tired_and_unaware_damage() -> void:
	var stats := {"damage": 20.0, "cycle": 0.5, "hit_time": 0.3, "stamina": 7.0}
	var tune := {"tired_damage": 0.5, "tired_slowdown": 1.5}
	var fresh := Melee.swing_profile(stats, false, tune)
	assert_almost_eq(fresh["damage"], 20.0)
	assert_almost_eq(fresh["cycle"], 0.5)
	assert_almost_eq(fresh["hit_time"], 0.3)
	var tired := Melee.swing_profile(stats, true, tune)
	assert_almost_eq(tired["damage"], 10.0)
	assert_almost_eq(tired["cycle"], 0.75)
	assert_almost_eq(tired["hit_time"], 0.3, 0.0001, "čas do zásahu se nemění")
	assert_true(tired["tired"], "označený jako unavený")
	assert_almost_eq(stats["damage"], 20.0, 0.0001, "vstup se nemění")
	assert_almost_eq(Melee.hit_damage(20.0, true, 2.0), 40.0)
	assert_almost_eq(Melee.hit_damage(20.0, false, 2.0), 20.0)


## Pravidla 19–20: zásah zapotácí; během zapotácení ani během odolnosti po něm se neprodlouží.
func test_stagger_does_not_extend_and_immunity_follows() -> void:
	var hit := Melee.apply_stagger(0.0, 0.0, 1.0)
	assert_true(hit["staggered"], "první zásah zapotácí")
	assert_almost_eq(hit["stagger_left"], 1.0)
	var again := Melee.apply_stagger(0.4, 0.0, 2.0)
	assert_true(not again["staggered"], "během zapotácení se neprodlouží")
	assert_almost_eq(again["stagger_left"], 0.4)
	# Konec zapotácení spustí odolnost.
	var t := Melee.tick_stagger(0.3, 0.0, 0.5, 0.8)
	assert_almost_eq(t["stagger_left"], 0.0)
	assert_almost_eq(t["immunity_left"], 0.8, 0.0001, "odolnost od konce zapotácení")
	assert_true(t["ended"], "zapotácení právě skončilo")
	var immune := Melee.apply_stagger(0.0, 0.5, 1.5)
	assert_true(not immune["staggered"], "během odolnosti nezastaví")
	assert_almost_eq(immune["stagger_left"], 0.0)
	t = Melee.tick_stagger(0.0, 0.5, 0.6, 0.8)
	assert_almost_eq(t["immunity_left"], 0.0)
	assert_true(not t["ended"])
	assert_true(Melee.apply_stagger(0.0, 0.0, 1.5)["staggered"], "po odolnosti zase zapotácí")
	assert_true(not Melee.apply_stagger(0.0, 0.0, 0.0)["staggered"], "nulové zapotácení nic")


## Pravidlo 25: zásah ubere bod výdrže; ≤ 25 % (nejméně 1) praská; 0 = rozbitý.
func test_wear_cracking_and_breaking() -> void:
	assert_eq(Melee.wear(34), 33)
	assert_eq(Melee.wear(0), 0, "pod nulu ne")
	assert_true(not Melee.is_cracking(9, 34), "9/34 ještě ne")
	assert_true(Melee.is_cracking(8, 34), "8/34 ≤ 25 %")
	assert_true(Melee.is_cracking(1, 3), "nejméně 1 bod praská vždy")
	assert_true(not Melee.is_cracking(2, 3), "2/3 ne")
	assert_true(Melee.is_cracking(1, 1), "láhev praská hned")
	assert_true(not Melee.is_cracking(0, 3), "rozbitý už nepraská")
	assert_true(Melee.is_broken(0) and not Melee.is_broken(1))


## Pravidlo 10: kliknutí v posledních 0,15 s cyklu se zapamatuje, dřív se zahodí.
func test_buffer_click_only_near_end_of_cycle() -> void:
	assert_true(Melee.accepts_buffered_click(0.1), "zbývá 0,1 s")
	assert_true(Melee.accepts_buffered_click(0.15), "hranice")
	assert_true(not Melee.accepts_buffered_click(0.3), "moc brzy")


## BUG-22: úder zrušený chycením je „přerušený“, jen když ještě nenastal zásah; v doběhu po
## zásahu (i naprázdno) už se vyhodnotil a nepočítá se dvakrát.
func test_swing_interrupted_only_before_hit() -> void:
	assert_true(Melee.swing_interrupted(true, false), "chycen v nápřahu")
	assert_true(not Melee.swing_interrupted(true, true), "chycen v doběhu po zásahu")
	assert_true(not Melee.swing_interrupted(false, false), "nemáchal")


## Pravidlo 18: bonus jen na zombii ve WANDER / INVESTIGATE / SEARCH, která nevstává,
## není omámená ani zapotácená.
func test_unaware_states() -> void:
	var S := ZombieBrain.State
	assert_true(Melee.is_unaware_state(S.WANDER, false, false, false))
	assert_true(Melee.is_unaware_state(S.INVESTIGATE, false, false, false))
	assert_true(Melee.is_unaware_state(S.SEARCH, false, false, false))
	assert_true(not Melee.is_unaware_state(S.CHASE, false, false, false))
	assert_true(not Melee.is_unaware_state(S.ATTACK, false, false, false))
	assert_true(not Melee.is_unaware_state(S.WANDER, true, false, false), "vstává")
	assert_true(not Melee.is_unaware_state(S.WANDER, false, true, false), "omámená")
	assert_true(not Melee.is_unaware_state(S.SEARCH, false, false, true), "zapotácená")


## Pravidla 17, 20, 22: zásah ubere zdraví i během zapotácení; při 0 zombie umře.
func test_resolve_hit_health_stagger_and_death() -> void:
	var r := Melee.resolve_hit(100.0, 0.0, 0.0, 47.2, 0.9)
	assert_almost_eq(r["health"], 52.8, 0.0001)
	assert_true(r["staggered"] and not r["killed"])
	assert_almost_eq(r["stagger_left"], 0.9)
	r = Melee.resolve_hit(52.8, 0.5, 0.0, 47.2, 0.9)
	assert_almost_eq(r["health"], 5.6, 0.0001, "během zapotácení ubírá")
	assert_true(not r["staggered"], "ale neprodlouží")
	assert_almost_eq(r["stagger_left"], 0.5)
	r = Melee.resolve_hit(5.6, 0.0, 0.3, 47.2, 0.9)
	assert_almost_eq(r["health"], 0.0)
	assert_true(r["killed"], "zdraví 0 = smrt")
	assert_true(not r["staggered"], "mrtvá se nepotácí")
	r = Melee.resolve_hit(30.0, 0.0, 0.0, 0.0, 0.6)
	assert_almost_eq(r["health"], 30.0, 0.0001, "odstrčení nezraňuje")
	assert_true(r["staggered"] and not r["killed"])


## Kolo 2, pravidlo 38: výseč dosahu na zemi (trojúhelníky z hráče, yaw 0 = do -Z).
func test_arc_fan_spans_reach_and_arc() -> void:
	var v := Melee.arc_fan(1.5, 120.0, 12)
	assert_eq(v.size(), 36, "3 vrcholy na segment")
	assert_vec_almost_eq(v[0], Vector3.ZERO, 0.0001, "střed u hráče")
	var half := deg_to_rad(60.0)
	assert_vec_almost_eq(v[1], Vector3(sin(half), 0.0, -cos(half)) * 1.5, 0.0001, "kraj výseče")
	assert_vec_almost_eq(v[v.size() - 1], Vector3(-sin(half), 0.0, -cos(half)) * 1.5, 0.0001, "druhý kraj")
	for i in range(1, v.size(), 3):
		assert_almost_eq(v[i].length(), 1.5, 0.0001, "vnější vrchol na dosahu")


## Sekce 12 (definice): účinek rány S = clamp(poškození / ref) a tvrdost E = clamp(KE × H / ref).
func test_hit_effect_and_hardness_are_clamped_ratios() -> void:
	assert_almost_eq(Melee.hit_effect(20.0, 40.0), 0.5, 0.0001)
	assert_almost_eq(Melee.hit_effect(47.2, 40.0), 1.0, 0.0001, "silná rána = 1")
	assert_almost_eq(Melee.hit_effect(0.0, 40.0), 0.0, 0.0001, "odstrčení = 0")
	assert_almost_eq(Melee.hit_effect(10.0, 0.0), 1.0, 0.0001, "nulový ref nedělí nulou")
	assert_almost_eq(Melee.hit_hardness(55.0, 110.0), 0.5, 0.0001)
	assert_almost_eq(Melee.hit_hardness(300.0, 110.0), 1.0, 0.0001)
	assert_almost_eq(Melee.hit_hardness(-1.0, 110.0), 0.0, 0.0001)


## Pravidlo 74: cuk = flinch_min + (flinch_max − flinch_min) × S, roste monotónně; útlum 1 → 0
## za `tune_flinch_time`.
func test_flinch_angle_and_envelope() -> void:
	var p := {"flinch_min": 0.08, "flinch_max": 0.35}
	assert_almost_eq(Melee.flinch_angle(0.0, p), 0.08, 0.0001, "S = 0")
	assert_almost_eq(Melee.flinch_angle(1.0, p), 0.35, 0.0001, "S = 1")
	assert_almost_eq(Melee.flinch_angle(0.03, p), 0.088, 0.001, "kýbl ~0,09 rad")
	var prev := -1.0
	for i in 11:
		var a := Melee.flinch_angle(float(i) / 10.0, p)
		assert_true(a > prev, "monotónní v S = %.1f" % (float(i) / 10.0))
		prev = a
	assert_almost_eq(Melee.flinch_envelope(0.0, 0.18), 1.0, 0.0001, "začátek naplno")
	assert_almost_eq(Melee.flinch_envelope(0.18, 0.18), 0.0, 0.0001, "konec")
	assert_almost_eq(Melee.flinch_envelope(0.5, 0.18), 0.0, 0.0001, "po konci")
	var mid := Melee.flinch_envelope(0.09, 0.18)
	assert_true(mid > 0.0 and mid < 1.0, "plynulý návrat: %s" % mid)
	assert_almost_eq(Melee.flinch_envelope(0.0, 0.0), 0.0, 0.0001, "nulová doba = bez cuku")


## Pravidla 74 a 77: reakce zásahu pro záznam a obraz. Zabití a vstávající zombie necuknou.
func test_hit_reaction() -> void:
	assert_eq(Melee.hit_reaction(false, false, true), &"stagger")
	assert_eq(Melee.hit_reaction(false, false, false), &"flinch", "při odolnosti aspoň cuk")
	assert_eq(Melee.hit_reaction(true, false, false), &"none", "zabití")
	assert_eq(Melee.hit_reaction(false, true, false), &"none", "vstává")
	# Kolo 2B (pravidla 59 a 105): sražení a podražení cuk nahradí pádem, ležící jen záblesk.
	assert_eq(Melee.hit_reaction(false, false, false, true), &"down", "srazila ji")
	assert_eq(Melee.hit_reaction(true, false, false, true), &"none", "zabití má přednost")


## Test pilíře, pravidla 75 a 80: zásah během odolnosti ani zapotácení nezapotácí, nezmění
## časovače a neodhodí (jen cukne). Odhoz jen se zapotácením.
func test_pillar_hit_during_immunity_does_not_knock_back() -> void:
	var r := Melee.resolve_hit(100.0, 0.0, 0.5, 47.2, 0.9, 0.63)
	assert_true(not r["staggered"], "odolnost nezapotácí")
	assert_almost_eq(r["immunity_left"], 0.5, 0.0001, "odolnost se nemění")
	assert_almost_eq(r["stagger_left"], 0.0, 0.0001, "zapotácení se nemění")
	assert_almost_eq(r["knockback"], 0.0, 0.0001, "bez odhozu")
	r = Melee.resolve_hit(100.0, 0.4, 0.0, 10.0, 0.9, 0.63)
	assert_almost_eq(r["stagger_left"], 0.4, 0.0001, "zapotácení neprodlouží")
	assert_almost_eq(r["knockback"], 0.0, 0.0001, "během zapotácení bez odhozu")
	r = Melee.resolve_hit(100.0, 0.0, 0.0, 10.0, 0.9, 0.63)
	assert_true(r["staggered"])
	assert_almost_eq(r["knockback"], 0.63, 0.0001, "se zapotácením odhodí")
	r = Melee.resolve_hit(5.0, 0.0, 0.0, 10.0, 0.9, 0.63)
	assert_almost_eq(r["knockback"], 0.0, 0.0001, "mrtvá neodlétá")


## Test pilíře, pravidlo 81: odhoz nekoupí víc času než polovinu odolnosti,
## max(knockback_max, shove_knockback) / chase_speed ≤ 0,5 × stagger_immunity. Hlídá i ladění (1,9 m).
func test_pillar_knockback_buys_less_than_half_immunity() -> void:
	var melee: Node = preload("res://scenes/player/melee.gd").new()
	var zombie: Node = preload("res://scenes/zombie/zombie.gd").new()
	var kb_max: float = melee.get("tune_knockback_max")
	var shove: float = melee.get("tune_shove_knockback")
	var speed: float = zombie.get("tune_chase_speed")
	var immunity: float = zombie.get("tune_stagger_immunity")
	melee.free()
	zombie.free()
	assert_true(Melee.knockback_time_ok(kb_max, shove, speed, immunity),
		"%.2f / %.1f ≤ 0,5 × %.2f" % [maxf(kb_max, shove), speed, immunity])
	assert_almost_eq(maxf(kb_max, shove) / speed, 0.27, 0.01, "1,2 / 4,5")
	assert_true(not Melee.knockback_time_ok(1.9, shove, speed, immunity), "knockback_max 1,9 m test poruší")


## Sekce 12.3, pravidla 82–84: připravený úder. Kladivo: dosah s tolerancí 1,23 m, 0,29 s do zásahu,
## zombie v CHASE 4,5 m/s, rozšířený dosah + 1,8 m, čeká nejvýš 0,4 s.
func test_ready_decision() -> void:
	var now := Melee.ReadyStep.SWING_NOW
	assert_eq(Melee.ready_decision(1.1, 4.5, 0.29, 1.03, 0.2, 1.8, 0.0, 0.4), now, "v dosahu")
	assert_eq(Melee.ready_decision(2.9, 4.5, 0.29, 1.03, 0.2, 1.8, 0.0, 0.4), Melee.ReadyStep.WAIT, "2,9 m čeká")
	assert_eq(Melee.ready_decision(2.5, 4.5, 0.29, 1.03, 0.2, 1.8, 0.1, 0.4), now, "2,5 m dojde do dosahu")
	assert_eq(Melee.ready_decision(2.0, 0.0, 0.29, 1.03, 0.2, 1.8, 0.39, 0.4), Melee.ReadyStep.WAIT, "stojí")
	assert_eq(Melee.ready_decision(2.0, 0.0, 0.29, 1.03, 0.2, 1.8, 0.4, 0.4), Melee.ReadyStep.SWING_TIMEOUT)
	assert_eq(Melee.ready_decision(2.0, -3.0, 0.29, 1.03, 0.2, 1.8, 0.0, 0.4), Melee.ReadyStep.WAIT,
		"vzdaluje se: záporná rychlost nepomáhá")
	assert_eq(Melee.ready_decision(3.5, 4.5, 0.29, 1.03, 0.2, 1.8, 0.0, 0.4), now, "mimo rozšířený dosah")
	assert_eq(Melee.ready_decision(INF, 0.0, 0.29, 1.03, 0.2, 1.8, 0.0, 0.4), now, "žádná zombie")


## Simulace kliknutí (`click_times`, s) krokem 1/60 s přes `swing_step`. Vrací časy začátků švihů.
func _swing_starts(click_times: Array, cycle: float, decide: Callable, duration: float) -> Array[float]:
	var dt := 1.0 / 60.0
	var state := Melee.swing_state()
	var starts: Array[float] = []
	var next_click := 0
	var t := 0.0
	while t < duration:
		var pressed := false
		while next_click < click_times.size() and float(click_times[next_click]) <= t:
			pressed = true
			next_click += 1
		state = Melee.swing_step(state, dt, pressed, cycle, decide)
		if state["started"]:
			starts.append(t)
		t += dt
	return starts


## Test pilíře, pravidlo 87: čekání připraveného úderu cyklus nezkracuje. Rozestup začátků švihů
## je vždy aspoň cyklus, a když úder čeká, čekání se do cyklu nepočítá (přidá se k němu).
func test_pillar_ready_wait_does_not_shorten_cycle() -> void:
	var cycle := 0.5
	var clicks: Array = []
	for i in 10:
		clicks.append(i * 0.1)
	var spam: Array = []
	for i in 600:
		spam.append(i / 60.0)
	var now := func(_waited: float) -> int: return Melee.ReadyStep.SWING_NOW
	var wait := func(waited: float) -> int:
		return Melee.ReadyStep.WAIT if waited < 0.25 else Melee.ReadyStep.SWING_NOW
	var standing := func(waited: float) -> int:
		return Melee.ready_decision(2.0, 0.0, 0.29, 1.03, 0.2, 1.8, waited, 0.4)
	for decide: Callable in [now, wait, standing]:
		for input: Array in [clicks, spam]:
			var starts := _swing_starts(input, cycle, decide, 10.0)
			assert_true(starts.size() >= 2, "aspoň dva švihy")
			for i in range(1, starts.size()):
				assert_true(starts[i] - starts[i - 1] >= cycle - 0.0001,
					"rozestup %.3f ≥ cyklus %.2f" % [starts[i] - starts[i - 1], cycle])
	# Čekání 0,25 s se přičte k cyklu, ne odečte (zapamatované kliknutí na konci cyklu čeká znovu).
	var waited := _swing_starts(spam, cycle, wait, 3.0)
	assert_true(waited[1] - waited[0] >= cycle + 0.25 - 1.0 / 60.0, "cyklus + čekání")
	# Deset kliknutí po 0,1 s bez čekání: první hned, další jen ze zapamatovaného kliknutí
	# v posledních 0,15 s cyklu (0,4 a 0,9 s), zbytek se zahodí.
	assert_eq(_swing_starts(clicks, cycle, now, 10.0).size(), 3)


## Pravidlo 86: čekání nic nestojí (švih začne až po něm) a další stisk během čekání se zahodí.
func test_ready_wait_discards_presses_and_starts_later() -> void:
	var wait := func(waited: float) -> int:
		return Melee.ReadyStep.WAIT if waited < 0.2 else Melee.ReadyStep.SWING_NOW
	var state := Melee.swing_step(Melee.swing_state(), 0.016, true, 0.5, wait)
	assert_eq(state["phase"], Melee.SwingPhase.READY)
	assert_true(state["began"] and not state["started"], "začalo čekání, švih ne")
	for i in 20:
		state = Melee.swing_step(state, 0.016, true, 0.5, wait)
		if state["started"]:
			break
	assert_true(state["started"], "švih po čekání")
	assert_eq(state["phase"], Melee.SwingPhase.SWING)
	assert_true(not state["buffered"], "stisky během čekání se zahodily")


## Pravidlo 89: stav výseče dosahu, při víc stavech najednou vyhraje pozdější v seznamu
## (normální < zombie v dosahu < připravený úder čeká < zásah).
func test_arc_state_priority() -> void:
	assert_eq(Melee.arc_state(false, false, false), Melee.ArcState.NORMAL)
	assert_eq(Melee.arc_state(true, false, false), Melee.ArcState.IN_REACH)
	assert_eq(Melee.arc_state(true, true, false), Melee.ArcState.READY)
	assert_eq(Melee.arc_state(false, true, false), Melee.ArcState.READY)
	assert_eq(Melee.arc_state(true, true, true), Melee.ArcState.FLASH)
	var arc := preload("res://scenes/player/reach_arc.gd")
	assert_almost_eq(arc.state_color(Melee.ArcState.NORMAL).a, 0.25, 0.001)
	assert_almost_eq(arc.state_color(Melee.ArcState.IN_REACH).a, 0.45, 0.001)
	var ready: Color = arc.state_color(Melee.ArcState.READY)
	assert_almost_eq(ready.a, 0.5, 0.001)
	assert_true(ready.r > 0.8 and ready.g > 0.7 and ready.b < 0.4, "žlutá")


# --- Kolo 2B: zóny (pravidla 50–57) -------------------------------------------

## Pravidla 50–52 a 57: hlava × (1 + bonus × (1 − s)), omráčení × 1,5 se stropem, odhoz × 0,5;
## nohy × 0,6, zapotácení × 0,5, bez odhozu, kulhání; trup beze změny. Strop 48 / 95 HP.
func test_zone_hit_multipliers_and_cap() -> void:
	var p := _zone_params()
	var stats := {"damage": 30.0, "stagger": 1.0, "knockback": 0.6}
	var torso := Melee.zone_hit(stats, Melee.Zone.TORSO, 0.0, false, false, p)
	assert_almost_eq(float(torso["damage"]), 30.0, 0.0001, "trup = základ")
	assert_almost_eq(float(torso["stagger"]), 1.0, 0.0001)
	assert_almost_eq(float(torso["knockback"]), 0.6, 0.0001)
	assert_almost_eq(float(torso["limp_step"]), 0.0, 0.0001, "trup nekulhá")
	var head := Melee.zone_hit({"damage": 20.0, "stagger": 1.0, "knockback": 0.6}, Melee.Zone.HEAD, 0.5, false,
		false, p)
	assert_almost_eq(float(head["damage"]), 30.0, 0.0001, "20 × 1,5")
	assert_almost_eq(float(head["stagger"]), 1.5, 0.0001, "omráčení × 1,5")
	assert_almost_eq(float(head["knockback"]), 0.3, 0.0001, "odhoz × 0,5")
	var stun_cap := Melee.zone_hit({"damage": 1.0, "stagger": 2.0, "knockback": 0.0}, Melee.Zone.HEAD, 0.0, false,
		false, p)
	assert_almost_eq(float(stun_cap["stagger"]), 2.5, 0.0001, "strop zapotácení")
	var legs := Melee.zone_hit(stats, Melee.Zone.LEGS, 0.9, false, false, p)
	assert_almost_eq(float(legs["damage"]), 18.0, 0.0001, "nohy × 0,6")
	assert_almost_eq(float(legs["stagger"]), 0.5, 0.0001, "nohy zapotácí na půl")
	assert_almost_eq(float(legs["knockback"]), 0.0, 0.0001, "nohy neodhodí")
	assert_almost_eq(float(legs["limp_step"]), 0.19, 0.0001, "nůž 0,1 × 1,9")
	var capped := Melee.zone_hit({"damage": 47.2, "stagger": 1.0, "knockback": 0.6}, Melee.Zone.HEAD, 0.3, false,
		false, p)
	assert_almost_eq(float(capped["damage"]), 48.0, 0.0001, "vědomá: strop 0,48 × 100")
	var unaware := Melee.zone_hit({"damage": 47.2, "stagger": 1.0, "knockback": 0.6}, Melee.Zone.HEAD, 0.3, true,
		false, p)
	assert_almost_eq(float(unaware["damage"]), 95.0, 0.0001, "nic netušící: strop 0,95 × 100")
	var tired := Melee.zone_hit(stats, Melee.Zone.TORSO, 0.0, true, true, p)
	assert_almost_eq(float(tired["damage"]), 30.0, 0.0001, "trup × 2 (zezadu) × 0,5 (unavený)")


## Pravidla 53, 54, 59, 60 a 100: kulhání klesá do podlahy; nohy podrazí a hlava srazí od prahu
## hybnosti, jen když zombie neleží, nevstává a nemá odolnost po vstání; trup nikdy.
func test_limp_and_knockdown_rules() -> void:
	assert_almost_eq(Melee.limp_after(1.0, 0.19, 0.6), 0.81, 0.0001)
	assert_almost_eq(Melee.limp_after(0.7, 0.19, 0.6), 0.6, 0.0001, "podlaha")
	assert_almost_eq(Melee.limp_after(0.8, 0.0, 0.6), 0.8, 0.0001, "bez kroku beze změny")
	assert_true(Melee.knocks_down(Melee.Zone.LEGS, 22.9, 15.0, 15.0, false, 0.0), "páčidlo podrazí")
	assert_true(not Melee.knocks_down(Melee.Zone.LEGS, 8.5, 15.0, 15.0, false, 0.0), "kladivo ne")
	assert_true(Melee.knocks_down(Melee.Zone.HEAD, 18.3, 15.0, 15.0, false, 0.0), "pánev do hlavy srazí")
	assert_true(not Melee.knocks_down(Melee.Zone.HEAD, 18.3, 15.0, 20.0, false, 0.0), "vlastní práh hlavy")
	assert_true(not Melee.knocks_down(Melee.Zone.TORSO, 50.0, 15.0, 15.0, false, 0.0), "trup nesrazí")
	assert_true(not Melee.knocks_down(Melee.Zone.LEGS, 22.9, 15.0, 15.0, true, 0.0), "ležící znovu ne")
	assert_true(not Melee.knocks_down(Melee.Zone.HEAD, 22.9, 15.0, 15.0, false, 1.0), "odolnost po vstání")


## Pravidla 58 a 60: pád 0,25 s, ležení 2,5 s, vstávání 0,6 s; póza 0 (stojí) až 1 (leží).
func test_down_phases_and_pose() -> void:
	assert_eq(Melee.down_phase(0.1, 0.25, 2.5, 0.6), Melee.DownPhase.FALL)
	assert_eq(Melee.down_phase(0.3, 0.25, 2.5, 0.6), Melee.DownPhase.LIE)
	assert_eq(Melee.down_phase(2.8, 0.25, 2.5, 0.6), Melee.DownPhase.RISE)
	assert_eq(Melee.down_phase(3.35, 0.25, 2.5, 0.6), Melee.DownPhase.NONE, "po 3,35 s stojí")
	assert_almost_eq(Melee.down_pose(0.0, 0.25, 2.5, 0.6), 0.0, 0.0001, "pád začíná ve stoje")
	assert_almost_eq(Melee.down_pose(0.25, 0.25, 2.5, 0.6), 1.0, 0.0001, "po pádu leží")
	assert_almost_eq(Melee.down_pose(1.5, 0.25, 2.5, 0.6), 1.0, 0.0001)
	var rising := Melee.down_pose(2.75 + 0.3, 0.25, 2.5, 0.6)
	assert_true(rising > 0.0 and rising < 0.5, "vstávání se nejdřív prudce zvedne: %s" % rising)
	assert_almost_eq(Melee.down_pose(3.35, 0.25, 2.5, 0.6), 0.0, 0.0001, "stojí")
	var mid_fall := Melee.down_pose(0.125, 0.25, 2.5, 0.6)
	assert_true(mid_fall > 0.0 and mid_fall < 1.0, "pád plynule")


# --- Sekce 14: nápřah, kopnutí, ležící zombie (pravidla 107–110) --------------------------------

## Pravidla 107, 108 a 110: klik = trup, plný nápřah = hlava; ležící nebo vstávající zombie dostane
## každou ránu předmětem do hlavy (i klik). Odstrčení zůstává trup i na ležící.
func test_strike_zone() -> void:
	assert_eq(Melee.strike_zone(false, false, true), Melee.Zone.TORSO, "klik = trup")
	assert_eq(Melee.strike_zone(true, false, true), Melee.Zone.HEAD, "plný nápřah = hlava")
	assert_eq(Melee.strike_zone(false, true, true), Melee.Zone.HEAD, "ležící: klik do hlavy")
	assert_eq(Melee.strike_zone(true, true, true), Melee.Zone.HEAD, "ležící: nápřah do hlavy")
	assert_eq(Melee.strike_zone(false, true, false), Melee.Zone.TORSO, "odstrčení ležící = trup")
	assert_eq(Melee.strike_zone(true, false, false), Melee.Zone.TORSO, "prázdné ruce se nenapřahují")


## Pravidlo 108: ukazatel nabití je plnící se výseč; během nabíjení oranžová, plně nabitá červená
## (jasně jiná než žlutý připravený úder). Měřítko výseče = nabití.
func test_charge_indicator() -> void:
	var arc := preload("res://scenes/player/reach_arc.gd")
	assert_almost_eq(arc.charge_scale(0.0), 0.0, 0.0001, "nenabito = nic")
	assert_almost_eq(arc.charge_scale(0.5), 0.5, 0.0001)
	assert_almost_eq(arc.charge_scale(2.0), 1.0, 0.0001, "nepřeteče")
	var charging: Color = arc.charge_color(0.6)
	var full: Color = arc.charge_color(1.0)
	assert_true(charging != full, "plné nabití má jinou barvu")
	assert_true(full.r > 0.9 and full.g < 0.3, "plně nabitá = červená")
	assert_true(full != arc.state_color(Melee.ArcState.READY), "jiná než připravený úder")


## BUG-31 (sekce 14.2): F3 rozliší podražení (nohy, kopnutí) a sražení (hlava); nad zombií i čas
## ležení a vstávání.
func test_down_text() -> void:
	assert_eq(Melee.down_word(Melee.Zone.LEGS), "PODRAŽENA")
	assert_eq(Melee.down_word(Melee.Zone.HEAD), "SRAŽENA")
	assert_eq(Melee.down_text(Melee.DownPhase.LIE, Melee.Zone.LEGS, 1.24), "PODRAŽENA, leží 1.2 s")
	assert_eq(Melee.down_text(Melee.DownPhase.FALL, Melee.Zone.HEAD, 3.0), "SRAŽENA, padá")
	assert_eq(Melee.down_text(Melee.DownPhase.RISE, Melee.Zone.HEAD, 0.0), "SRAŽENA, vstává")
	assert_eq(Melee.down_text(Melee.DownPhase.NONE, Melee.Zone.HEAD, 0.0), "")


## Pravidlo 109: kopnutí = zásah do nohou s vlastními `tune_kick_*` (nápřah, zotavení, dosah,
## stamina, hluk jako úder), hybnost `tune_kick_impulse` podrazí od `tune_trip_impulse`.
func test_kick_stats() -> void:
	var p := _zone_params()
	var kick := Stats.kick(p)
	assert_almost_eq(float(kick["hit_time"]), float(p["kick_windup"]), 0.0001, "zásah po nápřahu")
	assert_almost_eq(float(kick["cycle"]), float(p["kick_windup"]) + float(p["kick_recovery"]), 0.0001,
		"cyklus = nápřah + zotavení")
	assert_almost_eq(float(kick["reach"]), float(p["kick_range"]), 0.0001)
	assert_almost_eq(float(kick["stamina"]), float(p["kick_stamina"]), 0.0001)
	assert_almost_eq(float(kick["hit_noise"]), float(p["hit_noise_base"]), 0.0001, "hluk jako úder")
	assert_almost_eq(float(kick["momentum"]), float(p["kick_impulse"]), 0.0001)
	assert_almost_eq(float(kick["damage"]), float(p["kick_damage"]), 0.0001)
	assert_eq(int(kick["durability"]), Stats.NEVER, "kopnutí se neopotřebí")
	assert_true(Melee.knocks_down(Melee.Zone.LEGS, float(kick["momentum"]), 15.0, 15.0, false, 0.0),
		"výchozí kopnutí podrazí vědomou zombii")


## Pravidla 109 a 52–54: kopnutí = malé poškození, zapotácení na nohy, bez odhozu, kulhání;
## nic netušící × 2, unavený × 0,5. Do ležící jen poškození (bez kulhání).
func test_kick_hit() -> void:
	var p := _zone_params()
	var dmg := float(p["kick_damage"])
	var stand := Melee.kick_hit(p, false, false, false)
	assert_almost_eq(float(stand["damage"]), dmg, 0.0001, "poškození kopnutí")
	assert_almost_eq(float(stand["stagger"]), float(p["shove_stagger"]) * float(p["legs_stagger"]), 0.0001,
		"zapotácení jako odstrčení do nohou")
	assert_almost_eq(float(stand["knockback"]), 0.0, 0.0001, "nohy neodhodí")
	assert_almost_eq(float(stand["limp_step"]), float(p["limp_per_hit"]), 0.0001, "kulhání")
	var unaware := Melee.kick_hit(p, true, true, false)
	assert_almost_eq(float(unaware["damage"]), dmg * 2.0 * 0.5, 0.0001, "nic netušící × unavený")
	var down := Melee.kick_hit(p, false, false, true)
	assert_almost_eq(float(down["damage"]), dmg, 0.0001, "ležící: jen poškození")
	assert_almost_eq(float(down["limp_step"]), 0.0, 0.0001, "ležící: bez kulhání")
	assert_almost_eq(float(down["stagger"]), 0.0, 0.0001, "ležící: bez zapotácení")


## Parametry zón: výchozí `tune_*` Melee a zdraví zombie 100.
func _zone_params() -> Dictionary:
	var melee: Node = preload("res://scenes/player/melee.gd").new()
	var p: Dictionary = melee.call("params")
	melee.free()
	p["health"] = 100.0
	return p


## Pravidlo 100 (po hraní 2026-12-17, „boj je těžkopádný“): úder ani nápřah hráče nezasekne,
## výchozí zpomalení při švihu 0,85 a při nápřahu 0,95 (dřív 0,7 a 0,85).
func test_strike_slows_player_only_a_little() -> void:
	var melee: Node = preload("res://scenes/player/melee.gd").new()
	assert_almost_eq(float(melee.get("tune_swing_move_slow")), 0.85, 0.0001, "švih")
	assert_almost_eq(float(melee.get("tune_aim_move_slow")), 0.95, 0.0001, "nápřah")
	melee.free()


## Pravidlo 102: lehká zbraň zabije nejmenším počtem ran do trupu, který drží pilíř 2 (aspoň `min_hits`
## a čistý čas zabití ≥ 2 s). Rychlý nůž (cyklus 0,38 s) tak dostane 6 ran, pomalá lať (0,84 s) 3.
func test_light_hits_is_the_fewest_hits_pillar_two_allows() -> void:
	assert_eq(Melee.light_hits(0.38, 0.28, 3), 6, "nůž: 5 ran by bylo 1,80 s < 2 s")
	assert_eq(Melee.light_hits(0.40, 0.28, 3), 6, "láhev")
	assert_eq(Melee.light_hits(0.84, 0.35, 3), 3, "lať: 3 rány = 2,03 s")
	assert_eq(Melee.light_hits(2.0, 0.5, 3), 3, "pomalá věc nikdy pod min_hits")
	assert_eq(Melee.light_hits(0.84, 0.35, 4), 4, "min_hits zvedne počet")


## Pravidlo 102: lehká zbraň (`light` ve statistikách) dostane poškození do trupu tak, aby zabila za
## `light_hits` ran; silnější rána se nesnižuje, `light_hits` 0 = vypnuto, ostatní zbraně beze změny.
func test_light_damage_floors_light_weapons_only() -> void:
	var knife := {"damage": 11.3, "cycle": 0.38, "hit_time": 0.28, "light": true}
	var lath := {"damage": 7.3, "cycle": 0.84, "hit_time": 0.35, "light": true}
	var p := {"light_hits": 3, "health": 100.0}
	assert_eq(Stats.hits_to_kill(Melee.light_damage(knife, p), 100.0), 6, "nůž 6 ran")
	assert_eq(Stats.hits_to_kill(Melee.light_damage(lath, p), 100.0), 3, "lať 3 rány")
	assert_eq(Stats.hits_to_kill(Melee.light_damage(lath, {"light_hits": 3, "health": 200.0}), 200.0), 3,
		"podle zdraví zombie")
	var heavy := {"damage": 28.3, "cycle": 1.02, "hit_time": 0.37, "light": false}
	assert_almost_eq(Melee.light_damage(heavy, p), 28.3, 0.0001, "páčidlo beze změny")
	assert_almost_eq(Melee.light_damage(knife, {"light_hits": 0, "health": 100.0}), 11.3, 0.0001, "vypnuto")
	var strong := {"damage": 45.0, "cycle": 0.84, "hit_time": 0.35, "light": true}
	assert_almost_eq(Melee.light_damage(strong, p), 45.0, 0.0001, "silnější ránu nesnižuje")
	assert_almost_eq(Melee.light_damage({"damage": 5.0}, p), 5.0, 0.0001, "bez klíče light")


## Pravidlo 102 (dokročení): úder předmětem do trupu kliknutý do okna po zásahu posune hráče k zasažené
## zombii nejvýš o `step` a jen do dosahu. Mimo okno, vypnuté okno, mimo úhel, v dosahu, couvání pryč,
## nápřah do hlavy, kop i odstrčení (`torso_item` false) = 0.
func test_followup_step_moves_toward_hit_zombie_up_to_reach() -> void:
	var o := Vector3.ZERO
	var yaw := 0.0 # dopředu = −Z
	var far := Vector3(0.0, 0.0, -2.5)
	var none := Vector3.ZERO
	assert_almost_eq(Melee.followup_step(o, yaw, far, none, 0.2, 0.5, 0.45, 1.3, 120.0, true), 0.45, 0.0001,
		"plný krok")
	assert_almost_eq(Melee.followup_step(o, yaw, Vector3(0.0, 0.0, -1.5), none, 0.2, 0.5, 0.45, 1.3, 120.0, true),
		0.2, 0.0001, "jen do dosahu")
	assert_almost_eq(Melee.followup_step(o, yaw, Vector3(0.0, 0.0, -1.0), none, 0.2, 0.5, 0.45, 1.3, 120.0, true),
		0.0, 0.0001, "už v dosahu")
	assert_almost_eq(Melee.followup_step(o, yaw, far, none, 0.6, 0.5, 0.45, 1.3, 120.0, true), 0.0, 0.0001,
		"po okně")
	assert_almost_eq(Melee.followup_step(o, yaw, far, none, 0.0, 0.0, 0.45, 1.3, 120.0, true), 0.0, 0.0001,
		"okno 0 = vypnuto")
	assert_almost_eq(Melee.followup_step(o, yaw, Vector3(2.5, 0.0, 0.0), none, 0.2, 0.5, 0.45, 1.3, 120.0, true),
		0.0, 0.0001, "zombie mimo úhel (90° vpravo, kužel ±60°)")
	assert_almost_eq(Melee.followup_step(o, yaw, far, none, 0.2, 0.5, 0.45, 1.3, 120.0, false), 0.0, 0.0001,
		"hlava, kop, odstrčení")
	assert_almost_eq(Melee.followup_step(o, yaw, far, Vector3(0.0, 0.0, 1.0), 0.2, 0.5, 0.45, 1.3, 120.0, true),
		0.0, 0.0001, "couvá pryč")
	assert_almost_eq(Melee.followup_step(o, yaw, far, Vector3(0.7, 0.0, 0.7), 0.2, 0.5, 0.45, 1.3, 120.0, true),
		0.0, 0.0001, "šikmo pryč")
	assert_almost_eq(Melee.followup_step(o, yaw, far, Vector3(1.0, 0.0, 0.0), 0.2, 0.5, 0.45, 1.3, 120.0, true),
		0.45, 0.0001, "do strany se sčítá")
	assert_almost_eq(Melee.followup_step(o, yaw, far, Vector3(0.0, 0.0, -1.0), 0.2, 0.5, 0.45, 1.3, 120.0, true),
		0.45, 0.0001, "dopředu se sčítá")


## Pravidlo 102: krok dokročení v jednom snímku. Rychlost = délka / čas do zásahu, nejvýš zbytek,
## nikdy blíž než dosah (zombie se mezitím mohla přiblížit) a nic, když hráč táhne pryč.
func test_followup_advance_per_frame() -> void:
	assert_almost_eq(Melee.followup_advance(0.45, 2.5, 1.3, 1.6, 0.1, false), 0.16, 0.0001, "rychlost × delta")
	assert_almost_eq(Melee.followup_advance(0.05, 2.5, 1.3, 1.6, 0.1, false), 0.05, 0.0001, "zbytek")
	assert_almost_eq(Melee.followup_advance(0.45, 1.35, 1.3, 1.6, 0.1, false), 0.05, 0.0001, "jen do dosahu")
	assert_almost_eq(Melee.followup_advance(0.45, 1.2, 1.3, 1.6, 0.1, false), 0.0, 0.0001, "v dosahu stojí")
	assert_almost_eq(Melee.followup_advance(0.45, 2.5, 1.3, 1.6, 0.1, true), 0.0, 0.0001, "pryč ruší")
	assert_almost_eq(Melee.followup_advance(0.0, 2.5, 1.3, 1.6, 0.1, false), 0.0, 0.0001, "bez dokročení")
