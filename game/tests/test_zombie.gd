extends "res://tests/test_case.gd"

const Brain := preload("res://scripts/zombie/zombie_brain.gd")


func test_can_hear_within_radius() -> void:
	assert_true(Brain.can_hear(Vector3.ZERO, Vector3(7, 0, 0), 8.0, 1.0, false, 0.5), "7 m z 8 m slyší")
	assert_true(not Brain.can_hear(Vector3.ZERO, Vector3(9, 0, 0), 8.0, 1.0, false, 0.5), "9 m z 8 m neslyší")


func test_can_hear_ignores_height() -> void:
	assert_true(Brain.can_hear(Vector3.ZERO, Vector3(3, 50, 0), 4.0, 1.0, false, 0.5))


func test_can_hear_zero_radius_is_ignored() -> void:
	assert_true(not Brain.can_hear(Vector3.ZERO, Vector3.ZERO, 0.0, 1.0, false, 0.5))


func test_wall_muffles_noise() -> void:
	assert_true(Brain.can_hear(Vector3.ZERO, Vector3(7, 0, 0), 8.0, 1.0, false, 0.5))
	assert_true(not Brain.can_hear(Vector3.ZERO, Vector3(7, 0, 0), 8.0, 1.0, true, 0.5), "za zdí 4 m")
	assert_true(Brain.can_hear(Vector3.ZERO, Vector3(3, 0, 0), 8.0, 1.0, true, 0.5), "za zdí do 4 m")


func test_hearing_factor_scales_radius() -> void:
	assert_true(Brain.can_hear(Vector3.ZERO, Vector3(12, 0, 0), 8.0, 2.0, false, 0.5))


func test_sight_range_sneak_factor() -> void:
	assert_almost_eq(Brain.sight_range(14.0, false, 0.5), 14.0)
	assert_almost_eq(Brain.sight_range(14.0, true, 0.5), 7.0)


func test_can_see_in_cone() -> void:
	# Yaw 0 = pohled do -Z.
	var half := deg_to_rad(45.0)
	assert_true(Brain.can_see(Vector3.ZERO, 0.0, Vector3(0, 0, -10), 14.0, half, 1.5, false))
	assert_true(Brain.can_see(Vector3.ZERO, 0.0, Vector3(5, 0, -10), 14.0, half, 1.5, false), "26° je v kuželu")
	assert_true(not Brain.can_see(Vector3.ZERO, 0.0, Vector3(10, 0, -5), 14.0, half, 1.5, false), "63° mimo kužel")
	assert_true(not Brain.can_see(Vector3.ZERO, 0.0, Vector3(0, 0, 10), 14.0, half, 1.5, false), "za zády")


func test_can_see_respects_range_and_wall() -> void:
	var half := deg_to_rad(45.0)
	assert_true(not Brain.can_see(Vector3.ZERO, 0.0, Vector3(0, 0, -15), 14.0, half, 1.5, false), "mimo dosah")
	assert_true(not Brain.can_see(Vector3.ZERO, 0.0, Vector3(0, 0, -5), 14.0, half, 1.5, true), "za zdí")


func test_sense_radius_sees_behind_but_not_through_wall() -> void:
	var half := deg_to_rad(45.0)
	assert_true(Brain.can_see(Vector3.ZERO, 0.0, Vector3(0, 0, 1.0), 14.0, half, 1.5, false), "za zády zblízka")
	assert_true(not Brain.can_see(Vector3.ZERO, 0.0, Vector3(0, 0, 2.0), 14.0, half, 1.5, false), "za zády dál")
	assert_true(not Brain.can_see(Vector3.ZERO, 0.0, Vector3(0, 0, 1.0), 14.0, half, 1.5, true), "přes zeď ne")


func test_can_see_uses_passed_yaw() -> void:
	# Yaw +90° = pohled do -X.
	var half := deg_to_rad(45.0)
	assert_true(Brain.can_see(Vector3.ZERO, deg_to_rad(90.0), Vector3(-8, 0, 0), 14.0, half, 1.5, false))
	assert_true(not Brain.can_see(Vector3.ZERO, deg_to_rad(90.0), Vector3(8, 0, 0), 14.0, half, 1.5, false))


func test_lose_timer_resets_on_sight_or_noise_and_grows_in_silence() -> void:
	assert_almost_eq(Brain.update_lose_timer(1.5, true, false, 0.1), 0.0)
	assert_almost_eq(Brain.update_lose_timer(1.5, false, true, 0.1), 0.0)
	assert_almost_eq(Brain.update_lose_timer(1.5, false, false, 0.1), 1.6)


## Výpad (Tělo a útěk, pravidla 19–21): READY čeká, až zombie v CHASE vidí hráče do vzdálenosti spouštění.
func test_burst_ready_waits_for_sight_within_trigger_distance() -> void:
	var t := _burst_tune()
	var b := Brain.burst_initial()
	assert_eq(int(b["phase"]), Brain.Burst.READY)
	assert_eq(int(Brain.burst_step(b, true, false, 5.0, 0.1, t)["phase"]), Brain.Burst.READY, "nevidí")
	assert_eq(int(Brain.burst_step(b, true, true, 10.5, 0.1, t)["phase"]), Brain.Burst.READY, "moc daleko")
	assert_eq(int(Brain.burst_step(b, false, true, 5.0, 0.1, t)["phase"]), Brain.Burst.READY, "mimo CHASE")
	var started := Brain.burst_step(b, true, true, 10.0, 0.1, t)
	assert_eq(int(started["phase"]), Brain.Burst.TELEGRAPH)
	assert_almost_eq(float(started["t"]), 0.0)


