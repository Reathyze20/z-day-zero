extends "res://tests/test_case.gd"
## Soused a proměna (0.0.3c, docs/design/promena_a_utek.md, sekce 7).

const Brain := preload("res://scripts/neighbour/neighbour_brain.gd")
const Melee := preload("res://scripts/player/melee_logic.gd")

const HEALTHY := Brain.State.HEALTHY
const BITTEN := Brain.State.BITTEN
const DOWN := Brain.State.DOWN
const CONVULSING := Brain.State.CONVULSING
const COLLAPSED := Brain.State.COLLAPSED
const TURNED := Brain.State.TURNED


static func _inputs(bitten: bool, left: float) -> Dictionary:
	return {"bitten": bitten, "state_time_left": left}


func test_next_state_walks_all_phases_in_order() -> void:
	assert_eq(Brain.next_state(HEALTHY, _inputs(false, 0.0))["state"], HEALTHY, "bez kousnutí zůstává zdravý")
	assert_eq(Brain.next_state(HEALTHY, _inputs(true, 0.0))["state"], BITTEN)
	assert_eq(Brain.next_state(BITTEN, _inputs(false, 0.5))["state"], BITTEN, "šok ještě běží")
	assert_eq(Brain.next_state(BITTEN, _inputs(false, 0.0))["state"], DOWN, "po šoku leží a kousač žere")
	assert_eq(Brain.next_state(DOWN, _inputs(false, 4.0))["state"], DOWN, "krmení ještě běží")
	assert_eq(Brain.next_state(DOWN, _inputs(false, 0.0))["state"], CONVULSING)
	assert_eq(Brain.next_state(CONVULSING, _inputs(false, 3.0))["state"], CONVULSING)
	assert_eq(Brain.next_state(CONVULSING, _inputs(false, -0.01))["state"], COLLAPSED)
	assert_eq(Brain.next_state(COLLAPSED, _inputs(false, 1.0))["state"], COLLAPSED)
	assert_eq(Brain.next_state(COLLAPSED, _inputs(false, 0.0))["state"], TURNED)
	assert_true(Brain.next_state(COLLAPSED, _inputs(false, 0.0))["changed"], "přechod je označený")


func test_next_state_never_skips_and_turned_is_final() -> void:
	# I s hluboce záporným časem jde automat jen o jeden stav za krok.
	assert_eq(Brain.next_state(BITTEN, _inputs(false, -50.0))["state"], DOWN)
	assert_eq(Brain.next_state(DOWN, _inputs(false, -50.0))["state"], CONVULSING)
	# Opakované kousnutí ve fázi proměny nic nemění.
	assert_eq(Brain.next_state(CONVULSING, _inputs(true, 2.0))["state"], CONVULSING)
	assert_eq(Brain.next_state(TURNED, _inputs(true, -1.0))["state"], TURNED)
	assert_true(not Brain.next_state(TURNED, _inputs(true, -1.0))["changed"])


func test_should_trigger_bite() -> void:
	# Argumenty: vzdálenost, zeď, soused v záběru kamery, uplynulo, poloměr, pojistka.
	assert_true(Brain.should_trigger_bite(10.0, false, true, 0.0, 15.0, 60.0), "uvnitř bez zdi v záběru")
	assert_true(Brain.should_trigger_bite(15.0, false, true, 0.0, 15.0, 60.0), "hranice včetně")
	assert_true(not Brain.should_trigger_bite(10.0, true, true, 0.0, 15.0, 60.0), "za zdí ne")
	assert_true(not Brain.should_trigger_bite(16.0, false, true, 0.0, 15.0, 60.0), "mimo poloměr ne")
	assert_true(not Brain.should_trigger_bite(12.0, false, false, 0.0, 15.0, 60.0),
		"blízko a bez zdi, ale mimo obraz ne (BUG-7)")
	assert_true(Brain.should_trigger_bite(40.0, true, false, 60.0, 15.0, 60.0), "po pojistce vždy")
	assert_true(not Brain.should_trigger_bite(40.0, true, false, 59.9, 15.0, 60.0), "před pojistkou ne")


