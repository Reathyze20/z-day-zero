extends "res://tests/test_case.gd"
## Rvačka při chycení (docs/design/rvacka_pri_chyceni.md): čistá logika `GrappleLogic`.

const Grapple := preload("res://scripts/player/grapple_logic.gd")


## Pravidlo 8: z plného sevření s výdrží ≥ 35 trvá vytržení 0,6 s, s nulovou 1,6 s, mezi lineárně.
func test_breakout_duration_follows_stamina_at_press() -> void:
	var p := Grapple.params()
	assert_almost_eq(Grapple.breakout_duration(1.0, 100.0, p), 0.6)
	assert_almost_eq(Grapple.breakout_duration(1.0, 35.0, p), 0.6)
	assert_almost_eq(Grapple.breakout_duration(1.0, 0.0, p), 1.6)
	assert_almost_eq(Grapple.breakout_duration(1.0, 17.5, p), 1.1, 0.0001, "tabulka: výdrž 17 → ~1,1 s")
	# Zbylé sevření po ráně: menší díl a levnější práh výdrže (pravidlo 15).
	assert_almost_eq(Grapple.breakout_duration(0.65, 23.0, p), 0.65 * 0.6, 0.0001, "1 rána + RMB s výdrží ≥ 23")
	assert_almost_eq(Grapple.breakout_duration(0.0, 0.0, p), 0.0)


## Pravidlo 12: rána sníží sevření o (35 + 35 × ostrost) %. Nůž (0,9) vyprostí 2 ranami, každý
## jiný předmět ze sekce 4 obrany 3 ranami (ostrosti z `game/data/items/*.tres`).
func test_hit_grip_loss_knife_two_hits_others_three() -> void:
	var p := Grapple.params()
	assert_almost_eq(Grapple.hit_grip_loss(0.0, p), 0.35)
	assert_almost_eq(Grapple.hit_grip_loss(0.9, p), 0.665)
	assert_eq(Grapple.hits_to_free(0.9, p), 2, "nůž")
	for s: float in [0.3, 0.15, 0.1, 0.05, 0.0]:
		assert_eq(Grapple.hits_to_free(s, p), 3, "ostrost %s" % s)


## Krok `step` po `dt` s až do konce rvačky nebo `limit` s. Vrací poslední stav a součty událostí
## kroků: `spent` (výdrž), `landed` (dopadlé rány), `noises` (hluky), `t` (čas konce).
func _run(s: Dictionary, p: Dictionary, limit: float, hold_hit: bool = false, sharpness: float = 0.0,
		dt: float = 1.0 / 60.0) -> Dictionary:
	var spent := 0.0
	var landed := 0
	var noises := 0
	var t := 0.0
	while t < limit and int(s["result"]) == Grapple.Result.RUNNING:
		s = Grapple.step(s, dt, hold_hit, sharpness, p)
		t += dt
		spent += float(s["spent"])
		landed += int(s["landed"])
		noises += int(s["noise"])
	return {"s": s, "spent": spent, "landed": landed, "noises": noises, "t": t}


## Pravidlo 3: bez akce zombie po `tune_bite_time` kousne, sevření zůstane plné.
func test_without_action_zombie_bites_after_bite_time() -> void:
	var p := Grapple.params()
	var r := _run(Grapple.start(p), p, 3.0)
	assert_eq(int(r["s"]["result"]), Grapple.Result.BITTEN)
	assert_almost_eq(float(r["t"]), 1.4, 0.02)
	assert_almost_eq(float(r["s"]["grip"]), 1.0)
	assert_almost_eq(float(r["spent"]), 0.0)


## Pravidla 8 a 9: RMB s plnou výdrží v 0,4 s vyprostí za 0,6 s (konec v 1,0 s) a stojí 35 výdrže
## úměrně sevření. S nulovou výdrží (1,6 s) kousnutí nestihne (pravidlo 10).
func test_breakout_frees_in_time_and_costs_stamina() -> void:
	var p := Grapple.params()
	var r := _run(Grapple.start(p), p, 0.4)
	var s: Dictionary = Grapple.press_breakout(r["s"], 100.0, p)
	r = _run(s, p, 3.0)
	assert_eq(int(r["s"]["result"]), Grapple.Result.FREED)
	assert_almost_eq(float(r["t"]), 0.6, 0.02)
	assert_almost_eq(float(r["spent"]), 35.0, 0.01)
	assert_eq(String(Grapple.method_name(r["s"])), "rmb")
	r = _run(Grapple.start(p), p, 0.0)
	r = _run(Grapple.press_breakout(r["s"], 0.0, p), p, 3.0)
	assert_eq(int(r["s"]["result"]), Grapple.Result.BITTEN, "vyběhaný nestihne")
	assert_true(float(r["s"]["grip"]) > 0.05, "sevření zbylo %s" % r["s"]["grip"])


## Pravidlo 7: druhé RMB se ignoruje (čas se nepřepočítá) a LMB během vytrhávání nic neudělá.
func test_breakout_is_commitment() -> void:
	var p := Grapple.params()
	var s := Grapple.press_breakout(Grapple.start(p), 0.0, p)
	var duration := float(s["break_rate"])
	s = Grapple.press_breakout(s, 100.0, p)
	assert_almost_eq(float(s["break_rate"]), duration, 0.0001, "druhé RMB ignorováno")
	assert_eq(Grapple.can_hit(s, true), false)
	s = Grapple.press_hit(s, p)
	assert_almost_eq(float(s["hit_left"]), -1.0, 0.0001, "rána se nenaplánovala")


