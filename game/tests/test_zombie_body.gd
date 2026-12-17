extends "res://tests/test_case.gd"
## Tělo zombie (telo_a_utek.md, pravidlo 86): souběžný automat `Body.State` vedle mozku. Testy drží
## chování z doby před refaktorem (hit-stop, vstávání, zapotácení, sražení, přelézání).

const Body := preload("res://scripts/zombie/zombie_body.gd")


## Stav těla z časovačů má stejné pořadí jako dřívější větvení pohybu zombie: vstávání po proměně
## přebije vše, přelézání přebije ležení (pád z plotu začne až po přelezení), ležení zapotácení.
func test_state_follows_old_branch_priority() -> void:
	var t := Body.initial_timers()
	assert_eq(Body.state_of(t), Body.State.FREE)
	t["stagger"] = 0.3
	assert_eq(Body.state_of(t), Body.State.STAGGERED)
	t["down_t"] = 0.0
	assert_eq(Body.state_of(t), Body.State.DOWN)
	t["climbing"] = true
	assert_eq(Body.state_of(t), Body.State.CLIMBING)
	t["rise"] = 1.0
	assert_eq(Body.state_of(t), Body.State.RISING)
	t = Body.initial_timers()
	t["immunity"] = 0.4
	t["freeze"] = 0.05
	t["down_immunity"] = 1.0
	assert_eq(Body.state_of(t), Body.State.FREE, "hit-stop a odolnosti nejsou stav těla")


## Vstupy krokování s výchozími `tune_*` zombie (zapotácení, sražení).
func _inputs() -> Dictionary:
	return {"stagger_immunity": 0.4, "fall_time": 0.3, "down_time": 1.5, "get_up_time": 0.5,
		"down_immunity": 1.0}


## Hit-stop (pravidlo 63): dokud trvá, ostatní časovače těla stojí; krok, ve kterém dojde, už nic
## dalšího neodečte (zombie v něm stojí celá).
func test_freeze_holds_every_other_timer() -> void:
	var t := Body.initial_timers()
	t["freeze"] = 0.05
	t["stagger"] = 0.3
	t["down_immunity"] = 0.5
	var r := Body.body_step(Body.State.STAGGERED, t, _inputs(), 0.04)
	assert_true(r["frozen"])
	assert_almost_eq(float(r["timers"]["freeze"]), 0.01, 0.0001)
	assert_almost_eq(float(r["timers"]["stagger"]), 0.3, 0.0001, "zapotácení stojí")
	assert_almost_eq(float(r["timers"]["down_immunity"]), 0.5, 0.0001, "odolnost stojí")
	r = Body.body_step(Body.State.STAGGERED, r["timers"], _inputs(), 0.04)
	assert_true(r["frozen"], "doběhnutí hit-stopu je ještě zmrazený krok")
	assert_eq(float(r["timers"]["freeze"]), 0.0)
	assert_almost_eq(float(r["timers"]["stagger"]), 0.3, 0.0001)
	assert_eq(int(r["state"]), Body.State.STAGGERED)
	assert_true(not t.is_empty() and float(t["freeze"]) == 0.05, "vstupní slovník se nemění")


## Vstávání po proměně (0.0.3c): odpočítává se samo, ostatní časovače stojí; krok, ve kterém
## dojde, hlásí `rose` (zombie dovstala, `risen`) a pořád je to krok vstávání (mozek ho vynechá).
func test_rise_counts_down_alone_and_reports_end() -> void:
	var t := Body.initial_timers()
	t["rise"] = 0.1
	t["rise_total"] = 2.0
	t["down_immunity"] = 0.5
	var r := Body.body_step(Body.State.RISING, t, _inputs(), 0.06)
	assert_true(r["rising"] and not r["rose"] and not r["frozen"])
	assert_almost_eq(float(r["timers"]["rise"]), 0.04, 0.0001)
	assert_almost_eq(float(r["timers"]["down_immunity"]), 0.5, 0.0001, "odolnost stojí")
	assert_eq(int(r["state"]), Body.State.RISING)
	r = Body.body_step(Body.State.RISING, r["timers"], _inputs(), 0.06)
	assert_true(r["rising"] and r["rose"])
	assert_eq(float(r["timers"]["rise"]), 0.0)
	assert_eq(int(r["state"]), Body.State.FREE)
	assert_true(r["changed"])
	t["freeze"] = 0.05
	r = Body.body_step(Body.State.RISING, t, _inputs(), 0.06)
	assert_true(r["frozen"] and not r["rising"], "hit-stop má přednost i před vstáváním")
	assert_almost_eq(float(r["timers"]["rise"]), 0.1, 0.0001)