## Pravidla 20 a 21: ohlášení 0,4 s běží rychlostí CHASE, pak výpad 2,5 s rychlostí výpadu, pak cooldown.
func test_burst_telegraph_then_burst_then_cooldown_then_ready() -> void:
	var t := _burst_tune()
	var b := {"phase": Brain.Burst.TELEGRAPH, "t": 0.0}
	assert_almost_eq(Brain.burst_speed(b, 4.5, 6.0), 4.5, 0.0001, "ohlášení = rychlost CHASE")
	b = _run_burst(b, 0.35, t)
	assert_eq(int(b["phase"]), Brain.Burst.TELEGRAPH)
	b = _run_burst(b, 0.1, t)
	assert_eq(int(b["phase"]), Brain.Burst.BURST)
	assert_almost_eq(Brain.burst_speed(b, 4.5, 6.0), 6.0, 0.0001)
	b = _run_burst(b, 2.4, t)
	assert_eq(int(b["phase"]), Brain.Burst.BURST)
	b = _run_burst(b, 0.15, t)
	assert_eq(int(b["phase"]), Brain.Burst.COOLDOWN)
	assert_almost_eq(Brain.burst_speed(b, 4.5, 6.0), 4.5, 0.0001)
	b = _run_burst(b, 6.9, t)
	assert_eq(int(b["phase"]), Brain.Burst.COOLDOWN, "dva výpady dělí aspoň cooldown")
	b = _run_burst(b, 0.15, t)
	assert_eq(int(b["phase"]), Brain.Burst.READY)


## Mimo CHASE (útok, hledání, sražení) se ohlášení zruší a výpad skončí do cooldownu; cooldown běží dál.
func test_burst_leaving_chase_cancels_telegraph_and_ends_burst() -> void:
	var t := _burst_tune()
	var tele := Brain.burst_step({"phase": Brain.Burst.TELEGRAPH, "t": 0.2}, false, false, INF, 0.05, t)
	assert_eq(int(tele["phase"]), Brain.Burst.READY)
	var burst := Brain.burst_step({"phase": Brain.Burst.BURST, "t": 1.0}, false, true, 1.0, 0.05, t)
	assert_eq(int(burst["phase"]), Brain.Burst.COOLDOWN)
	assert_almost_eq(float(burst["t"]), 0.0)
	var cool := Brain.burst_step({"phase": Brain.Burst.COOLDOWN, "t": 6.98}, false, false, INF, 0.05, t)
	assert_eq(int(cool["phase"]), Brain.Burst.READY, "cooldown běží i mimo CHASE")


## Zombie, která honí a vidí hráče blízko, `seconds` s po krocích 0,05 s.
func _run_burst(b: Dictionary, seconds: float, t: Dictionary) -> Dictionary:
	var left := seconds
	while left > 0.0001:
		var dt := minf(0.05, left)
		b = Brain.burst_step(b, true, true, 5.0, dt, t)
		left -= dt
	return b


func _burst_tune() -> Dictionary:
	return Brain.burst_tune(0.4, 2.5, 7.0, 10.0)


func test_speeds_are_ordered() -> void:
	assert_true(Brain.speeds_are_ordered(1.0, 2.2, 3.5, 4.5, 6.0, 6.5))
	assert_true(not Brain.speeds_are_ordered(1.0, 2.2, 3.5, 4.5, 6.6, 6.5), "burst rychlejší než sprint hráče")
	assert_true(not Brain.speeds_are_ordered(1.0, 3.6, 3.5, 4.5, 6.0, 6.5), "šetření rychlejší než chůze hráče")
	assert_true(not Brain.speeds_are_ordered(1.0, 2.2, 3.5, 3.4, 6.0, 6.5), "pronásledování pomalejší než chůze hráče")


## Základní vstupy automatu: nic se neděje.
func _inputs(overrides: Dictionary = {}) -> Dictionary:
	var base := {
		"sees_target": false, "heard_noise": false, "notice_progress": 0.0, "notice_time": 0.35,
		"lost_time": 0.0, "lose_sight_time": 2.5, "search_time_left": 6.0, "arrived": false,
		"distance_to_target": INF, "attack_distance": 1.0, "attack_time_left": 2.0,
	}
	base.merge(overrides, true)
	return base


func _next(state: Brain.State, overrides: Dictionary = {}) -> Brain.State:
	return Brain.next_state(state, _inputs(overrides))["state"]


func test_idle_states_stay_without_input() -> void:
	assert_eq(_next(Brain.State.WANDER), Brain.State.WANDER)
	assert_eq(_next(Brain.State.INVESTIGATE), Brain.State.INVESTIGATE)
	assert_eq(_next(Brain.State.SEARCH), Brain.State.SEARCH)
	assert_eq(_next(Brain.State.CHASE), Brain.State.CHASE)