func test_in_view_respects_margin_and_camera_side() -> void:
	var size := Vector2(1600, 900)
	# Rezerva 0,08: povolený obdélník je x 128-1472, y 72-828.
	assert_true(Brain.in_view(Vector2(800, 450), false, size, 0.08), "střed obrazu")
	assert_true(Brain.in_view(Vector2(128, 72), false, size, 0.08), "roh rezervy včetně")
	assert_true(not Brain.in_view(Vector2(800, 60), false, size, 0.08), "v obraze, ale u horního okraje")
	assert_true(not Brain.in_view(Vector2(800, -40), false, size, 0.08), "nad horním okrajem (BUG-7)")
	assert_true(not Brain.in_view(Vector2(1500, 450), false, size, 0.08), "u pravého okraje")
	assert_true(not Brain.in_view(Vector2(800, 450), true, size, 0.08), "za kamerou se promítne doprostřed")
	assert_true(Brain.in_view(Vector2(800, 10), false, size, 0.0), "bez rezervy stačí být v obraze")
	assert_true(not Brain.in_view(Vector2(800, 450), false, Vector2.ZERO, 0.08), "žádný viewport")


func test_bite_lands_only_within_reach() -> void:
	assert_true(not Brain.bite_landed(7.0, 1.0), "kousač ještě běží")
	assert_true(not Brain.bite_landed(1.01, 1.0))
	assert_true(Brain.bite_landed(1.0, 1.0), "hranice včetně")
	assert_true(Brain.bite_landed(0.2, 1.0))


func test_phase_for_time_follows_phase_order() -> void:
	# Výchozí: šok 1,5, krmení 7,5, křeče 2,5, ztuhnutí 2,5 (TURNED v 14,0 s).
	assert_eq(Brain.phase_for_time(-0.1, 1.5, 7.5, 2.5, 2.5), HEALTHY, "před kousnutím")
	assert_eq(Brain.phase_for_time(0.0, 1.5, 7.5, 2.5, 2.5), BITTEN, "okamžik kousnutí")
	assert_eq(Brain.phase_for_time(1.49, 1.5, 7.5, 2.5, 2.5), BITTEN)
	assert_eq(Brain.phase_for_time(1.5, 1.5, 7.5, 2.5, 2.5), DOWN, "hranice patří další fázi")
	assert_eq(Brain.phase_for_time(8.99, 1.5, 7.5, 2.5, 2.5), DOWN)
	assert_eq(Brain.phase_for_time(9.0, 1.5, 7.5, 2.5, 2.5), CONVULSING)
	assert_eq(Brain.phase_for_time(11.5, 1.5, 7.5, 2.5, 2.5), COLLAPSED)
	assert_eq(Brain.phase_for_time(13.99, 1.5, 7.5, 2.5, 2.5), COLLAPSED)
	assert_eq(Brain.phase_for_time(14.0, 1.5, 7.5, 2.5, 2.5), TURNED)
	assert_eq(Brain.phase_for_time(99.0, 1.5, 7.5, 2.5, 2.5), TURNED, "TURNED je koncový")
	# Nulová fáze se přeskočí v čase, pořadí zůstává.
	assert_eq(Brain.phase_for_time(1.5, 1.5, 0.0, 2.5, 2.5), CONVULSING)


func test_time_to_turn_countdown() -> void:
	# Argumenty: stav, zbytek fáze, krmení 7,5, křeče 2,5, ztuhnutí 2,5.
	assert_true(is_inf(Brain.time_to_turn(HEALTHY, 0.0, 7.5, 2.5, 2.5)), "před kousnutím odpočet neběží")
	assert_almost_eq(Brain.time_to_turn(BITTEN, 1.5, 7.5, 2.5, 2.5), 14.0, 0.0001, "hned po kousnutí")
	assert_almost_eq(Brain.time_to_turn(BITTEN, 0.5, 7.5, 2.5, 2.5), 13.0)
	assert_almost_eq(Brain.time_to_turn(DOWN, 4.0, 7.5, 2.5, 2.5), 9.0)
	assert_almost_eq(Brain.time_to_turn(CONVULSING, 1.0, 7.5, 2.5, 2.5), 3.5)
	assert_almost_eq(Brain.time_to_turn(COLLAPSED, 1.2, 7.5, 2.5, 2.5), 1.2)
	assert_almost_eq(Brain.time_to_turn(TURNED, 0.7, 7.5, 2.5, 2.5), 0.0, 0.0001, "po proměně 0")


