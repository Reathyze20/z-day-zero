extends "res://tests/test_case.gd"
## Smysly hráče (docs/design/smysly.md): cena ohlédnutí, zorné pole, slyšitelnost, ochrana výpadu.

const View := preload("res://scripts/player/view_logic.gd")
const Brain := preload("res://scripts/zombie/zombie_brain.gd")

const EYE := Vector3(0.0, 1.0, 0.0)


func _params() -> Dictionary:
	return View.view_params(55.0, 100.0, 20.0, 10.0, 0.0)


## Směr z yaw (0 = do -Z) a vzdálenosti jako bod ve světě.
func _at(yaw: float, dist: float) -> Vector3:
	return Vector3(-sin(yaw) * dist, 0.0, -cos(yaw) * dist)


func _dir(deg: float) -> Vector3:
	var yaw := deg_to_rad(deg)
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func test_look_slow_factor_curve() -> void:
	assert_almost_eq(View.look_slow_factor(Vector3.ZERO, 0.0, 90.0, 0.7), 1.0, 0.0001, "stání")
	assert_almost_eq(View.look_slow_factor(_dir(0.0), 0.0, 90.0, 0.7), 1.0, 0.0001, "dívá se vpřed")
	assert_almost_eq(View.look_slow_factor(_dir(90.0), 0.0, 90.0, 0.7), 1.0, 0.0001, "90° zadarmo")
	assert_almost_eq(View.look_slow_factor(_dir(135.0), 0.0, 90.0, 0.7), 0.85, 0.0001, "135° uprostřed křivky")
	assert_almost_eq(View.look_slow_factor(_dir(180.0), 0.0, 90.0, 0.7), 0.7, 0.0001, "180°")
	assert_almost_eq(View.look_slow_factor(_dir(-135.0), 0.0, 90.0, 0.7), 0.85, 0.0001, "symetricky")
	assert_almost_eq(View.look_slow_factor(_dir(180.0), 0.0, 90.0, 1.0), 1.0, 0.0001, "1,0 = zadarmo")
	assert_almost_eq(View.look_slow_factor(_dir(180.0), 0.0, 180.0, 0.5), 1.0, 0.0001, "volný úhel 180")


func test_step_view_yaw_turns_from_first_frame() -> void:
	# 720 °/s: za 1/60 s 12°.
	var y := View.step_view_yaw(0.0, PI, 720.0, 1.0 / 60.0)
	assert_almost_eq(rad_to_deg(absf(y)), 12.0, 0.01, "první snímek už otáčí")
	var t := 0.0
	var yaw := 0.0
	while absf(angle_difference(yaw, PI)) > 0.0001 and t < 1.0:
		yaw = View.step_view_yaw(yaw, PI, 720.0, 1.0 / 60.0)
		t += 1.0 / 60.0
	assert_true(t <= 0.27, "180° za 0,25 s (%s)" % t)
	assert_almost_eq(View.step_view_yaw(0.1, 0.1, 720.0, 0.016), 0.1, 0.0001, "bez cíle stojí")
	# Kratší cesta přes ±π.
	var wrap := View.step_view_yaw(3.0, -3.0, 720.0, 0.001)
	assert_true(wrap > 3.0 or wrap < -3.0, "točí se kratší cestou")


func test_view_cone_boundaries() -> void:
	var p := _params()
	# Střed 55°, 20 m.
	assert_eq(View.view_zone(EYE, 0.0, _at(deg_to_rad(54.0), 15.0), p), View.Reason.SEEN_CENTER, "54°")
	assert_eq(View.view_zone(EYE, 0.0, _at(deg_to_rad(56.0), 15.0), p), View.Reason.ANGLE, "56° dál než periferie")
	assert_eq(View.view_zone(EYE, 0.0, _at(deg_to_rad(56.0), 8.0), p), View.Reason.SEEN_PERIPHERAL, "56° blízko")
	assert_eq(View.view_zone(EYE, 0.0, _at(deg_to_rad(99.0), 8.0), p), View.Reason.SEEN_PERIPHERAL, "99°")
	assert_eq(View.view_zone(EYE, 0.0, _at(deg_to_rad(101.0), 8.0), p), View.Reason.ANGLE, "101°")
	assert_eq(View.view_zone(EYE, 0.0, _at(deg_to_rad(99.0), 11.0), p), View.Reason.ANGLE, "periferie jen do 10 m")
	assert_eq(View.view_zone(EYE, 0.0, _at(0.0, 19.5), p), View.Reason.SEEN_CENTER, "dosah 20")
	assert_eq(View.view_zone(EYE, 0.0, _at(0.0, 20.5), p), View.Reason.RANGE, "za dosahem")
	assert_eq(View.view_zone(EYE, 0.0, _at(PI, 3.0), p), View.Reason.ANGLE, "za zády nic")


