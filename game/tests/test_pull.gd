extends "res://tests/test_case.gd"
## Strhnutí nejbližší sousedky (docs/design/zivy_svet.md, C, pravidla 18, 19, 22). Výchozí hodnoty:
## dosah 8 m, rychlost aspoň 3,5 m/s, zpoždění 0,3–0,6 s.

const Pull := preload("res://scripts/zombie/pull_logic.gd")
const Brain := preload("res://scripts/zombie/zombie_brain.gd")

const RADIUS: float = 8.0
const MIN_SPEED: float = 3.5


func test_only_running_chaser_can_pull_once() -> void:
	assert_true(Pull.can_pull(true, 4.0, MIN_SPEED, RADIUS, false, false), "běží v CHASE")
	assert_true(not Pull.can_pull(false, 4.0, MIN_SPEED, RADIUS, false, false), "jen v CHASE")
	assert_true(not Pull.can_pull(true, 3.0, MIN_SPEED, RADIUS, false, false), "pomalá nestrhává")
	assert_true(not Pull.can_pull(true, 4.0, MIN_SPEED, RADIUS, true, false), "za honičku nejvýš jednou")
	assert_true(not Pull.can_pull(true, 4.0, MIN_SPEED, 0.0, false, false), "dosah 0 = vypnuto")


## Mez (pravidla 19 a 22): řetěz strhnutí má délku 1. Strhnutá nestrhává, ani když sama běží v CHASE.
func test_pull_chain_is_one_hop() -> void:
	var a_used := false
	var b_hop := false
	assert_true(Pull.can_pull(true, 4.5, MIN_SPEED, RADIUS, a_used, false), "A strhne B")
	a_used = true
	b_hop = true
	assert_true(not Pull.can_pull(true, 4.5, MIN_SPEED, RADIUS, false, b_hop), "B (strhnutá) v CHASE nestrhne C")
	assert_true(not Pull.can_pull(true, 4.5, MIN_SPEED, RADIUS, a_used, false), "A podruhé nestrhne")


func test_only_calm_states_can_be_pulled() -> void:
	assert_true(Pull.can_be_pulled(Brain.State.WANDER))
	assert_true(Pull.can_be_pulled(Brain.State.INVESTIGATE))
	assert_true(Pull.can_be_pulled(Brain.State.SEARCH))
	assert_true(not Pull.can_be_pulled(Brain.State.CHASE))
	assert_true(not Pull.can_be_pulled(Brain.State.ATTACK))
	assert_true(not Pull.can_be_pulled(Brain.State.FEEDING))


func test_pick_nearest_in_radius_with_view() -> void:
	var at := PackedVector3Array([Vector3(6, 0, 0), Vector3(0, 0, 3), Vector3(9, 0, 0), Vector3(0, 5, 2)])
	var all_view := func(_i: int) -> bool: return true
	assert_eq(Pull.pick_pull(Vector3.ZERO, at, RADIUS, all_view), 3, "nejbližší vodorovně (výška se nepočítá)")
	var blocked := func(i: int) -> bool: return i != 3 and i != 1
	assert_eq(Pull.pick_pull(Vector3.ZERO, at, RADIUS, blocked), 0, "bez výhledu se přeskočí, 9 m je mimo dosah")
	var none := func(_i: int) -> bool: return false
	assert_eq(Pull.pick_pull(Vector3.ZERO, at, RADIUS, none), -1, "nikdo s výhledem")
	assert_eq(Pull.pick_pull(Vector3.ZERO, PackedVector3Array(), RADIUS, all_view), -1, "nikdo kolem")


func test_pick_checks_view_lazily_nearest_first() -> void:
	var at := PackedVector3Array([Vector3(7, 0, 0), Vector3(2, 0, 0), Vector3(4, 0, 0)])
	var asked: Array[int] = []
	var view := func(i: int) -> bool:
		asked.append(i)
		return i == 2
	assert_eq(Pull.pick_pull(Vector3.ZERO, at, RADIUS, view), 2)
	assert_eq(asked, [1, 2] as Array[int], "paprsek jen pro bližší, ne pro všechny")


func test_delay_between_min_and_max() -> void:
	assert_almost_eq(Pull.delay(0.3, 0.6, 0.0), 0.3, 0.0001)
	assert_almost_eq(Pull.delay(0.3, 0.6, 1.0), 0.6, 0.0001)
	assert_almost_eq(Pull.delay(0.3, 0.6, 0.5), 0.45, 0.0001)
	assert_almost_eq(Pull.delay(0.6, 0.3, 0.0), 0.3, 0.0001, "prohozené meze z panelu")