func test_noise_starts_investigation_from_wander_and_search() -> void:
	assert_eq(_next(Brain.State.WANDER, {"heard_noise": true}), Brain.State.INVESTIGATE)
	assert_eq(_next(Brain.State.SEARCH, {"heard_noise": true}), Brain.State.INVESTIGATE)
	assert_eq(_next(Brain.State.INVESTIGATE, {"heard_noise": true}), Brain.State.INVESTIGATE)


func test_arrival_in_investigate_goes_to_search() -> void:
	assert_eq(_next(Brain.State.INVESTIGATE, {"arrived": true}), Brain.State.SEARCH)
	assert_eq(_next(Brain.State.INVESTIGATE, {"arrived": true, "heard_noise": true}), Brain.State.INVESTIGATE,
		"nový hluk přednost před příchodem")


func test_sight_needs_notice_time_before_chase() -> void:
	assert_eq(_next(Brain.State.WANDER, {"sees_target": true, "notice_progress": 0.2}), Brain.State.WANDER)
	assert_eq(_next(Brain.State.WANDER, {"sees_target": true, "notice_progress": 0.35}), Brain.State.CHASE)
	assert_eq(_next(Brain.State.INVESTIGATE, {"sees_target": true, "notice_progress": 0.4}), Brain.State.CHASE)
	assert_eq(_next(Brain.State.SEARCH, {"sees_target": true, "notice_progress": 0.4}), Brain.State.CHASE)


func test_chase_has_priority_over_hearing() -> void:
	assert_eq(_next(Brain.State.WANDER, {"sees_target": true, "notice_progress": 1.0, "heard_noise": true}), Brain.State.CHASE)
	assert_eq(_next(Brain.State.CHASE, {"heard_noise": true}), Brain.State.CHASE)


func test_chase_to_search_after_losing_trail() -> void:
	assert_eq(_next(Brain.State.CHASE, {"lost_time": 2.4}), Brain.State.CHASE)
	assert_eq(_next(Brain.State.CHASE, {"lost_time": 2.6}), Brain.State.SEARCH)


func test_chase_to_attack_emits_caught() -> void:
	var far: Dictionary = Brain.next_state(Brain.State.CHASE, _inputs({"sees_target": true, "notice_progress": 1.0, "distance_to_target": 1.5}))
	assert_eq(far["state"], Brain.State.CHASE)
	assert_true(not far["emit_caught"])
	var near: Dictionary = Brain.next_state(Brain.State.CHASE, _inputs({"sees_target": true, "notice_progress": 1.0, "distance_to_target": 0.9}))
	assert_eq(near["state"], Brain.State.ATTACK)
	assert_true(near["emit_caught"])


## Obrana 12.5 (pravidla 96 a 99): v aréně zombie drží do resetu, jinde pustí po `GRAB_DURATION_LEGACY` (rvačka drží přes hold).
func test_grab_released_only_without_hold() -> void:
	assert_true(not Brain.grab_released(0.0, true), "drží: nepustí ani po vypršení")
	assert_true(not Brain.grab_released(-1.0, true), "drží: nepustí ani pod nulou")
	assert_true(not Brain.grab_released(1.5, true), "drží: nepustí")
	assert_true(Brain.grab_released(0.0, false), "0.0.3: pustí po vypršení")
	assert_true(not Brain.grab_released(0.5, false), "0.0.3: ještě drží")
	var held: Dictionary = Brain.next_state(Brain.State.ATTACK, _inputs({"attack_time_left": 0.0, "grab_hold": true}))
	assert_eq(held["state"], Brain.State.ATTACK, "s hold zůstává v ATTACK")


func test_attack_cannot_be_interrupted_and_ends_in_search() -> void:
	assert_eq(_next(Brain.State.ATTACK, {"sees_target": true, "notice_progress": 1.0, "heard_noise": true, "attack_time_left": 1.0}), Brain.State.ATTACK)
	var done: Dictionary = Brain.next_state(Brain.State.ATTACK, _inputs({"attack_time_left": 0.0}))
	assert_eq(done["state"], Brain.State.SEARCH)
	assert_true(not done["emit_caught"])


func test_search_to_wander_only_after_time_expires() -> void:
	assert_eq(_next(Brain.State.SEARCH, {"search_time_left": 0.5}), Brain.State.SEARCH)
	assert_eq(_next(Brain.State.SEARCH, {"search_time_left": 0.0}), Brain.State.WANDER)


func _rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	return rng


func test_noisy_target_is_exact_up_close_and_error_grows_with_distance() -> void:
	var rng := _rng()
	assert_vec_almost_eq(Brain.noisy_target(Vector3(0, 0, 0), Vector3.ZERO, 0.15, rng), Vector3.ZERO, 0.0001, "vzdálenost 0")
	assert_vec_almost_eq(Brain.noisy_target(Vector3(10, 0, 0), Vector3.ZERO, 0.0, rng), Vector3(10, 0, 0), 0.0001, "bez chyby")
	var worst := 0.0
	for i in 200:
		var t := Brain.noisy_target(Vector3(18, 0, 0), Vector3.ZERO, 0.15, rng)
		worst = maxf(worst, t.distance_to(Vector3(18, 0, 0)))
	assert_true(worst <= 2.7 + 0.0001, "max 2,7 m u 18 m, bylo %s" % worst)
	assert_true(worst > 0.5, "chyba se opravdu projevuje")