func test_sense_radius_sees_behind() -> void:
	var p := View.view_params(55.0, 100.0, 20.0, 10.0, 3.0)
	assert_eq(View.view_zone(EYE, 0.0, _at(PI, 2.9), p), View.Reason.SEEN_TOUCH, "těsně za zády")
	assert_eq(View.view_zone(EYE, 0.0, _at(PI, 3.1), p), View.Reason.ANGLE)


func test_wall_hides_even_in_center() -> void:
	var p := _params()
	var zone := View.view_zone(EYE, 0.0, _at(0.0, 5.0), p)
	assert_true(View.needs_wall_ray(zone))
	assert_eq(View.view_reason(zone, true), View.Reason.WALL)
	assert_true(not View.sees_character(EYE, 0.0, _at(0.0, 5.0), true, p), "zeď skryje")
	assert_true(View.sees_character(EYE, 0.0, _at(0.0, 5.0), false, p))
	# Kandidát mimo úhel paprsek nepotřebuje a zůstává ÚHEL.
	var far := View.view_zone(EYE, 0.0, _at(PI, 5.0), p)
	assert_true(not View.needs_wall_ray(far))
	assert_eq(View.view_reason(far, true), View.Reason.ANGLE)
	assert_eq(View.reason_name(View.Reason.WALL), "ZEĎ")


func test_visibility_hysteresis_and_fade() -> void:
	var s := View.visibility_initial()
	s = View.visibility_step(s, true, false, 0.05, 0.15, 0.12)
	assert_true(bool(s["shown"]), "vstup je okamžitý")
	assert_almost_eq(float(s["alpha"]), 1.0 / 3.0, 0.0001, "zobrazuje se plynule")
	for i in 4:
		s = View.visibility_step(s, true, false, 0.05, 0.15, 0.12)
	assert_almost_eq(float(s["alpha"]), 1.0, 0.0001)
	s = View.visibility_step(s, false, false, 0.05, 0.15, 0.12)
	assert_true(bool(s["shown"]), "do 0,12 s zůstává")
	assert_almost_eq(float(s["alpha"]), 1.0, 0.0001)
	s = View.visibility_step(s, false, false, 0.05, 0.15, 0.12)
	assert_true(bool(s["shown"]), "0,10 s")
	s = View.visibility_step(s, false, false, 0.05, 0.15, 0.12)
	assert_true(not bool(s["shown"]), "0,15 s: zmizí")
	assert_true(float(s["alpha"]) < 1.0, "mizí plynule")
	# Blikání: krátký výpadek nezhasne.
	var b := View.visibility_step({"shown": true, "hidden_t": 0.0, "alpha": 1.0}, false, false, 0.05, 0.15, 0.12)
	b = View.visibility_step(b, true, false, 0.05, 0.15, 0.12)
	assert_almost_eq(float(b["hidden_t"]), 0.0, 0.0001, "návrat nuluje")
	# Výjimka (útok, rvačka) drží postavu.
	var f := {"shown": true, "hidden_t": 0.0, "alpha": 1.0}
	for i in 10:
		f = View.visibility_step(f, false, true, 0.05, 0.15, 0.12)
	assert_true(bool(f["shown"]))
	# Fade 0 = okamžitě.
	var z := View.visibility_step(View.visibility_initial(), true, false, 0.016, 0.0, 0.0)
	assert_almost_eq(float(z["alpha"]), 1.0, 0.0001)


func test_hear_range_by_state() -> void:
	var p := View.hear_params(10.0, 14.0, 26.0, 32.0, 1.5)
	assert_almost_eq(View.hear_range(Brain.State.WANDER, p), 10.0)
	assert_almost_eq(View.hear_range(Brain.State.INVESTIGATE, p), 14.0)
	assert_almost_eq(View.hear_range(Brain.State.SEARCH, p), 14.0)
	assert_almost_eq(View.hear_range(Brain.State.CHASE, p), 26.0)
	assert_true(View.step_priority(Brain.State.CHASE) < View.step_priority(Brain.State.INVESTIGATE))
	assert_true(View.step_priority(Brain.State.INVESTIGATE) < View.step_priority(Brain.State.WANDER))