## Pravidla 11 a 12: držený LMB s nožem vyprostí 2 ranami za 0,6 s od stisku, páčidlem 3 ranami
## za 0,9 s; každá rána stojí 5 výdrže.
func test_held_hit_frees_knife_two_crowbar_three() -> void:
	var p := Grapple.params()
	var r := _run(Grapple.start(p), p, 0.4)
	r = _run(Grapple.press_hit(r["s"], p), p, 3.0, true, 0.9)
	assert_eq(int(r["s"]["result"]), Grapple.Result.FREED, "nůž")
	assert_eq(int(r["landed"]), 2)
	assert_almost_eq(float(r["t"]), 0.6, 0.02)
	assert_almost_eq(float(r["spent"]), 10.0, 0.001)
	assert_eq(String(Grapple.method_name(r["s"])), "lmb")
	r = _run(Grapple.start(p), p, 0.4)
	r = _run(Grapple.press_hit(r["s"], p), p, 3.0, true, 0.3)
	assert_eq(int(r["s"]["result"]), Grapple.Result.FREED, "páčidlo, reakce 0,4 s")
	assert_eq(int(r["landed"]), 3)
	assert_almost_eq(float(r["t"]), 0.9, 0.02)
	# Reakce 0,7 s: 0,7 + 0,9 > 1,4, zombie kousne (cíl G1b).
	r = _run(Grapple.start(p), p, 0.7)
	r = _run(Grapple.press_hit(r["s"], p), p, 3.0, true, 0.3)
	assert_eq(int(r["s"]["result"]), Grapple.Result.BITTEN, "páčidlo, reakce 0,7 s")


## Pravidlo 11: bez držení jeden stisk = jedna rána; stisk během čekání na dopad přidá právě jednu
## další (rychlejší klikání nezrychlí).
func test_click_hits_once_and_queues_one() -> void:
	var p := Grapple.params()
	var r := _run(Grapple.press_hit(Grapple.start(p), p), p, 1.0)
	assert_eq(int(r["landed"]), 1, "jeden stisk, jedna rána")
	var s := Grapple.press_hit(Grapple.start(p), p)
	s = Grapple.press_hit(s, p)
	s = Grapple.press_hit(s, p)
	r = _run(s, p, 1.0)
	assert_eq(int(r["landed"]), 2, "tři rychlé stisky = dvě rány")


## Pravidlo 15: rána tupým (35 %) a pak RMB s výdrží ≥ 23 vyprostí za 0,3 + 0,39 s; po RMB už rány
## nejdou. Metoda je "combo".
func test_hit_then_breakout_combo() -> void:
	var p := Grapple.params()
	var r := _run(Grapple.press_hit(Grapple.start(p), p), p, 0.31)
	assert_almost_eq(float(r["s"]["grip"]), 0.65, 0.001)
	r = _run(Grapple.press_breakout(r["s"], 23.0, p), p, 3.0)
	assert_eq(int(r["s"]["result"]), Grapple.Result.FREED)
	assert_almost_eq(float(r["t"]), 0.39, 0.02)
	assert_almost_eq(float(r["spent"]), 0.65 * 35.0, 0.01)
	assert_eq(String(Grapple.method_name(r["s"])), "combo")


## Pravidlo 7: RMB zruší ránu, která ještě nedopadla (závazek).
func test_breakout_cancels_pending_hit() -> void:
	var p := Grapple.params()
	var s := Grapple.press_breakout(Grapple.press_hit(Grapple.start(p), p), 100.0, p)
	var r := _run(s, p, 3.0, true, 0.9)
	assert_eq(int(r["landed"]), 0)
	assert_eq(int(r["s"]["result"]), Grapple.Result.FREED)


## Pravidlo 19: když sevření i odpočet skončí ve stejném kroku, vyhrává hráč.
func test_tie_goes_to_player() -> void:
	var p := Grapple.params()
	var s := Grapple.start(p)
	s["grip"] = 0.1
	s["bite_left"] = 0.01
	s = Grapple.press_breakout(s, 100.0, p)
	s = Grapple.step(s, 0.1, false, 0.0, p)
	assert_eq(int(s["result"]), Grapple.Result.FREED)


## Pravidlo 16: hluk hned při začátku a pak každých `grab_noise_interval` do konce rvačky.
func test_noise_at_start_and_every_interval() -> void:
	var p := Grapple.params()
	var r := _run(Grapple.start(p), p, 3.0)
	assert_eq(int(r["noises"]), 3, "0,0 / 0,5 / 1,0 s, kousnutí v 1,4 s")


## Pravidla 9 a 14: výdrž rvačky se ubírá po kouscích a nikdy neklesne pod 0. Na nule je hráč
## vyčerpaný jako po sprintu; obnova začne až po prodlevě.
func test_drain_stamina_stops_at_zero() -> void:
	var st := {"value": 30.0, "delay": 0.0, "exhausted": false}
	st = Grapple.drain_stamina(st, 10.0, 0.5)
	assert_almost_eq(float(st["value"]), 20.0)
	assert_almost_eq(float(st["delay"]), 0.5)
	assert_eq(bool(st["exhausted"]), false)
	st = Grapple.drain_stamina(st, 25.0, 0.5)
	assert_almost_eq(float(st["value"]), 0.0)
	assert_eq(bool(st["exhausted"]), true)
	var same := Grapple.drain_stamina({"value": 5.0, "delay": 0.2, "exhausted": false}, 0.0, 0.5)
	assert_almost_eq(float(same["delay"]), 0.2, 0.0001, "nulový výdaj nic nemění")