func test_time_since_bite() -> void:
	# Argumenty: stav, zbytek fáze, šok 1,5, krmení 7,5, křeče 2,5, ztuhnutí 2,5, od proměny.
	assert_almost_eq(Brain.time_since_bite(HEALTHY, 0.0, 1.5, 7.5, 2.5, 2.5, 0.0), 0.0)
	assert_almost_eq(Brain.time_since_bite(BITTEN, 1.5, 1.5, 7.5, 2.5, 2.5, 0.0), 0.0, 0.0001, "okamžik kousnutí")
	assert_almost_eq(Brain.time_since_bite(BITTEN, 0.5, 1.5, 7.5, 2.5, 2.5, 0.0), 1.0)
	assert_almost_eq(Brain.time_since_bite(DOWN, 1.7, 1.5, 7.5, 2.5, 2.5, 0.0), 7.3)
	assert_almost_eq(Brain.time_since_bite(CONVULSING, 0.5, 1.5, 7.5, 2.5, 2.5, 0.0), 11.0)
	assert_almost_eq(Brain.time_since_bite(COLLAPSED, 0.5, 1.5, 7.5, 2.5, 2.5, 0.0), 13.5)
	assert_almost_eq(Brain.time_since_bite(TURNED, 0.0, 1.5, 7.5, 2.5, 2.5, 0.6), 14.6, 0.0001, "vstává")
	# Součet odpočtu a uplynulého času je vždy šok + krmení + křeče + ztuhnutí.
	var elapsed := Brain.time_since_bite(DOWN, 3.0, 1.5, 7.5, 2.5, 2.5, 0.0)
	assert_almost_eq(elapsed + Brain.time_to_turn(DOWN, 3.0, 7.5, 2.5, 2.5), 14.0)


func test_total_time_defaults_is_15s_and_in_range() -> void:
	assert_almost_eq(Brain.total_time(1.5, 7.5, 2.5, 2.5, 1.0), 15.0)
	var total := Brain.total_time(Brain.SHOCK_TIME_DEFAULT, Brain.FEED_TIME_DEFAULT,
		Brain.CONVULSION_TIME_DEFAULT, Brain.COLLAPSE_TIME_DEFAULT, Brain.RISE_TIME_DEFAULT)
	assert_almost_eq(total, 15.0, 0.0001, "výchozí proměna trvá 15 s")
	assert_true(total >= 12.0 and total <= 18.0, "rozumné rozmezí 12-18 s")


func test_warning_is_fair() -> void:
	assert_true(Brain.warning_is_fair(Brain.SHOCK_TIME_DEFAULT, Brain.FEED_TIME_DEFAULT,
		Brain.CONVULSION_TIME_DEFAULT, Brain.COLLAPSE_TIME_DEFAULT), "výchozí hodnoty jsou férové")
	assert_true(not Brain.warning_is_fair(1.5, 7.5, 2.5, 1.9), "ztuhnutí kratší než 2 s")
	assert_true(not Brain.warning_is_fair(0.5, 0.5, 0.5, 2.0), "varování celkem pod 4 s")
	assert_true(Brain.warning_is_fair(0.5, 1.0, 0.5, 2.0), "přesně 4 s a 2 s")


func test_convulsion_offset_is_bounded_by_amplitude() -> void:
	var moved := false
	for i in 200:
		var t := float(i) * 0.013
		var off := Brain.convulsion_offset(t, 0.25, 10.0)
		assert_true(off.length() <= 0.25 + 0.0001, "výchylka v t=%.3f je %.3f" % [t, off.length()])
		if off.length() > 0.05:
			moved = true
	assert_true(moved, "kapsle se opravdu třese")


func test_convulsion_offset_zero_without_amplitude_or_rate() -> void:
	for t: float in [0.0, 0.31, 1.7]:
		assert_eq(Brain.convulsion_offset(t, 0.0, 10.0), Vector2.ZERO, "nulová amplituda")
		assert_eq(Brain.convulsion_offset(t, 0.25, 0.0), Vector2.ZERO, "nulová frekvence")


func test_feed_bob_is_bounded_and_periodic() -> void:
	# Krmení: ~2,5× za sekundu, výchylka 0,25 m.
	var lo := INF
	var hi := -INF
	for i in 200:
		var t := float(i) * 0.011
		var y := Brain.feed_bob(t, 0.25, 2.5)
		assert_true(absf(y) <= 0.25 + 0.0001, "výchylka v t=%.3f je %.3f" % [t, y])
		assert_almost_eq(Brain.feed_bob(t + 1.0 / 2.5, 0.25, 2.5), y, 0.0001, "perioda 1/rate")
		lo = minf(lo, y)
		hi = maxf(hi, y)
	assert_true(hi - lo > 0.3, "kapsle se opravdu zvedá a sklání")
	assert_eq(Brain.feed_bob(0.3, 0.0, 2.5), 0.0, "nulová výchylka")
	assert_eq(Brain.feed_bob(0.3, 0.25, 0.0), 0.0, "nulová frekvence")


