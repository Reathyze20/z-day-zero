extends "res://tests/test_case.gd"
## Závěs na okně (0.0.9b, proud_a_voda.md pravidla 31–38).

const Curtain := preload("res://scripts/building/curtain_logic.gd")
const Diff := preload("res://scripts/building/building_diff.gd")


func test_press_kind_covers_open_and_uncovers_closed() -> void:
	assert_eq(Curtain.press_kind(false), Curtain.Press.COVER)
	assert_eq(Curtain.press_kind(true), Curtain.Press.UNCOVER)


func test_cover_completes_after_cover_time_while_held_and_still() -> void:
	var r := {"progress": 0.0, "cancelled": false, "done": false}
	for i in 13:
		r = Curtain.cover_step(float(r["progress"]), true, false, 0.1, 1.5)
		assert_true(not bool(r["done"]), "ještě ne")
	for i in 3:
		r = Curtain.cover_step(float(r["progress"]), true, false, 0.1, 1.5)
	assert_true(bool(r["done"]), "po 1,5 s hotovo")


func test_release_or_move_cancels_cover() -> void:
	assert_true(bool(Curtain.cover_step(0.5, false, false, 0.1, 1.5)["cancelled"]), "puštění")
	var r := Curtain.cover_step(0.5, true, true, 0.1, 1.5)
	assert_true(bool(r["cancelled"]), "pohyb")
	assert_almost_eq(float(r["progress"]), 0.0)


func test_uncover_step_counts_down_to_zero() -> void:
	assert_almost_eq(Curtain.uncover_step(0.2, 0.05), 0.15)
	assert_almost_eq(Curtain.uncover_step(0.05, 0.1), 0.0)


func test_covered_window_lets_no_light_out_and_blocks_sight() -> void:
	assert_true(Curtain.lets_light_out(true, false))
	assert_true(not Curtain.lets_light_out(true, true))
	assert_true(Curtain.blocks_sight(true) and not Curtain.blocks_sight(false))


func test_not_offered_on_boarded_window() -> void:
	assert_true(Curtain.offered(false))
	assert_true(not Curtain.offered(true))


func test_diff_remembers_curtain_through_dict() -> void:
	var diff := Diff.new()
	diff.record_curtain("b1/w0", true)
	assert_true(diff.curtain("b1/w0"))
	assert_true(not diff.curtain("b1/w1"), "neznámé okno je odkryté")
	var copy := Diff.new()
	copy.from_dict(diff.to_dict())
	assert_true(copy.curtain("b1/w0"))
