extends "res://tests/test_case.gd"
## Buffer vstupu a tabulka stav × vstup (Tělo a útěk, pravidla 66 a 67).

const Buf := preload("res://scripts/player/input_buffer.gd")

const S := Buf.State
const A := Buf.Action
const P := Buf.Cell.EXECUTE
const O := Buf.Cell.DEFER
const Z := Buf.Cell.DISCARD


func test_table_matches_rule_67_in_every_cell() -> void:
	# Sloupce: mezerník, LMB, RMB (kop), E, Q/R.
	var expected := {
		S.FREE: [P, P, P, P, P],
		S.ACTION: [O, O, O, O, P],
		S.AIM: [O, P, P, P, P],
		S.HITSTOP: [O, O, O, O, O],
		S.VAULT: [O, O, O, O, P],
		S.CAMERA: [P, P, P, P, O],
		S.STAGGER: [O, O, O, O, P],
		S.GRABBED: [Z, P, P, Z, P],
	}
	var actions := [A.VAULT, A.ATTACK, A.KICK, A.INTERACT, A.CAMERA]
	for state in expected:
		for i in actions.size():
			assert_eq(Buf.cell(state, actions[i]), expected[state][i], "stav %s, vstup %s" % [state, actions[i]])


func test_decide_defers_only_when_lock_ends_within_buffer() -> void:
	# Švih končí za 0,1 s, buffer 0,15 s: kop se odloží.
	assert_eq(Buf.decide(S.ACTION, A.KICK, 0.1, 0.15), Buf.Result.DEFER)
	# Zbývá 0,3 s: zahodí se s gestem (hráč hned ví, že bylo moc brzy).
	assert_eq(Buf.decide(S.ACTION, A.KICK, 0.3, 0.15), Buf.Result.DROP)
	# Nápřah nemá známý konec (INF): odložení nejde, gesto.
	assert_eq(Buf.decide(S.AIM, A.VAULT, INF, 0.15), Buf.Result.DROP)
	# Pravidlo 92: RMB během nápřahu nápřah zruší a kopne (nápřah není past).
	assert_eq(Buf.decide(S.AIM, A.KICK, INF, 0.15), Buf.Result.EXECUTE)
	assert_eq(Buf.decide(S.AIM, A.KICK, INF, 0.0), Buf.Result.EXECUTE, "i bez bufferu")
	# Buffer 0 (preset „pevný“): co nejde hned, zahodí se.
	assert_eq(Buf.decide(S.VAULT, A.ATTACK, 0.05, 0.0), Buf.Result.DROP)
	# Provést a zahodit bez gesta nezávisí na zámku.
	assert_eq(Buf.decide(S.FREE, A.ATTACK, 5.0, 0.15), Buf.Result.EXECUTE)
	assert_eq(Buf.decide(S.GRABBED, A.VAULT, 0.0, 0.15), Buf.Result.DISCARD)
	assert_eq(Buf.decide(S.GRABBED, A.INTERACT, 0.0, 0.15), Buf.Result.DISCARD)


func test_slot_holds_newest_press_and_expires_after_buffer() -> void:
	var slot := Buf.empty_slot()
	assert_eq(int(slot["action"]), -1)
	slot = Buf.store(slot, A.KICK, 0.15)
	slot = Buf.store(slot, A.VAULT, 0.15)
	assert_eq(int(slot["action"]), A.VAULT, "novější stisk přepíše starší")
	slot = Buf.tick(slot, 0.1)
	assert_eq(int(slot["action"]), A.VAULT)
	assert_eq(int(slot["expired"]), -1)
	slot = Buf.tick(slot, 0.1)
	assert_eq(int(slot["action"]), -1, "po bufferu propadne")
	assert_eq(int(slot["expired"]), A.VAULT, "propadnutí hlásí akci (pro gesto)")
	slot = Buf.tick(slot, 0.01)
	assert_eq(int(slot["expired"]), -1, "propadnutí se hlásí jen jednou")


