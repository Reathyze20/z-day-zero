extends "res://tests/test_case.gd"
## Podráždění a strhnutí na zombii (zivy_svet.md B a C): komponenta `zombie_irritation.gd` napojená
## na `zombie.gd`. Zombie mimo strom scény (bez zóny šíření a bez sousedek).

const ZombieScript := preload("res://scenes/zombie/zombie.gd")
const Brain := preload("res://scripts/zombie/zombie_brain.gd")
const Body := preload("res://scripts/zombie/zombie_body.gd")


## Pravidla 9–13: dva podněty v okně = úroveň 2, `zombie_irritated` při každém vzestupu s typem zdroje.
func test_two_stimuli_irritate_and_emit() -> void:
	var got: Array = []
	var on_irritated := func(_z: Node3D, level: int, kind: StringName) -> void: got.append([level, kind])
	Events.zombie_irritated.connect(on_irritated)
	var zombie := ZombieScript.new()
	zombie.irritation.pending_kind = Brain.NoiseSource.PLAYER
	assert_true(not zombie.irritation.stimulate(Brain.Lure.NOISE), "první podnět = ostražitá")
	assert_true(not zombie.irritation.stimulate(Brain.Lure.NOISE), "stejný snímek se počítá jednou")
	zombie.irritation._stim_frame = -1
	assert_true(zombie.irritation.stimulate(Brain.Lure.LIGHT), "druhý podnět v okně = podrážděná")
	assert_true(zombie.is_irritated(), "is_irritated")
	Events.zombie_irritated.disconnect(on_irritated)
	zombie.free()
	assert_eq(got, [[1, &"player"], [2, &"light"]], "signály")


## Pravidla 17 a 19: návrat do WANDER nuluje úroveň i příznaky strhnutí; `lure_source` podráždění nemaže.
func test_wander_resets_irritation_and_pull_flags() -> void:
	var zombie := ZombieScript.new()
	zombie.state = Brain.State.INVESTIGATE
	zombie.lure_source = Brain.Lure.LIGHT
	zombie.irritation.level = 2
	zombie.irritation.timer = 5.0
	zombie.irritation.pull_used = true
	zombie.irritation.pulled_hop = true
	zombie._enter_state(Brain.State.SEARCH, Brain.State.INVESTIGATE, null)
	assert_eq(zombie.irritation.level, 2, "SEARCH úroveň drží")
	assert_eq(zombie.lure_source, Brain.Lure.LIGHT, "lure_source zůstává")
	zombie._enter_state(Brain.State.WANDER, Brain.State.SEARCH, null)
	assert_eq(zombie.irritation.level, 0, "WANDER = klid")
	assert_true(not zombie.irritation.pull_used and not zombie.irritation.pulled_hop, "nová honička")
	zombie.free()


## Pravidla 13, 18 a 22: strhnutá jde po zpoždění do INVESTIGATE s úrovní 2 a důvodem PULLED k cíli
## běžící, bez zaražení (signál pozornosti nevyšle), jediný projev STARTLE. Pak nestrhává (19).
func test_pull_lands_as_irritated_investigate() -> void:
	var alerts: Array = []
	var on_alert := func(_z: Node3D, source: StringName, _at: Vector3) -> void: alerts.append(source)
	Events.zombie_alerted.connect(on_alert)
	var zombie := ZombieScript.new()
	zombie.active = true
	zombie.state = Brain.State.WANDER
	var at := Vector3(4.0, 0.0, -3.0)
	# Mimo strom není navigace: stejný cíl `_set_target` přeskočí (cestu nehledá).
	zombie._has_target = true
	zombie._target_pos = at
	zombie.irritation.receive_pull(at, 0.4)
	assert_true(not zombie.irritation.can_be_pulled(), "čekající strhnutí se neopakuje")
	zombie.irritation.tick(0.3)
	assert_eq(zombie.state, Brain.State.WANDER, "před zpožděním beze změny")
	zombie.irritation.tick(0.2)
	Events.zombie_alerted.disconnect(on_alert)
	assert_eq(zombie.state, Brain.State.INVESTIGATE, "po zpoždění INVESTIGATE")
	assert_eq(zombie.last_reason, Brain.Reason.PULLED, "důvod PULLED")
	assert_true(zombie.is_irritated(), "úroveň 2")
	assert_true(zombie.irritation.pulled_hop, "strhnutá nestrhává")
	assert_vec_almost_eq(zombie.last_known, at, 0.0001, "cíl = kam míří běžící")
	assert_eq(zombie.body_cue(), Body.Cue.STARTLE, "projev STARTLE")
	assert_eq(alerts.size(), 0, "bez signálu pozornosti")
	zombie.free()


## Pravidlo 13: druhý podnět v INVESTIGATE stav nemění, ukončí zaražení, dá STARTLE a důvod IRRITATED.
func test_irritated_inside_investigate_startles_without_freeze() -> void:
	var zombie := ZombieScript.new()
	zombie.active = true
	zombie.state = Brain.State.INVESTIGATE
	var at := Vector3(-2.0, 0.0, 5.0)
	zombie._has_target = true
	zombie._target_pos = at
	zombie._alert_left = 0.2
	zombie.irritation.level = 2
	zombie.enter_irritated(at, Brain.Reason.IRRITATED)
	assert_eq(zombie.state, Brain.State.INVESTIGATE, "zůstává INVESTIGATE")
	assert_eq(zombie.last_reason, Brain.Reason.IRRITATED, "důvod IRRITATED")
	assert_almost_eq(zombie._alert_left, 0.0, 0.0001, "nezarazí se")
	assert_eq(zombie.body_cue(), Body.Cue.STARTLE, "projev STARTLE")
	assert_vec_almost_eq(zombie.last_known, at, 0.0001, "cíl na nový zdroj")
	zombie.free()