func test_search_target_extrapolates_along_flight_direction() -> void:
	assert_vec_almost_eq(Brain.search_target(Vector3(2, 0, 2), Vector3(1, 0, 0), 3.0), Vector3(5, 0, 2))
	assert_vec_almost_eq(Brain.search_target(Vector3(2, 0, 2), Vector3(0, 5, 2), 3.0), Vector3(2, 0, 5), 0.001, "ignoruje výšku, normalizuje")
	assert_vec_almost_eq(Brain.search_target(Vector3(2, 0, 2), Vector3.ZERO, 3.0), Vector3(2, 0, 2), 0.001, "bez směru zůstane")


func test_wander_target_inside_radius() -> void:
	var rng := _rng()
	var home := Vector3(10, 0, -4)
	for i in 100:
		var t := Brain.pick_wander_target(home, 8.0, rng)
		assert_true(Vector2(t.x - home.x, t.z - home.z).length() <= 8.0001)
		assert_almost_eq(t.y, home.y)


func test_closest_visible_picks_nearest_of_visible_players() -> void:
	var zombie := Vector3.ZERO
	var players: Array[Vector3] = [Vector3(5, 0, 0), Vector3(2, 0, 0), Vector3(9, 0, 0)]
	assert_eq(Brain.closest_visible(zombie, players, [true, true, true]), 1)
	assert_eq(Brain.closest_visible(zombie, players, [true, false, true]), 0, "nejbližší není vidět")
	assert_eq(Brain.closest_visible(zombie, players, [false, false, false]), -1)
	assert_eq(Brain.closest_visible(zombie, [] as Array[Vector3], []), -1)


func test_min_post_grab_daze_lets_sneaking_player_leave_sense_radius() -> void:
	# (1,5 + 1,0 + 0,5) / 1,6 = 1,875 s
	assert_almost_eq(Brain.min_post_grab_daze(1.5, 1.0, 0.5, 1.6), 1.875)
	assert_true(Brain.POST_GRAB_DAZE_DEFAULT >= Brain.min_post_grab_daze(1.5, 1.0, 0.5, 1.6), "výchozí daze nestačí na plížení")


# --- FEEDING: kousač žere souseda (0.0.3c, promena_a_utek.md pravidla 12-15) ---

func test_feeding_sight_range_is_reduced_and_sneak_stacks() -> void:
	assert_almost_eq(Brain.feeding_sight_range(14.0, false, 0.5, 0.4), 5.6, 0.0001, "14 m × 0,4")
	assert_almost_eq(Brain.feeding_sight_range(14.0, true, 0.5, 0.4), 2.8, 0.0001, "plížení ještě ×0,5")
	assert_almost_eq(Brain.feeding_sight_range(14.0, false, 0.5, 0.0), 0.0, 0.0001, "slepý kousač")


func test_feeding_hear_radius_is_reduced() -> void:
	# Pravidlo 15: plížení 2 m, chůze 8 m, sprint 18 m × 0,4.
	assert_almost_eq(Brain.feeding_hear_radius(8.0, 1.0, 0.4), 3.2, 0.0001, "chůze")
	assert_almost_eq(Brain.feeding_hear_radius(18.0, 1.0, 0.4), 7.2, 0.0001, "sprint")
	assert_almost_eq(Brain.feeding_hear_radius(2.0, 1.0, 0.4), 0.8, 0.0001, "plížení")
	assert_almost_eq(Brain.feeding_hear_radius(8.0, 1.5, 0.4), 4.8, 0.0001, "tune_hearing_factor platí dál")
	# Plížení ve vzdálenosti vyrušení (2,5 m) zmenšený hluk nedoletí.
	assert_true(not Brain.can_hear(Vector3.ZERO, Vector3(2.5, 0, 0),
		Brain.feeding_hear_radius(2.0, 1.0, 0.4), 1.0, false, 0.5), "proplížení jde")


func test_feeding_disturbed_priority() -> void:
	# Argumenty: vzdálenost nejbližšího hráče, hranice, uviděl (po notice_time), uslyšel.
	assert_eq(Brain.feeding_disturbed(6.0, 2.5, false, false), 0, "nic")
	assert_eq(Brain.feeding_disturbed(2.5, 2.5, false, false), 0, "musí být blíž než hranice")
	assert_eq(Brain.feeding_disturbed(2.4, 2.5, false, false), 1, "přišel na talíř")
	assert_eq(Brain.feeding_disturbed(2.0, 2.5, true, true), 1, "blízkost má přednost")
	assert_eq(Brain.feeding_disturbed(4.0, 2.5, true, true), 2, "zrak před hlukem")
	assert_eq(Brain.feeding_disturbed(9.0, 2.5, false, true), 3, "hluk")


func _feed(overrides: Dictionary) -> Dictionary:
	var base := {"feed_player_distance": 10.0, "feed_disturb_distance": 2.5}
	base.merge(overrides, true)
	return Brain.next_state(Brain.State.FEEDING, _inputs(base))