func test_take_consumes_only_matching_action() -> void:
	var slot := Buf.store(Buf.empty_slot(), A.ATTACK, 0.15)
	assert_true(not Buf.holds(slot, A.KICK))
	assert_true(Buf.holds(slot, A.ATTACK))
	slot = Buf.clear(slot)
	assert_true(not Buf.holds(slot, A.ATTACK))


func test_zero_buffer_slot_still_survives_the_frame_it_was_stored() -> void:
	# Zámek končí právě teď (zbývá 0): stisk se provede v příštím snímku.
	var slot := Buf.store(Buf.empty_slot(), A.CAMERA, 0.0)
	slot = Buf.tick(slot, 1.0 / 60.0)
	assert_true(Buf.holds(slot, A.CAMERA), "jeden snímek tolerance")


func test_player_state_priority() -> void:
	# Pořadí: chycen > hit-stop > přeskok > vrávorání > akce > nápřah > volný.
	assert_eq(Buf.player_state(true, true, true, false, true, true), S.GRABBED)
	assert_eq(Buf.player_state(false, true, true, false, true, true), S.HITSTOP)
	assert_eq(Buf.player_state(false, false, true, false, true, true), S.VAULT)
	assert_eq(Buf.player_state(false, false, false, true, true, true), S.STAGGER)
	assert_eq(Buf.player_state(false, false, false, false, true, true), S.ACTION)
	assert_eq(Buf.player_state(false, false, false, false, false, true), S.AIM)
	assert_eq(Buf.player_state(false, false, false, false, false, false), S.FREE)


func test_deny_shake_twitches_sideways_and_returns() -> void:
	# Pravidlo 65: cuk do strany o `shake` m za `time` s, pak zpět na místo.
	assert_almost_eq(Buf.deny_offset(0.0, 0.12, 0.06), 0.0)
	assert_almost_eq(Buf.deny_offset(0.06, 0.12, 0.06), 0.06, 0.0001)
	assert_almost_eq(Buf.deny_offset(0.12, 0.12, 0.06), 0.0, 0.0001)
	assert_almost_eq(Buf.deny_offset(0.5, 0.12, 0.06), 0.0)
	assert_almost_eq(Buf.deny_offset(0.05, 0.0, 0.06), 0.0, 0.0001, "nulová doba nic neudělá")


## Pravidlo 94: přeskok odpouští doběh. Stisk mezerníku se drží `tune_vault_buffer`, ostatní akce
## dál `tune_input_buffer`.
func test_vault_has_its_own_longer_buffer() -> void:
	assert_almost_eq(Buf.buffer_for(A.VAULT, 0.15, 0.3), 0.3)
	for action in [A.ATTACK, A.KICK, A.INTERACT, A.CAMERA]:
		assert_almost_eq(Buf.buffer_for(action, 0.15, 0.3), 0.15, 0.0001, "akce %s" % action)
	# Hrana blikla 1 m před hráčem v běhu (≈ 0,25 s doběhu): s 0,3 s se stisk dočká, s 0,15 s propadne.
	var slot := Buf.store(Buf.empty_slot(), A.VAULT, Buf.buffer_for(A.VAULT, 0.15, 0.3))
	slot = Buf.tick(slot, 0.25)
	assert_true(Buf.holds(slot, A.VAULT), "doběh 0,25 s")
	# Zámek přeskoku (např. nápřah, hit-stop) končí do 0,3 s: odloží se, ne zahodí.
	assert_eq(Buf.decide(S.HITSTOP, A.VAULT, 0.25, Buf.buffer_for(A.VAULT, 0.15, 0.3)), Buf.Result.DEFER)
	assert_eq(Buf.decide(S.HITSTOP, A.ATTACK, 0.25, Buf.buffer_for(A.ATTACK, 0.15, 0.3)), Buf.Result.DROP)