## Zapotácení (obrana, pravidla 19 a 75): po konci hlásí `stagger_ended` a začne odolnost
## `stagger_immunity`, která pak dobíhá. STAGGERED → FREE.
func test_stagger_ends_into_immunity() -> void:
	var t := Body.initial_timers()
	t["stagger"] = 0.1
	var r := Body.body_step(Body.State.STAGGERED, t, _inputs(), 0.06)
	assert_true(not r["stagger_ended"])
	assert_almost_eq(float(r["timers"]["stagger"]), 0.04, 0.0001)
	assert_eq(int(r["state"]), Body.State.STAGGERED)
	assert_true(not r["changed"])
	r = Body.body_step(Body.State.STAGGERED, r["timers"], _inputs(), 0.06)
	assert_true(r["stagger_ended"] and r["changed"])
	assert_eq(int(r["state"]), Body.State.FREE)
	assert_almost_eq(float(r["timers"]["immunity"]), 0.4, 0.0001, "odolnost začne celá")
	r = Body.body_step(Body.State.FREE, r["timers"], _inputs(), 0.1)
	assert_almost_eq(float(r["timers"]["immunity"]), 0.3, 0.0001, "pak dobíhá")
	assert_true(not r["stagger_ended"])


## Sražení (kolo 2B, pravidla 58 a 60): pád + ležení + vstání, pak `got_up` a odolnost proti dalšímu
## sražení `down_immunity`, která dobíhá i mimo ležení. Pád z plotu leží vlastní dobu (`down_lie`).
func test_down_counts_fall_lie_rise_then_immunity() -> void:
	var t := Body.knock_down(Body.initial_timers(), -1.0)
	assert_eq(Body.state_of(t), Body.State.DOWN)
	var r := Body.body_step(Body.State.DOWN, t, _inputs(), 2.2)
	assert_true(not r["got_up"], "0,3 + 1,5 + 0,5 s ještě nevypršelo")
	assert_almost_eq(float(r["timers"]["down_t"]), 2.2, 0.0001)
	r = Body.body_step(Body.State.DOWN, r["timers"], _inputs(), 0.2)
	assert_true(r["got_up"] and r["changed"])
	assert_eq(int(r["state"]), Body.State.FREE)
	assert_eq(float(r["timers"]["down_t"]), -1.0)
	assert_almost_eq(float(r["timers"]["down_immunity"]), 1.0, 0.0001)
	r = Body.body_step(Body.State.FREE, r["timers"], _inputs(), 0.25)
	assert_almost_eq(float(r["timers"]["down_immunity"]), 0.75, 0.0001, "odolnost dobíhá")
	var fence := Body.knock_down(Body.initial_timers(), 1.0)
	r = Body.body_step(Body.State.DOWN, fence, _inputs(), 1.7)
	assert_true(not r["got_up"])
	r = Body.body_step(Body.State.DOWN, r["timers"], _inputs(), 0.15)
	assert_true(r["got_up"], "pád z plotu: 0,3 + 1,0 + 0,5 s")


## Sražení ukončí zapotácení (pravidlo 100 obrany) a nový pád začíná od nuly.
func test_knock_down_clears_stagger() -> void:
	var t := Body.initial_timers()
	t["stagger"] = 0.3
	t["immunity"] = 0.2
	var down := Body.knock_down(t, -1.0)
	assert_eq(float(down["stagger"]), 0.0)
	assert_eq(float(down["down_t"]), 0.0)
	assert_eq(float(down["down_lie"]), -1.0)
	assert_almost_eq(float(down["immunity"]), 0.2, 0.0001, "odolnost zapotácení se nemění")
	assert_eq(float(t["stagger"]), 0.3, "vstup se nemění")