func test_feeding_stays_without_input_and_never_wanders() -> void:
	var r := _feed({})
	assert_eq(r["state"], Brain.State.FEEDING, "žere dál")
	assert_eq(r["disturbed"], 0)
	assert_eq(_feed({"search_time_left": 0.0, "arrived": true, "lost_time": 99.0})["state"],
		Brain.State.FEEDING, "z FEEDING nikdy samo do WANDER ani SEARCH")
	assert_eq(_feed({"feed_player_distance": INF})["state"], Brain.State.FEEDING, "žádný hráč")


func test_feeding_disturbed_by_proximity_goes_chase() -> void:
	var r := _feed({"feed_player_distance": 2.0})
	assert_eq(r["state"], Brain.State.CHASE, "bez ohledu na zeď i plížení")
	assert_eq(r["disturbed"], 1)
	assert_true(not r["emit_caught"])


func test_feeding_disturbed_by_sight_needs_notice_time() -> void:
	assert_eq(_feed({"sees_target": true, "notice_progress": 0.2})["state"], Brain.State.FEEDING)
	var r := _feed({"sees_target": true, "notice_progress": 0.35})
	assert_eq(r["state"], Brain.State.CHASE)
	assert_eq(r["disturbed"], 2)


func test_feeding_disturbed_by_noise_goes_investigate() -> void:
	var r := _feed({"heard_noise": true})
	assert_eq(r["state"], Brain.State.INVESTIGATE)
	assert_eq(r["disturbed"], 3)


func test_feeding_is_appended_after_existing_states() -> void:
	# 0.0.3b a debug počítají s pořadím WANDER..ATTACK; FEEDING je až za nimi.
	assert_eq(Brain.State.ATTACK, 4)
	assert_eq(Brain.State.FEEDING, 5)
	assert_true(Brain.STATE_COLORS.has(Brain.State.FEEDING), "barva pro kapsli a F3")
	# Ostatní stavy vrací `disturbed` = 0.
	assert_eq(Brain.next_state(Brain.State.WANDER, _inputs({"heard_noise": true}))["disturbed"], 0)


## BUG-14: skriptovaný kousač nekoliduje s ničím (hráč ho nezastaví), jinak normální vrstvy.
func test_scripted_collision() -> void:
	assert_eq(Brain.scripted_collision(true, 4, 1), Vector2i(0, 0), "skriptovaný: bez vrstvy i masky")
	assert_eq(Brain.scripted_collision(false, 4, 1), Vector2i(4, 1), "po vyrušení / krmení normálně")


## BUG-16 (0.0.3d): plížícího se hráče blízký smysl cítí jen do `tune_close_sense_sneak`
## (0,8 m, pod dosahem nože 1,0 m); při chůzi a sprintu platí `tune_sense_radius` (1,5 m).
func test_close_sense_is_smaller_when_sneaking() -> void:
	assert_almost_eq(Brain.close_sense_radius(1.5, false, 0.8), 1.5)
	assert_almost_eq(Brain.close_sense_radius(1.5, true, 0.8), 0.8)
	assert_almost_eq(Brain.close_sense_radius(0.5, true, 0.8), 0.5, 0.0001, "plížení smysl nikdy nezvětší")
	# Plížící se hráč 1,0 m za zády (dosah nože) není vidět, chodící ano.
	var behind := Vector3(0, 0, 1.0)
	var sneak_r := Brain.close_sense_radius(1.5, true, 0.8)
	var walk_r := Brain.close_sense_radius(1.5, false, 0.8)
	assert_true(not Brain.can_see(Vector3.ZERO, 0.0, behind, 7.0, deg_to_rad(45.0), sneak_r, false), "plíživý nůž")
	assert_true(Brain.can_see(Vector3.ZERO, 0.0, behind, 14.0, deg_to_rad(45.0), walk_r, false), "chůze")


## BUG-16: zombie, která hráče teprve zaznamenává (reakce `notice_time`), zůstává ve svém
## stavu, takže se počítá jako nic netušící (× 2) až do konce reakce.
func test_zombie_stays_unaware_until_reaction_ends() -> void:
	var Melee := preload("res://scripts/player/melee_logic.gd")
	var during := _next(Brain.State.WANDER, {"sees_target": true, "notice_progress": 0.34})
	assert_eq(during, Brain.State.WANDER)
	assert_true(Melee.is_unaware_state(during, false, false, false), "během reakce nic netuší")
	var after := _next(Brain.State.WANDER, {"sees_target": true, "notice_progress": 0.35})
	assert_true(not Melee.is_unaware_state(after, false, false, false), "po reakci ví")


