extends "res://tests/test_case.gd"
## Tělo zombie (telo_a_utek.md, pravidlo 86): souběžný automat `Body.State` vedle mozku. Testy drží
## chování z doby před refaktorem (hit-stop, vstávání, zapotácení, sražení, přelézání).

const Body := preload("res://scripts/zombie/zombie_body.gd")
const Melee := preload("res://scripts/player/melee_logic.gd")
const Brain := preload("res://scripts/zombie/zombie_brain.gd")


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


## Pravidlo 101: zásah, který zombii nesrazí, ji rozhodí aspoň na podlahu; silnější rána nechá
## svou délku, ležící, vstávající a sražená se nepotácí a odolnost (`apply_stagger`) platí dál.
func test_hit_stagger_has_a_floor() -> void:
	assert_almost_eq(Body.hit_stagger(0.09, 0.25, false), 0.25, 0.0001, "lehký zásah 0,09 s → 0,25 s")
	assert_almost_eq(Body.hit_stagger(0.0, 0.25, false), 0.25, 0.0001, "i rána bez zapotácení")
	assert_almost_eq(Body.hit_stagger(1.2, 0.25, false), 1.2, 0.0001, "silná rána beze změny")
	assert_eq(Body.hit_stagger(0.09, 0.25, true), 0.0, "ležící / sražená se nepotácí")
	var r := Melee.resolve_hit(100.0, 0.0, 0.4, 10.0, Body.hit_stagger(0.09, 0.25, false))
	assert_true(not r["staggered"], "během odolnosti podlaha nezapotácí")


## Pravidlo 101: trup ucukne od rány. Směr náklonu `Visual` (x = záklon, y = úklon doleva) z vodorovného
## směru rány `hit.dir` (od útočníka k zombii) u zombie natočené na `yaw` (0 = do −Z).
func test_recoil_dir_leans_away_from_the_blow() -> void:
	assert_vec_almost_eq(_v3(Body.recoil_dir(Vector3(0.0, 0.0, 1.0), 0.0)), Vector3(1.0, 0.0, 0.0), 0.0001, "zepředu = záklon")
	assert_vec_almost_eq(_v3(Body.recoil_dir(Vector3(0.0, 0.0, -2.0), 0.0)), Vector3(-1.0, 0.0, 0.0), 0.0001, "zezadu = předklon")
	assert_vec_almost_eq(_v3(Body.recoil_dir(Vector3(1.0, 0.3, 0.0), 0.0)), Vector3(0.0, -1.0, 0.0), 0.0001,
		"rána zleva tlačí doprava = úklon doprava")
	assert_vec_almost_eq(_v3(Body.recoil_dir(Vector3(1.0, 0.0, 0.0), PI / 2.0)), Vector3(1.0, 0.0, 0.0), 0.0001,
		"zombie natočená do −X dostane ránu zepředu")
	assert_vec_almost_eq(_v3(Body.recoil_dir(Vector3.ZERO, 0.0)), Vector3(1.0, 0.0, 0.0), 0.0001, "bez směru záklon")



## Náklon `Visual` z pózy a cuku (pravidla 74, 76, 101): větší z kladného náklonu pózy (zapotácení)
## a cuku jde ve směru `recoil`; záporná póza (výpad) zůstává předklonem. Rána zepředu = jako dřív.
func test_recoil_tilt_turns_stagger_and_flinch_away_from_the_blow() -> void:
	var front := Vector2(1.0, 0.0)
	var left := Vector2(0.0, -1.0)
	assert_vec_almost_eq(_v3(Body.recoil_tilt(0.35, 0.2, front)), Vector3(0.35, 0.0, 0.0), 0.0001, "zepředu jako dřív")
	assert_vec_almost_eq(_v3(Body.recoil_tilt(0.35, 0.5, left)), Vector3(0.0, -0.5, 0.0), 0.0001, "větší cuk do strany")
	assert_vec_almost_eq(_v3(Body.recoil_tilt(-0.3, 0.0, left)), Vector3(-0.3, 0.0, 0.0), 0.0001, "výpad bez cuku")
	assert_vec_almost_eq(_v3(Body.recoil_tilt(-0.3, 0.1, left)), Vector3(0.0, -0.1, 0.0), 0.0001, "cuk během výpadu")
	assert_vec_almost_eq(_v3(Body.recoil_tilt(0.0, 0.0, left)), Vector3.ZERO, 0.0001)