func test_rise_reaction_chase_only_without_wall() -> void:
	# Pravidlo 9: do poloměru bez zdi = CHASE se sprintem.
	assert_eq(Brain.rise_reaction(5.0, false, 12.0), Brain.RiseReaction.CHASE)
	assert_eq(Brain.rise_reaction(12.0, false, 12.0), Brain.RiseReaction.CHASE, "hranice včetně")


func test_rise_reaction_investigate_behind_wall() -> void:
	# Do poloměru, ale za zdí = INVESTIGATE na pozici hráče (žádná všudypřítomnost).
	assert_eq(Brain.rise_reaction(5.0, true, 12.0), Brain.RiseReaction.INVESTIGATE)
	assert_eq(Brain.rise_reaction(12.0, true, 12.0), Brain.RiseReaction.INVESTIGATE, "hranice včetně")


func test_rise_reaction_wander_when_far() -> void:
	assert_eq(Brain.rise_reaction(12.01, false, 12.0), Brain.RiseReaction.WANDER)
	assert_eq(Brain.rise_reaction(20.0, true, 12.0), Brain.RiseReaction.WANDER)
	assert_eq(Brain.rise_reaction(1.0, false, 0.0), Brain.RiseReaction.WANDER, "nulový poloměr = vždy WANDER")
	assert_eq(Brain.rise_reaction(INF, true, 12.0), Brain.RiseReaction.WANDER, "žádný hráč")


func test_evaluate_attempt() -> void:
	# Argumenty: chycen kteroukoli zombií, zombie z proměny dovstávala, některá byla v CHASE,
	# všechny aktivní zpět ve WANDER, od proměny, timeout.
	assert_eq(Brain.evaluate_attempt(false, true, false, false, 3.0, 45.0), Brain.Outcome.RUNNING, "běží")
	assert_eq(Brain.evaluate_attempt(true, true, true, true, 3.0, 45.0), Brain.Outcome.CAUGHT, "chycení má přednost")
	assert_eq(Brain.evaluate_attempt(true, true, false, false, 50.0, 45.0), Brain.Outcome.CAUGHT)
	assert_eq(Brain.evaluate_attempt(false, true, true, true, 20.0, 45.0), Brain.Outcome.ESCAPED)
	assert_eq(Brain.evaluate_attempt(false, true, true, false, 60.0, 45.0), Brain.Outcome.RUNNING,
		"některá zombie ještě honí i po timeoutu")
	assert_eq(Brain.evaluate_attempt(false, true, false, true, 10.0, 45.0), Brain.Outcome.RUNNING,
		"ESCAPED jen po CHASE")
	assert_eq(Brain.evaluate_attempt(false, true, false, false, 45.0, 45.0), Brain.Outcome.UNNOTICED)
	assert_eq(Brain.evaluate_attempt(false, true, false, false, 44.9, 45.0), Brain.Outcome.RUNNING)


## BUG-13: dokud zombie ze souseda nedovstává, pokus může skončit jen chycením.
func test_evaluate_attempt_waits_for_rise() -> void:
	assert_eq(Brain.evaluate_attempt(false, false, true, true, 0.0, 45.0), Brain.Outcome.RUNNING,
		"vyrušený kousač je klidný, ale zombie ze souseda teprve vstává")
	assert_eq(Brain.evaluate_attempt(false, false, true, true, -INF, 45.0), Brain.Outcome.RUNNING,
		"před proměnou ESCAPED nikdy")
	assert_eq(Brain.evaluate_attempt(false, false, false, false, 60.0, 45.0), Brain.Outcome.RUNNING,
		"UNNOTICED až po vstání")
	assert_eq(Brain.evaluate_attempt(true, false, true, true, 0.0, 45.0), Brain.Outcome.CAUGHT,
		"chycení platí i během vstávání")
	assert_eq(Brain.evaluate_attempt(true, false, false, false, -INF, 45.0), Brain.Outcome.CAUGHT,
		"chycení kousačem před proměnou")
	assert_eq(Brain.Outcome.size(), 10, "STAYED a EVACUATED (0.0.10), obrana (0.0.3d) přidala KILLED, rvačka (0.0.3e+) ESCAPED_GRAB, WOUNDED, DEAD")
	assert_eq(int(Brain.Outcome.EVACUATED), 9, "EVACUATED je na konci, čísla starších se nemění")


