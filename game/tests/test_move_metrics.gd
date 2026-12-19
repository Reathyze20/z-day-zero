extends "res://tests/test_case.gd"
## Měření pohybu hráče pro F2 `[auto]` a záznam pokusu (Tělo a útěk, pravidlo 89). Pohyb se simuluje
## stejnou logikou jako hráč (`PlayerMotion`, pravidlo 70), ať měření sedí s časy v `test_player_motion.gd`.

const Metrics := preload("res://scripts/player/move_metrics.gd")
const Motion := preload("res://scripts/player/player_motion.gd")

const DT: float = 1.0 / 60.0
const WALK: float = 3.5
const RUN: float = 4.5
const SPRINT: float = 6.5


## Simulace: `frames` snímků se vstupem `dir` (Vector2, nula = puštěno) a cílovou rychlostí `target`.
## Vrací [metriky, rychlost].
func _run(m: Dictionary, v: Vector2, dir: Vector2, target: float, frames: int) -> Array:
	var p := Motion.params(60.0, 20.0, 45.0, 70.0)
	for i in frames:
		var v3 := Motion.accel_step(Vector3(v.x, 0.0, v.y), Vector3(dir.x, 0.0, dir.y) * target, WALK, p, DT)
		v = Vector2(v3.x, v3.z)
		m = Metrics.step(m, v, dir, target, RUN, SPRINT, DT)
	return [m, v]


func test_time_from_rest_to_ninety_percent_of_run_and_sprint() -> void:
	var r := _run(Metrics.initial(), Vector2.ZERO, Vector2(1, 0), SPRINT, 30)
	var s := Metrics.summary(r[0])
	var run := float(s["t_run90"])
	var sprint := float(s["t_sprint90"])
	assert_true(run > 0.05 and run <= 0.15, "90 %% běhu za %s s" % run)
	assert_true(sprint > run and sprint <= 0.25, "90 %% sprintu za %s s" % sprint)



## Jen čistý rozjezd (log 2026-12-17): z klidu rovnou chůzí a Shift až potom se nepočítá, jinak by
## čas měřil hlavně okamžik stisku Shiftu. Rozjezd do běhu bez sprintu má jen čas běhu.
func test_only_clean_start_into_run_or_sprint_counts() -> void:
	var walk := _run(Metrics.initial(), Vector2.ZERO, Vector2(1, 0), WALK, 20)
	var late := _run(walk[0], walk[1], Vector2(1, 0), SPRINT, 40)
	var s := Metrics.summary(late[0])
	assert_eq(float(s["t_run90"]), -1.0, "Shift až po rozjezdu chůzí")
	assert_eq(float(s["t_sprint90"]), -1.0)
	var run := _run(Metrics.initial(), Vector2.ZERO, Vector2(1, 0), RUN, 30)
	var late_sprint := _run(run[0], run[1], Vector2(1, 0), SPRINT, 30)
	s = Metrics.summary(late_sprint[0])
	assert_true(float(s["t_run90"]) > 0.0, "čistý rozjezd do běhu")
	assert_eq(float(s["t_sprint90"]), -1.0, "sprint až po rozjezdu během")


func test_braking_distance_from_sprint_after_release() -> void:
	var r := _run(Metrics.initial(), Vector2.ZERO, Vector2(0, -1), SPRINT, 40)
	r = _run(r[0], r[1], Vector2.ZERO, SPRINT, 30)
	var d := float(Metrics.summary(r[0])["brake_sprint"])
	assert_true(d >= 0.3 and d <= 0.7, "brzdná dráha %s m" % d)
	# Puštění z běhu (pod sprintem) se nepočítá.
	var walk := _run(Metrics.initial(), Vector2.ZERO, Vector2(0, -1), RUN, 40)
	walk = _run(walk[0], walk[1], Vector2.ZERO, RUN, 30)
	assert_almost_eq(float(Metrics.summary(walk[0])["brake_sprint"]), -1.0, 0.0001)


func test_reverse_time_from_input_change_to_ninety_percent_in_new_direction() -> void:
	var r := _run(Metrics.initial(), Vector2.ZERO, Vector2(0, -1), SPRINT, 40)
	r = _run(r[0], r[1], Vector2(0, 1), SPRINT, 30)
	var t := float(Metrics.summary(r[0])["t_turn180"])
	assert_true(t > 0.1 and t <= 0.25, "obrat o 180° za %s s" % t)
	# Zatáčka o 90° se jako obrat nepočítá.
	var side := _run(Metrics.initial(), Vector2.ZERO, Vector2(0, -1), SPRINT, 40)
	side = _run(side[0], side[1], Vector2(1, 0), SPRINT, 30)
	assert_almost_eq(float(Metrics.summary(side[0])["t_turn180"]), -1.0, 0.0001)


func test_press_counts_by_outcome_and_action_and_auto_text() -> void:
	const Buf := preload("res://scripts/player/input_buffer.gd")
	var c := Metrics.press_counts()
	c = Metrics.count_press(c, Buf.Action.VAULT, Buf.Outcome.DEFERRED)
	c = Metrics.count_press(c, Buf.Action.VAULT, Buf.Outcome.BUFFERED)
	c = Metrics.count_press(c, Buf.Action.ATTACK, Buf.Outcome.DEFERRED)
	c = Metrics.count_press(c, Buf.Action.SPRINT, Buf.Outcome.DROPPED)
	assert_eq(int(c["deferred"]["vault"]), 1)
	assert_eq(int(c["deferred"]["attack"]), 1)
	assert_eq(int(c["buffered"]["vault"]), 1)
	assert_eq(int(c["dropped"]["sprint"]), 1)
	var s := {"t_run90": 0.123, "t_sprint90": -1.0, "brake_sprint": 0.47, "t_turn180": 0.23}
	assert_eq(Metrics.auto_text(s, c),
		", z klidu na 90 % běhu 0.12 s, sprintu - s, brzdná dráha 0.47 m, obrat 0.23 s"
		+ ", stisky odložené 2 (vault 1, attack 1), z bufferu 1 (vault 1), zahozené 1 (sprint 1)")
	assert_eq(Metrics.auto_text(s, Metrics.press_counts()).ends_with(
		", stisky odložené 0, z bufferu 0, zahozené 0"), true)