func test_hearing_wall_and_chase_guarantee() -> void:
	# Bez zdi: dosah 26.
	assert_eq(View.hearing(25.0, 26.0, false, 0.6), View.Hearing.CLEAR)
	assert_eq(View.hearing(27.0, 26.0, false, 0.6), View.Hearing.NONE)
	# Za zdí: dosah 15,6, ztlumené.
	assert_eq(View.hearing(15.0, 26.0, true, 0.6), View.Hearing.MUFFLED)
	assert_eq(View.hearing(16.0, 26.0, true, 0.6), View.Hearing.NONE)
	# CHASE: do poloviny dosahu slyšet vždy, i s přísnější zdí.
	assert_eq(View.hearing(12.0, 26.0, true, 0.2, 13.0), View.Hearing.MUFFLED, "zeď ztlumí, neztiší")
	assert_eq(View.hearing(14.0, 26.0, true, 0.2, 13.0), View.Hearing.NONE)
	assert_true(View.audible(12.9, 26.0, true, 0.2, 13.0))


func test_burst_allowed_rules() -> void:
	assert_true(not View.burst_allowed(false, true, 5.0, 1.5), "bez dokončeného ohlášení nezačne")
	assert_true(not View.burst_allowed(true, false, 5.0, 1.5), "bez slyšitelnosti nezačne")
	assert_true(not View.burst_allowed(true, true, 1.4, 1.5), "v 1,4 m nezačne")
	assert_true(View.burst_allowed(true, true, 1.6, 1.5), "v 1,6 m po ohlášení začne")


## Pravidlo 25: zombie kdekoli kolem hráče (mřížka 1,6–12 m a 0–360°) je při startu výpadu slyšitelná.
func test_burst_start_is_always_audible_on_grid() -> void:
	var p := View.hear_params(10.0, 14.0, 26.0, 32.0, 1.5)
	var tries := 0
	var heard := 0
	var d := 1.6
	while d <= 12.0:
		for a in range(0, 360, 15):
			var zombie := _at(deg_to_rad(float(a)), d)
			var dist := Vector2(zombie.x, zombie.z).length()
			tries += 1
			# I za akustickou zdí: výpad se ohlásí řevem do 32 m, zeď ho jen ztlumí.
			var audible := View.audible(dist, float(p["burst"]), true, 0.6)
			if View.burst_allowed(true, audible, dist, 1.5):
				heard += 1
		d += 0.4
	assert_true(tries > 500)
	assert_eq(heard, tries, "výpad vždy slyšitelný a povolený")


func _burst_tune() -> Dictionary:
	return Brain.burst_tune(0.4, 2.5, 7.0, 14.0, 1.5)


## Pravidlo 26: blíž než `min_distance` výpad ani ohlášení nezačne (zombie přejde do běžného chycení).
func test_burst_step_not_started_closer_than_min_distance() -> void:
	var t := _burst_tune()
	var b := Brain.burst_initial()
	assert_eq(int(Brain.burst_step(b, true, true, 1.4, 0.05, t)["phase"]), Brain.Burst.READY, "1,4 m")
	assert_eq(int(Brain.burst_step(b, true, true, 1.6, 0.05, t)["phase"]), Brain.Burst.TELEGRAPH, "1,6 m")


## Pravidlo 25: bez slyšitelného ohlášení výpad nezačne, ohlášení se přehraje znovu a výpad se odloží.
func test_burst_step_waits_for_audible_telegraph() -> void:
	var t := _burst_tune()
	var b := {"phase": Brain.Burst.TELEGRAPH, "t": 0.38, "d0": 5.0}
	var silent := Brain.burst_step(b, true, true, 5.0, 0.05, t, false)
	assert_eq(int(silent["phase"]), Brain.Burst.TELEGRAPH, "neslyšitelné ohlášení")
	assert_true(bool(silent.get("replay", false)), "ohlášení se přehraje znovu")
	assert_almost_eq(float(silent["t"]), 0.0, 0.0001, "výpad se odloží o jeho délku")
	var heard := Brain.burst_step(b, true, true, 5.0, 0.05, t, true)
	assert_eq(int(heard["phase"]), Brain.Burst.BURST)
	# Rozběhnutý běžný krok `replay` nenese.
	var running := Brain.burst_step({"phase": Brain.Burst.TELEGRAPH, "t": 0.1, "d0": 5.0}, true, true, 5.0, 0.05, t)
	assert_true(not running.has("replay"))