## Obrana (0.0.3d, pravidlo 28): zabití zombie je výsledek; platí ten, který nastal první
## (o pořadí rozhoduje volající: vyhodnotí každý snímek a první ne-RUNNING zamkne).
## Argumenty: chycen, dovstávala, honila, všechny klidné, s od proměny, timeout, zabita.
func test_evaluate_attempt_killed() -> void:
	assert_eq(Brain.evaluate_attempt(false, true, true, false, 10.0, 45.0, true), Brain.Outcome.KILLED)
	assert_eq(Brain.evaluate_attempt(false, true, false, false, 50.0, 45.0, true), Brain.Outcome.KILLED,
		"zabití před timeoutem nezpozorování")
	assert_eq(Brain.evaluate_attempt(false, true, true, true, 10.0, 45.0, true), Brain.Outcome.KILLED,
		"mrtvá zombie se nevrací do WANDER, zabití vyhrává")
	assert_eq(Brain.evaluate_attempt(true, true, true, false, 10.0, 45.0, true), Brain.Outcome.CAUGHT,
		"chycení ve stejném snímku má přednost")
	assert_eq(Brain.evaluate_attempt(false, false, false, false, 0.5, 45.0, true), Brain.Outcome.KILLED,
		"zabití vstávající zombie platí hned (vstávající jen ztrácí zdraví)")


func test_watched() -> void:
	# Argumenty: vzdálenost, zeď, soused v záběru kamery, poloměr.
	assert_true(Brain.watched(10.0, false, true, 18.0))
	assert_true(Brain.watched(18.0, false, true, 18.0), "hranice včetně")
	assert_true(not Brain.watched(10.0, true, true, 18.0), "za zdí neviděl")
	assert_true(not Brain.watched(19.0, false, true, 18.0), "moc daleko")
	assert_true(not Brain.watched(12.0, false, false, 18.0), "mimo obraz neviděl (BUG-7)")


func test_fled_early() -> void:
	assert_true(Brain.fled_early(10.0, 13.0, 3.0), "vzdálil se o 3 m")
	assert_true(not Brain.fled_early(10.0, 12.9, 3.0))
	assert_true(not Brain.fled_early(10.0, 4.0, 3.0), "přiblížil se")


func test_sneaked_past() -> void:
	# Argumenty: nejmenší vzdálenost během krmení, vyrušil, hranice (tune_sneak_past_distance).
	assert_true(Brain.sneaked_past(3.0, false, 5.0), "prošel blízko a nevyrušil")
	assert_true(not Brain.sneaked_past(5.0, false, 5.0), "musí být blíž než hranice")
	assert_true(not Brain.sneaked_past(3.0, true, 5.0), "vyrušil = neproplížil se")
	assert_true(not Brain.sneaked_past(INF, false, 5.0), "během krmení nebyl hráč vůbec")


func test_summarize_counts_outcomes_and_flags() -> void:
	var attempts: Array = [
		{"outcome": Brain.Outcome.CAUGHT, "saw_bite": true, "watched_turn": true, "fled_early": false,
			"disturbed": true},
		{"outcome": Brain.Outcome.ESCAPED, "saw_bite": true, "watched_turn": false, "fled_early": true,
			"sneaked": true},
		{"outcome": Brain.Outcome.ESCAPED, "saw_bite": false, "watched_turn": false, "fled_early": true,
			"disturbed": true},
		{"outcome": Brain.Outcome.UNNOTICED, "saw_bite": true, "watched_turn": true, "fled_early": false},
	]
	var s := Brain.summarize(attempts)
	assert_eq(s["total"], 4)
	assert_eq(s["caught"], 1)
	assert_eq(s["escaped"], 2)
	assert_eq(s["unnoticed"], 1)
	assert_eq(s["saw_bite"], 3)
	assert_eq(s["watched_turn"], 2)
	assert_eq(s["fled_early"], 2)
	assert_eq(s["disturbed"], 2, "vyrušil kousače")
	assert_eq(s["sneaked"], 1, "proplížil se")


func test_summarize_empty() -> void:
	var s := Brain.summarize([])
	assert_eq(s["total"], 0)
	assert_eq(s["caught"], 0)
	assert_eq(s["saw_bite"], 0)
	assert_eq(s["disturbed"], 0)
	assert_eq(s["sneaked"], 0)
	assert_eq(s["interrupted"], 0)