## BUG-17 (0.0.3d): zombie v dosahu chycení nejdřív `windup` s napřahuje výpad, chytí až na
## jeho konci a jen když je hráč pořád do dosahu + `reach_bonus`. Zapotácení výpad zruší.
func test_grab_lunge_windup_then_grab_or_miss() -> void:
	# lunge_step(lunge_left, in_chase, distance, attack_distance, reach_bonus, windup, staggered, delta)
	var start := Brain.lunge_step(0.0, true, 0.9, 1.0, 0.3, 0.4, false, 1.0 / 60.0)
	assert_almost_eq(float(start["lunge_left"]), 0.4, 0.0001, "výpad začne v dosahu")
	assert_true(not start["grab"], "nechytí hned")
	var far := Brain.lunge_step(0.0, true, 1.2, 1.0, 0.3, 0.4, false, 1.0 / 60.0)
	assert_almost_eq(float(far["lunge_left"]), 0.0, 0.0001, "mimo dosah výpad nezačne")
	var mid := Brain.lunge_step(0.4, true, 1.25, 1.0, 0.3, 0.4, false, 0.1)
	assert_almost_eq(float(mid["lunge_left"]), 0.3, 0.0001, "výpad běží i mimo dosah")
	assert_true(not mid["grab"] and not mid["cancelled"])
	var hit := Brain.lunge_step(0.05, true, 1.25, 1.0, 0.3, 0.4, false, 0.1)
	assert_true(hit["grab"], "na konci do dosahu + 0,3 m chytí")
	assert_almost_eq(float(hit["lunge_left"]), 0.0, 0.0001)
	var miss := Brain.lunge_step(0.05, true, 1.35, 1.0, 0.3, 0.4, false, 0.1)
	assert_true(not miss["grab"] and miss["cancelled"], "hráč ucukl, výpad minul")
	var lost := Brain.lunge_step(0.05, true, INF, 1.0, 0.3, 0.4, false, 0.1)
	assert_true(not lost["grab"], "bez zraku nechytí")
	var staggered := Brain.lunge_step(0.3, true, 0.5, 1.0, 0.3, 0.4, true, 0.1)
	assert_true(not staggered["grab"] and staggered["cancelled"], "zapotácení výpad zruší")
	assert_almost_eq(float(staggered["lunge_left"]), 0.0, 0.0001)
	var calm := Brain.lunge_step(0.3, false, 0.5, 1.0, 0.3, 0.4, false, 0.1)
	assert_true(not calm["grab"] and calm["cancelled"], "mimo CHASE výpad není")
	var instant := Brain.lunge_step(0.0, true, 0.9, 1.0, 0.3, 0.0, false, 0.1)
	assert_true(instant["grab"], "nápřah 0 = chycení hned jako v 0.0.3")


## Pravidlo 87: dosah hluku se zkontroluje dřív než paprsek zdi. Hluk dál než poloměr × sluch
## (× pásmo „tuší“, když se smí vyhodnotit) zombii neovlivní ani bez zdi, paprsek je zbytečný.
func test_noise_in_reach_before_wall_ray() -> void:
	assert_true(Brain.noise_in_reach(Vector3.ZERO, Vector3(7.9, 3.0, 0.0), 8.0, 1.0, 1.0), "7,9 m z 8 m")
	assert_true(not Brain.noise_in_reach(Vector3.ZERO, Vector3(8.1, 0.0, 0.0), 8.0, 1.0, 1.0), "8,1 m z 8 m")
	assert_true(Brain.noise_in_reach(Vector3.ZERO, Vector3(11.9, 0.0, 0.0), 8.0, 1.5, 1.0), "sluch × 1,5")
	assert_true(Brain.noise_in_reach(Vector3.ZERO, Vector3(12.7, 0.0, 0.0), 8.0, 1.0, 1.6), "pásmo tuší 8 × 1,6")
	assert_true(not Brain.noise_in_reach(Vector3.ZERO, Vector3(12.9, 0.0, 0.0), 8.0, 1.0, 1.6), "za pásmem")
	assert_true(not Brain.noise_in_reach(Vector3.ZERO, Vector3.ZERO, 0.0, 1.0, 1.6), "poloměr 0")
	assert_true(Brain.noise_in_reach(Vector3.ZERO, Vector3(7.9, 0.0, 0.0), 8.0, 1.0, 0.5), "pásmo pod 1 nezmenší")


## Pravidlo 87: hluk se zdrojem zombie slyší ostatní zombie s poloměrem × `zombie_factor`,
## hluk hráče a světa beze změny. Faktor 1 = bouchání (pravidlo 37) beze změny.
func test_zombie_noise_radius_scaled_by_factor() -> void:
	assert_almost_eq(Brain.heard_radius(15.0, Brain.NoiseSource.ZOMBIE, 0.5), 7.5, 0.0001, "zombie × 0,5")
	assert_almost_eq(Brain.heard_radius(15.0, Brain.NoiseSource.ZOMBIE, 1.0), 15.0, 0.0001, "výchozí 1,0")
	assert_almost_eq(Brain.heard_radius(12.0, Brain.NoiseSource.PLAYER, 0.5), 12.0, 0.0001, "hráč beze změny")
	assert_almost_eq(Brain.heard_radius(10.0, Brain.NoiseSource.WORLD, 0.5), 10.0, 0.0001, "svět beze změny")
	assert_almost_eq(Brain.heard_radius(10.0, Brain.NoiseSource.SELF, 1.0), 0.0, 0.0001, "vlastní hluk neslyší")