## Pravidla 25 a 26 na mřížce: `burst_step` zahájí výpad přesně tehdy, kdy to řekne `ViewLogic.burst_allowed`
## a zombie kdekoli kolem hráče (1,6–12 m, 0–360°, i za zády) je při startu výpadu slyšitelná.
func test_burst_step_grid_distances_and_angles() -> void:
	var t := _burst_tune()
	var hp := View.hear_params(10.0, 14.0, 26.0, 32.0, 1.5)
	var tries := 0
	var started := 0
	var d := 1.6
	while d <= 12.0:
		for a in range(0, 360, 15):
			var zombie := _at(deg_to_rad(float(a)), d)
			var dist := Vector2(zombie.x, zombie.z).length()
			var audible := View.audible(dist, float(hp["burst"]), a % 2 == 0, 0.6)
			var b := Brain.burst_step(Brain.burst_initial(), true, true, dist, 0.01, t, audible)
			assert_eq(int(b["phase"]), Brain.Burst.TELEGRAPH, "ohlášení začne (%s m, %s°)" % [dist, a])
			var done := Brain.burst_step(b, true, true, dist, 0.5, t, audible)
			var allowed := View.burst_allowed(true, audible, dist, 1.5)
			tries += 1
			if int(done["phase"]) == Brain.Burst.BURST:
				started += 1
			assert_eq(int(done["phase"]) == Brain.Burst.BURST, allowed, "shoda s burst_allowed")
		d += 0.4
	assert_eq(started, tries, "každý výpad na mřížce je slyšitelný")


func test_sector_points_cover_the_cone() -> void:
	var pts := View.sector_points(Vector3.ZERO, 0.0, 55.0, 20.0, 4)
	assert_eq(pts.size(), 6, "střed + 5 bodů oblouku")
	assert_vec_almost_eq(pts[0], Vector3.ZERO)
	# Prostřední bod oblouku leží přímo před hráčem (−Z).
	assert_vec_almost_eq(pts[3], Vector3(0.0, 0.0, -20.0), 0.0001)
	# Krajní body svírají s osou 55°.
	assert_almost_eq(absf(rad_to_deg(Vector2(0.0, -1.0).angle_to(Vector2(pts[1].x, pts[1].z)))), 55.0, 0.01)


func test_voice_to_steal_free_slot_and_priorities() -> void:
	var active: Array = [{"priority": 5, "distance": 10.0}, {"priority": 2, "distance": 4.0}]
	assert_eq(View.voice_to_steal(active, 5, 3.0, 3), View.VOICE_FREE, "volné místo")
	assert_eq(View.voice_to_steal(active, 5, 3.0, 2), 0, "stejná priorita 5 a bližší než 10 m krade")
	active = [{"priority": 5, "distance": 2.0}, {"priority": 2, "distance": 4.0}]
	assert_eq(View.voice_to_steal(active, 5, 3.0, 2), View.VOICE_DROP, "horší než všichni: zahodit")
	assert_eq(View.voice_to_steal(active, 3, 9.0, 2), 0, "lepší priorita vezme nejhorší hlas")
	assert_eq(View.voice_to_steal(active, 1, 50.0, 2), 0, "priorita 1 se vždy prosadí")


func test_voice_priority_one_is_never_stolen() -> void:
	var active: Array = [{"priority": 1, "distance": 30.0}, {"priority": 1, "distance": 2.0}]
	assert_eq(View.voice_to_steal(active, 1, 1.0, 2), View.VOICE_EXTRA, "samé jedničky: hlas navíc, ne krádež")
	assert_eq(View.voice_to_steal(active, 2, 1.0, 2), View.VOICE_DROP)


## Vztahy mezi laditelnými hodnotami ze specifikace (část 4) platí pro výchozí hodnoty.
func test_default_tunables_keep_documented_relations() -> void:
	var player: Node = load("res://scenes/player/player.gd").new()
	assert_true(float(player.tune_view_half_angle) < float(player.tune_view_peripheral_angle))
	assert_true(float(player.tune_view_peripheral_range) <= float(player.tune_view_range))
	assert_true(float(player.tune_look_free_angle) <= 180.0)
	assert_true(float(player.tune_look_back_factor) >= 0.4 and float(player.tune_look_back_factor) <= 1.0)
	player.free()
	var scape: Node = load("res://scenes/player/sound_scape.gd").new()
	assert_true(float(scape.tune_hear_range_chase) * 0.5 >= 8.0, "zaručený sluch u CHASE aspoň 8 m")
	scape.free()
	var zombie: Node = load("res://scenes/zombie/zombie.gd").new()
	assert_true(float(zombie.tune_burst_min_distance) >= 0.8)
	assert_true(float(zombie.tune_burst_telegraph) >= 0.3)
	zombie.free()