## Obrana (0.0.3d, pravidlo 29): boj, údery, zásahy, předměty, rozbití, hluk, úder a útěk.
func test_summarize_fight_measurements() -> void:
	var attempts: Array = [
		{"outcome": Brain.Outcome.KILLED, "fought": true, "swings": 5, "hits": 3, "interrupted": 1,
			"items": ["crowbar"], "broken": 0, "max_hit_noise": 10.7},
		{"outcome": Brain.Outcome.ESCAPED, "fought": true, "swings": 2, "hits": 1,
			"items": ["pan", "chair"], "broken": 1, "max_hit_noise": 15.6},
		{"outcome": Brain.Outcome.ESCAPED, "fought": false, "swings": 0, "hits": 0, "items": [], "broken": 0,
			"max_hit_noise": 0.0},
		{"outcome": Brain.Outcome.CAUGHT, "fought": true, "swings": 1, "hits": 0, "interrupted": 1, "items": ["pan"],
			"broken": 0, "max_hit_noise": 0.0},
	]
	var s := Brain.summarize(attempts)
	assert_eq(s["killed"], 1)
	assert_eq(s["escaped"], 2)
	assert_eq(s["fought"], 3)
	assert_eq(s["avoided"], 1, "uteklo nebo nezpozorováno bez boje")
	assert_eq(s["swings"], 8)
	assert_eq(s["hits"], 4)
	assert_eq(s["interrupted"], 2, "BUG-22: údery zrušené chycením před zásahem")
	assert_eq(s["broken"], 1)
	assert_almost_eq(s["max_hit_noise"], 15.6)
	assert_eq(s["hit_and_run"], 1, "ESCAPED po aspoň jednom zásahu")
	assert_eq(s["fought_killed"], 1)
	assert_eq(s["fought_caught"], 1)
	assert_eq(s["items_used"], 3, "různé předměty: páčidlo, pánev, židle")


## P2 0.0.3d: strojový řádek výsledku pokusu pro F2 poznámky (export do docs/playtests/).
## zombie_honicka 28: na konci hledání, nálezy při hledání, stopy a chycení ve stopě.
func test_machine_line_for_playtest_notes() -> void:
	var record := {"outcome": Brain.Outcome.ESCAPED, "time_to_outcome": 12.34, "fought": true,
		"swings": 4, "hits": 2, "interrupted": 1, "items": ["crowbar", "pan"], "broken": 1,
		"max_hit_noise": 10.74, "searches": 2, "found_in_search": 1, "tracks": 3, "caught_tracked": 0}
	assert_eq(Brain.machine_line(3, record),
		"[auto] pokus 3: ESCAPED za 12.3 s | bojoval ano, údery 4, zásahy 2 (50 %), přerušeno 1, předměty crowbar+pan, rozbito 1, max hluk 10.7 m, úder a útěk ano, hledání 2, nalezen při hledání 1, stop 3, chycení ve stopě 0, zóny H0 T0 N0, podraž. 0, sraž. 0, dorazení 0, kulhá 1,00, útěk po kulhání ne, honička 0.0 s, výpady 0, minuté 0, přeskoky 0, přelezení 0, pády 0")
	var quiet := {"outcome": Brain.Outcome.UNNOTICED, "time_to_outcome": 30.0}
	assert_eq(Brain.machine_line(1, quiet),
		"[auto] pokus 1: UNNOTICED za 30.0 s | bojoval ne, údery 0, zásahy 0 (-), přerušeno 0, předměty -, rozbito 0, max hluk 0.0 m, úder a útěk ne, hledání 0, nalezen při hledání 0, stop 0, chycení ve stopě 0, zóny H0 T0 N0, podraž. 0, sraž. 0, dorazení 0, kulhá 1,00, útěk po kulhání ne, honička 0.0 s, výpady 0, minuté 0, přeskoky 0, přelezení 0, pády 0")


## Obrana kolo 2B (pravidlo 73): zásahy podle zón, podražení / sražení, dorazení ležící zombie,
## nejnižší kulhání a útěk po kulhání na konci strojového řádku.
func test_machine_line_zones() -> void:
	var record := {"outcome": Brain.Outcome.ESCAPED, "time_to_outcome": 9.0, "fought": true,
		"swings": 9, "hits": 5, "zone_hits": [1, 2, 2], "trips": 1, "knockdowns": 0, "finishers": 1,
		"limp_min": 0.74}
	var line := Brain.machine_line(4, record)
	assert_true(line.contains(", zóny H2 T2 N1, podraž. 1, sraž. 0, dorazení 1, kulhá 0,74, útěk po kulhání ano,"),
		line)
	var quiet := {"outcome": Brain.Outcome.CAUGHT, "time_to_outcome": 3.0}
	assert_true(Brain.machine_line(1, quiet).contains(
		", zóny H0 T0 N0, podraž. 0, sraž. 0, dorazení 0, kulhá 1,00, útěk po kulhání ne,"), Brain.machine_line(1, quiet))