## Pravidlo 87: druh zdroje podle uzlu (null = svět, sama, skupina `player`, skupina `zombie`, jiný).
func test_noise_source_kind_from_node() -> void:
	var me := Node.new()
	me.add_to_group("zombie")
	var other := Node.new()
	other.add_to_group("zombie")
	var player := Node.new()
	player.add_to_group("player")
	var door := Node.new()
	assert_eq(Brain.noise_source_kind(null, me), Brain.NoiseSource.WORLD, "svět")
	assert_eq(Brain.noise_source_kind(me, me), Brain.NoiseSource.SELF, "sama")
	assert_eq(Brain.noise_source_kind(other, me), Brain.NoiseSource.ZOMBIE, "jiná zombie")
	assert_eq(Brain.noise_source_kind(player, me), Brain.NoiseSource.PLAYER, "hráč")
	assert_eq(Brain.noise_source_kind(door, me), Brain.NoiseSource.OTHER, "dveře")
	for n: Node in [me, other, player, door]:
		n.free()


## Pravidlo 87: hluk jiné zombie nikdy nevede k CHASE ani ho neudrží (žádné řetězení hordy).
## Zombie v CHASE ho nebere jako slyšený (nenuluje ztrátu stopy, nepřesměruje honičku), jinde
## je to obyčejný hluk (INVESTIGATE).
func test_zombie_noise_never_feeds_chase() -> void:
	assert_true(not Brain.noise_counts(Brain.State.CHASE, Brain.NoiseSource.ZOMBIE), "CHASE ignoruje zombie")
	assert_true(Brain.noise_counts(Brain.State.CHASE, Brain.NoiseSource.PLAYER), "CHASE slyší hráče")
	assert_true(Brain.noise_counts(Brain.State.CHASE, Brain.NoiseSource.WORLD), "CHASE slyší svět")
	for s: Brain.State in [Brain.State.WANDER, Brain.State.INVESTIGATE, Brain.State.SEARCH]:
		assert_true(Brain.noise_counts(s, Brain.NoiseSource.ZOMBIE), "stav %s slyší zombie" % s)
	assert_true(not Brain.noise_counts(Brain.State.WANDER, Brain.NoiseSource.SELF), "vlastní nikdy")
	assert_eq(_next(Brain.State.WANDER, {"heard_noise": true}), Brain.State.INVESTIGATE, "hluk = INVESTIGATE")


func _reason(state: Brain.State, overrides: Dictionary = {}) -> int:
	return Brain.next_state(state, _inputs(overrides))["reason"]


## Pravidlo 88: každý přechod z `next_state` nese důvod, bez přechodu NONE.
func test_next_state_reports_reason() -> void:
	assert_eq(_reason(Brain.State.WANDER), Brain.Reason.NONE, "bez přechodu")
	assert_eq(_reason(Brain.State.WANDER, {"sees_target": true, "notice_progress": 1.0}), Brain.Reason.SAW)
	assert_eq(_reason(Brain.State.WANDER, {"sees_target": true, "notice_progress": 1.0, "touched": true}),
		Brain.Reason.TOUCH, "dotek bez paprsku")
	assert_eq(_reason(Brain.State.WANDER, {"heard_noise": true}), Brain.Reason.HEARD_NOISE)
	assert_eq(_reason(Brain.State.INVESTIGATE, {"arrived": true}), Brain.Reason.ARRIVED)
	assert_eq(_reason(Brain.State.SEARCH, {"search_time_left": 0.0}), Brain.Reason.SEARCH_EXPIRED)
	assert_eq(_reason(Brain.State.CHASE, {"lost_time": 3.0}), Brain.Reason.LOST)
	assert_eq(_reason(Brain.State.CHASE, {"distance_to_target": 0.5}), Brain.Reason.GRAB)
	assert_eq(_reason(Brain.State.ATTACK, {"attack_time_left": 0.0}), Brain.Reason.RELEASED)
	assert_eq(_reason(Brain.State.FEEDING, {"heard_noise": true}), Brain.Reason.DISTURBED)
	assert_eq(_reason(Brain.State.INVESTIGATE, {"heard_noise": true}), Brain.Reason.NONE, "zůstává")
	assert_eq(Brain.reason_name(Brain.Reason.HEARD_STEP), "krok")
	assert_eq(Brain.reason_name(Brain.Reason.SAW), "viděla")


## Pravidlo 79: dotek do `touch_range` bez paprsku; plížícího jen do menší z hodnot dotek a blízký smysl.
func test_touch_without_ray() -> void:
	assert_true(Brain.touches(0.95, false, 1.0, 0.8), "0,95 m z 1,0")
	assert_true(not Brain.touches(1.05, false, 1.0, 0.8), "1,05 m z 1,0")
	assert_true(not Brain.touches(0.9, true, 1.0, 0.8), "plížícího jen do 0,8")
	assert_true(Brain.touches(0.75, true, 1.0, 0.8), "plížící 0,75 m")
	assert_true(Brain.touches(0.45, true, 0.5, 0.8), "dotek menší než plížení: platí dotek")
	assert_true(not Brain.touches(0.0, false, 0.0, 0.8), "dotek 0 = vypnuto")


