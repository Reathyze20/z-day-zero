extends "res://tests/test_case.gd"
## Police doma (docs/design/zivost_z_knih.md, bod 5 / pravidla 16-20), greybox.

const Stash := preload("res://scripts/home/stash_logic.gd")


func test_slot_pos_lays_slots_in_centered_grid() -> void:
	var origin := Vector3(10.0, 0.0, 20.0)
	var dims := Vector3(6.0, 0.0, 2.0)
	# 24 slotů po 6 sloupcích = 4 řady; šířka 6 m, hloubka 2 m.
	var first := Stash.slot_pos(0, 24, origin, dims)
	var last := Stash.slot_pos(23, 24, origin, dims)
	assert_almost_eq(first.x, 10.0 - 2.5, 0.0001, "první slot vlevo (sloupec 0 z 6, střed buňky)")
	assert_almost_eq(last.x, 10.0 + 2.5, 0.0001, "poslední vpravo")
	assert_true(first.z < last.z, "další řady dál")
	assert_almost_eq((first.z + last.z) * 0.5, 20.0, 0.0001, "mřížka je vystředěná")
	assert_almost_eq(first.y, 0.0, 0.0001, "výška z originu")


func test_next_free_returns_first_empty_slot_or_minus_one() -> void:
	var occ: Array = []
	assert_eq(Stash.next_free(occ, 3), 0, "prázdná police")
	occ = [true, false, true]
	assert_eq(Stash.next_free(occ, 3), 1, "uvolněná mezera se použije")
	occ = [true, true, true]
	assert_eq(Stash.next_free(occ, 3), -1, "plno")
	occ = [true]
	assert_eq(Stash.next_free(occ, 3), 1, "krátké pole = zbytek volný")


func test_near_home_is_flat_distance_within_radius() -> void:
	var home := Vector3(0.0, 0.0, 0.0)
	assert_true(Stash.near_home(Vector3(3.0, 5.0, 4.0), home, 5.0), "výška se ignoruje, 5 m je v dosahu")
	assert_true(not Stash.near_home(Vector3(3.1, 0.0, 4.0), home, 5.0), "dál než poloměr")
	assert_true(not Stash.near_home(Vector3.ZERO, Vector3.INF, 5.0), "bez domova nikdy")


func test_overflow_counts_items_beyond_slots() -> void:
	assert_eq(Stash.overflow(10, 24), 0, "vejde se")
	assert_eq(Stash.overflow(30, 24), 6, "zbytek jen v počtu")