## 0.0.3e pravidlo 56: délka honičky, výpady a minuté výpady, přeskoky, přelezení a pády na konci
## strojového řádku.
func test_machine_line_body() -> void:
	var record := {"outcome": Brain.Outcome.ESCAPED, "time_to_outcome": 30.0, "chase_time": 24.46,
		"bursts": 3, "bursts_missed": 2, "vaults": 1, "climbs": 2, "climb_falls": 1}
	var line := Brain.machine_line(2, record)
	assert_true(line.ends_with(", honička 24.5 s, výpady 3, minuté 2, přeskoky 1, přelezení 2, pády 1"), line)
	var quiet := {"outcome": Brain.Outcome.CAUGHT, "time_to_outcome": 3.0}
	assert_true(Brain.machine_line(1, quiet).ends_with(
		", honička 0.0 s, výpady 0, minuté 0, přeskoky 0, přelezení 0, pády 0"), Brain.machine_line(1, quiet))


## Pravidlo 73: zásah zombie se započte do zón, podražení (nohy) a sražení (hlava) se liší,
## dorazení = hlava ležící zombie, kulhání drží minimum.
func test_record_zone_hit() -> void:
	var record := {}
	Brain.record_zone_hit(record, Melee.Zone.LEGS, true, false, 0.8)
	Brain.record_zone_hit(record, Melee.Zone.HEAD, false, true, 0.8)
	Brain.record_zone_hit(record, Melee.Zone.HEAD, true, false, 0.9)
	Brain.record_zone_hit(record, Melee.Zone.TORSO, false, false, 1.0)
	Brain.record_zone_hit(record, Melee.Zone.LEGS, false, true, 0.7)
	assert_eq(record["zone_hits"], [2, 1, 2])
	assert_eq(record["trips"], 1)
	assert_eq(record["knockdowns"], 1)
	assert_eq(record["finishers"], 1, "jen hlava ležící zombie")
	assert_almost_eq(record["limp_min"], 0.7)


## Obrana kolo 2 (pravidlo 73): poměr zásahů k úderům v procentech, bez úderů „-“.
func test_hit_ratio_text() -> void:
	assert_eq(Brain.hit_ratio_text(16, 2), "13 %", "playtest v0.0.2: 16 úderů, 2 zásahy")
	assert_eq(Brain.hit_ratio_text(4, 4), "100 %")
	assert_eq(Brain.hit_ratio_text(0, 0), "-", "bez úderů")


## Rychlý reset do boje (Shift+F4): zombie stojí `distance` m od startu hráče směrem k domu
## souseda, nejdál na jeho místě. Výška zůstává ze startu hráče.
func test_quick_spawn_point_towards_home() -> void:
	var start := Vector3(8.0, 0.1, 12.0)
	var home := Vector3(-9.0, 0.0, -9.0)
	var p := Brain.quick_spawn_point(start, home, 7.0)
	assert_almost_eq(Vector2(p.x - start.x, p.z - start.z).length(), 7.0)
	assert_almost_eq(p.y, 0.1)
	assert_true(p.x < start.x and p.z < start.z, "směrem k domu souseda")
	var near := Brain.quick_spawn_point(start, Vector3(10.0, 0.0, 12.0), 7.0)
	assert_vec_almost_eq(near, Vector3(10.0, 0.1, 12.0), 0.0001, "dům blíž než distance = na jeho místě")


## Pokus po rychlém resetu je v [auto] řádku označený a souhrn je spočítá zvlášť.
func test_quick_attempt_is_flagged() -> void:
	var record := {"outcome": Brain.Outcome.KILLED, "time_to_outcome": 4.0, "quick": true}
	assert_true(Brain.machine_line(2, record).begins_with("[auto] pokus 2 (quick): KILLED za 4.0 s |"),
		Brain.machine_line(2, record))
	var s := Brain.summarize([record, {"outcome": Brain.Outcome.CAUGHT}])
	assert_eq(s["quick"], 1)
	assert_eq(s["total"], 2)