## Pravidlo 96: každý přechod mozku má jeden tělesný projev. Zaražení u INVESTIGATE jen když neběží
## signál pozornosti (ten je projevem sám), zásah má vlastní cuk, skript a reset nic.
func test_transition_cue_gives_each_transition_one_gesture() -> void:
	var S := Brain.State
	var R := Brain.Reason
	assert_eq(Body.transition_cue(S.WANDER, S.INVESTIGATE, R.HEARD_NOISE, false), Body.Cue.STARTLE)
	assert_eq(Body.transition_cue(S.WANDER, S.INVESTIGATE, R.HEARD_NOISE, true), Body.Cue.NONE, "signál 3F")
	assert_eq(Body.transition_cue(S.INVESTIGATE, S.CHASE, R.SAW, false), Body.Cue.CROUCH)
	assert_eq(Body.transition_cue(S.FEEDING, S.CHASE, R.DISTURBED, false), Body.Cue.CROUCH)
	assert_eq(Body.transition_cue(S.CHASE, S.SEARCH, R.LOST, false), Body.Cue.LOOK)
	assert_eq(Body.transition_cue(S.SEARCH, S.WANDER, R.SEARCH_EXPIRED, false), Body.Cue.LOOK)
	assert_eq(Body.transition_cue(S.ATTACK, S.CHASE, R.RELEASED, false), Body.Cue.SWAY)
	assert_eq(Body.transition_cue(S.CHASE, S.ATTACK, R.GRAB, false), Body.Cue.NONE, "výpad a chycení mají pózu")
	assert_eq(Body.transition_cue(S.WANDER, S.FEEDING, R.SCRIPT, false), Body.Cue.NONE)
	assert_eq(Body.transition_cue(S.WANDER, S.CHASE, R.HIT, false), Body.Cue.NONE, "zásah má cuk")
	assert_eq(Body.transition_cue(S.CHASE, S.WANDER, R.RESET, false), Body.Cue.NONE)
	assert_eq(Body.transition_cue(S.CHASE, S.CHASE, R.SAW, false), Body.Cue.NONE)



## Póza projevu (x = záklon, y = úklon doleva, z = hlava, rad): v čase 0 a po `cue_time` klid,
## zaražení se zakloní, přikrčení předkloní, ohlédnutí točí hlavou, zakolísání kývá do stran.
func test_cue_pose_starts_and_ends_at_rest() -> void:
	for cue: int in [Body.Cue.STARTLE, Body.Cue.CROUCH, Body.Cue.LOOK, Body.Cue.SWAY]:
		var time := Body.cue_time(cue)
		assert_true(time > 0.0 and time <= 0.6, "projev je krátký")
		assert_vec_almost_eq(Body.cue_pose(cue, 0.0), Vector3.ZERO, 0.0001, "začátek v klidu")
		assert_vec_almost_eq(Body.cue_pose(cue, time), Vector3.ZERO, 0.0001, "konec v klidu")
		assert_vec_almost_eq(Body.cue_pose(cue, time + 1.0), Vector3.ZERO, 0.0001, "po konci nic")
	assert_vec_almost_eq(Body.cue_pose(Body.Cue.NONE, 0.1), Vector3.ZERO, 0.0001)
	var half := 0.5
	assert_true(Body.cue_pose(Body.Cue.STARTLE, Body.cue_time(Body.Cue.STARTLE) * half).x > 0.05, "záklon")
	assert_true(Body.cue_pose(Body.Cue.CROUCH, Body.cue_time(Body.Cue.CROUCH) * half).x < -0.1, "předklon")
	var look := Body.cue_time(Body.Cue.LOOK)
	assert_true(Body.cue_pose(Body.Cue.LOOK, look * 0.25).z > 0.3 and Body.cue_pose(Body.Cue.LOOK, look * 0.75).z < -0.3,
		"hlava doleva a doprava")
	var sway := Body.cue_time(Body.Cue.SWAY)
	assert_true(Body.cue_pose(Body.Cue.SWAY, sway * 0.25).y > 0.05 and Body.cue_pose(Body.Cue.SWAY, sway * 0.75).y < -0.02,
		"kývne do stran")


func _v3(v: Vector2) -> Vector3:
	return Vector3(v.x, v.y, 0.0)