## Pravidlo 82: krok hráče (hluk u hráče, ne plížení) do `step_chase_range` spustí CHASE, ne INVESTIGATE.
func test_close_player_step_starts_chase() -> void:
	var P := Brain.NoiseSource.PLAYER
	assert_true(Brain.step_starts_chase(P, true, false, 2.4, 2.5), "krok 2,4 m")
	assert_true(not Brain.step_starts_chase(P, true, false, 2.6, 2.5), "krok 2,6 m")
	assert_true(not Brain.step_starts_chase(P, true, true, 1.0, 2.5), "plížení ne")
	assert_true(not Brain.step_starts_chase(P, false, false, 1.0, 2.5), "úder hráče jinde než hráč ne")
	assert_true(not Brain.step_starts_chase(Brain.NoiseSource.ZOMBIE, true, false, 1.0, 2.5), "zombie ne")
	assert_true(not Brain.step_starts_chase(Brain.NoiseSource.WORLD, true, false, 1.0, 2.5), "svět ne")
	assert_true(not Brain.step_starts_chase(P, true, false, 0.0, 0.0), "dosah 0 = vypnuto")
	for s: Brain.State in [Brain.State.WANDER, Brain.State.INVESTIGATE, Brain.State.SEARCH]:
		var r: Dictionary = Brain.next_state(s, _inputs({"heard_noise": true, "heard_step": true}))
		assert_eq(r["state"], Brain.State.CHASE, "krok zblízka z %s" % s)
		assert_eq(r["reason"], Brain.Reason.HEARD_STEP)
	# Hystereze může hluk v SEARCH na chvíli spolknout, krok zblízka ne.
	assert_eq(_next(Brain.State.SEARCH, {"heard_step": true}), Brain.State.CHASE, "krok i přes hysterezi")
	assert_eq(_next(Brain.State.FEEDING, {"heard_noise": true, "heard_step": true}), Brain.State.INVESTIGATE,
		"žraní vyruší krok jako hluk")


## Pravidlo 95: ohlášení výpadu je aspoň jeden korekční cyklus, dolní mez `tune_burst_telegraph` 0,3 s.
## Mez platí v F1 (`@export_range`) i pro preset a `--tune` bota (`burst_tune` ji vynutí).
func test_burst_telegraph_has_floor_of_one_correction_cycle() -> void:
	assert_almost_eq(Brain.BURST_TELEGRAPH_MIN, 0.3)
	assert_almost_eq(float(Brain.burst_tune(0.2, 2.5, 7.0, 10.0)["telegraph"]), 0.3, 0.0001, "pod mez")
	assert_almost_eq(float(Brain.burst_tune(0.45, 2.5, 7.0, 10.0)["telegraph"]), 0.45, 0.0001, "nad mezí beze změny")
	var hint := ""
	for prop in (load("res://scenes/zombie/zombie.gd") as GDScript).get_script_property_list():
		if String(prop["name"]) == "tune_burst_telegraph":
			hint = String(prop["hint_string"])
	assert_almost_eq(float(hint.split(",")[0]), Brain.BURST_TELEGRAPH_MIN, 0.0001, "@export_range od 0,3: %s" % hint)


## Interiéry (pravidlo 29): dotek, chycení a dojití k cíli platí jen ve stejném patře. Vodorovná
## vzdálenost do 1,5 m výšky, jinak nekonečno (zombie pod stropem hráče nechytí).
func test_level_distance_ignores_other_floor() -> void:
	assert_almost_eq(Brain.level_distance(Vector3(0, 0, 0), Vector3(3, 0.4, 4)), 5.0, 0.0001, "stejné patro")
	assert_almost_eq(Brain.level_distance(Vector3(0, 0, 0), Vector3(0, 1.4, 1)), 1.0, 0.0001, "na rampě")
	assert_eq(Brain.level_distance(Vector3(0, 0, 0), Vector3(0, 3.0, 0.5)), INF, "patro výš")
	assert_eq(Brain.level_distance(Vector3(0, 3, 0), Vector3(0, 0.0, 0.5)), INF, "patro níž")


func test_opening_zombie_grabs_only_at_short_reach() -> void:
	assert_almost_eq(Brain.grab_reach(false, 1.0, 0.6), 1.0, 0.0001, "venku beze změny")
	assert_almost_eq(Brain.grab_reach(true, 1.0, 0.6), 0.6, 0.0001, "v otvoru krátký dosah")
	assert_almost_eq(Brain.grab_reach(true, 0.5, 0.6), 0.5, 0.0001, "nikdy víc než běžný dosah")
	assert_almost_eq(Brain.grab_bonus(false, 0.3), 0.3, 0.0001, "venku výpad dosahuje dál")
	assert_almost_eq(Brain.grab_bonus(true, 0.3), 0.0, 0.0001, "v otvoru bez přídavku")
	var dt := 1.0 / 60.0
	var out := Brain.lunge_step(0.0, true, 0.9, Brain.grab_reach(false, 1.0, 0.6), Brain.grab_bonus(false, 0.3), 0.4, false, dt)
	assert_true(float(out["lunge_left"]) > 0.0, "venku výpad začne na 0,9 m")
	var inside := Brain.lunge_step(0.0, true, 0.9, Brain.grab_reach(true, 1.0, 0.6), Brain.grab_bonus(true, 0.3), 0.4, false, dt)
	assert_true(float(inside["lunge_left"]) <= 0.0 and not bool(inside["grab"]), "v otvoru na 0,9 m nevyrazí")
	var close := Brain.lunge_step(0.0, true, 0.5, Brain.grab_reach(true, 1.0, 0.6), Brain.grab_bonus(true, 0.3), 0.4, false, dt)
	assert_true(float(close["lunge_left"]) > 0.0, "nalepený hráč v otvoru je chycen")