## Rychlý reset v reálné aréně: zombie stojí na volné zemi (aspoň 0,6 m od zdí, sloupů a aut)
## a mezi ní a startem hráče nic není, takže ho hned vidí a honí přímou čarou.
func test_quick_spawn_in_arena_is_clear_of_walls() -> void:
	var scene: Node = load("res://scenes/level/zombie_arena.tscn").instantiate()
	var start: Vector3 = scene.get_node("TurnScenario").get("player_start")
	var neighbour := scene.get_node("Neighbour") as Node3D
	var p := Brain.quick_spawn_point(start, neighbour.position, neighbour.get("tune_quick_reset_distance"))
	scene.free()
	var arena := preload("res://scenes/level/zombie_arena.gd")
	for i in 101:
		var q := start.lerp(p, i / 100.0)
		for w: Array in arena.WALLS:
			var inside: bool = absf(q.x - w[0]) < w[2] * 0.5 + 0.6 and absf(q.z - w[1]) < w[3] * 0.5 + 0.6
			assert_true(not inside, "zeď %s mezi startem a zombie (%s)" % [w, q])


## BUG-27: v aréně (obrana 12.5) chycení kteroukoli zombií ukončí pokus i před proměnou souseda
## (zombie z F5). Bez `grab_ends_attempt` (chycení z 0.0.3) počítá jen zombie souseda po proměně.
func test_grab_ends_attempt_even_before_turn() -> void:
	assert_true(Brain.grab_counts(false, false, true), "F5 zombie před proměnou")
	assert_true(Brain.grab_counts(true, false, true), "F5 zombie po proměně")
	assert_true(Brain.grab_counts(true, true, false), "soused po proměně, bez držení")
	assert_true(not Brain.grab_counts(false, false, false), "F5 zombie před proměnou, bez držení")
	assert_true(not Brain.grab_counts(true, false, false), "F5 zombie, bez držení")
	# Pokus se vyhodnocuje od kousnutí / proměny, nebo když už byl hráč chycen (pak CAUGHT hned).
	assert_true(not Brain.should_evaluate(false, false))
	assert_true(Brain.should_evaluate(false, true))
	assert_true(Brain.should_evaluate(true, false))
	assert_eq(Brain.evaluate_attempt(true, false, false, false, -INF, 45.0), Brain.Outcome.CAUGHT,
		"chycení před kousnutím")


## Rvačka při chycení, pravidlo 27: nové výsledky jsou na konci výčtu a výsledek pokusu je nejhorší
## stav, kterého dosáhl (DEAD > WOUNDED > ESCAPED_GRAB > ostatní). DEAD končí pokus hned.
func test_abandon_outcome_is_stayed_not_dead() -> void:
	assert_eq(Brain.abandon_outcome(), Brain.Outcome.STAYED)
	assert_true(Brain.abandon_outcome() != Brain.Outcome.DEAD, "ukončení běhu není smrt")
	assert_eq(Brain.Outcome.STAYED, 8, "přidáno na konec")


func test_grapple_outcomes_appended_and_worst_wins() -> void:
	var O := Brain.Outcome
	assert_eq(O.KILLED, 4, "stávající čísla se nemění")
	assert_eq([O.ESCAPED_GRAB, O.WOUNDED, O.DEAD], [5, 6, 7])
	assert_eq(Brain.worse_grapple(O.RUNNING, O.ESCAPED_GRAB), O.ESCAPED_GRAB)
	assert_eq(Brain.worse_grapple(O.WOUNDED, O.ESCAPED_GRAB), O.WOUNDED)
	assert_eq(Brain.worse_grapple(O.WOUNDED, O.DEAD), O.DEAD)
	assert_eq(Brain.attempt_outcome(O.RUNNING, O.RUNNING), O.RUNNING)
	assert_eq(Brain.attempt_outcome(O.RUNNING, O.WOUNDED), O.RUNNING, "zranění pokus neukončí")
	assert_eq(Brain.attempt_outcome(O.RUNNING, O.DEAD), O.DEAD, "smrt ano")
	assert_eq(Brain.attempt_outcome(O.ESCAPED, O.ESCAPED_GRAB), O.ESCAPED_GRAB)
	assert_eq(Brain.attempt_outcome(O.KILLED, O.WOUNDED), O.WOUNDED)
	assert_eq(Brain.attempt_outcome(O.UNNOTICED, O.RUNNING), O.UNNOTICED)
	var s := Brain.summarize([{"outcome": O.ESCAPED_GRAB}, {"outcome": O.WOUNDED}, {"outcome": O.DEAD},
		{"outcome": O.DEAD}])
	assert_eq([s["escaped_grab"], s["wounded"], s["dead"]], [1, 1, 2])
