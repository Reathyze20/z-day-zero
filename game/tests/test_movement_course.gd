extends "res://tests/test_case.gd"
## Hřiště pohybu (Tělo a útěk, pravidlo 76): rozložení překážek bez zombií.

const Course := preload("res://scripts/level/movement_course.gd")
const Vault := preload("res://scripts/level/vault_logic.gd")
const Scenarios := preload("res://scripts/debug/scenarios.gd")


## Kvádr ve formátu arény [střed X, střed Z, šířka X, hloubka Z, výška] → velikost.
func _size(b: Array) -> Vector3:
	return Vector3(float(b[2]), float(b[4]), float(b[3]))


func test_course_has_pillars_cars_fence_and_slalom_from_spec() -> void:
	assert_eq(Course.PILLARS.size(), 2, "sloup 1 × 1 a 2 × 2")
	assert_vec_almost_eq(_size(Course.PILLARS[0]) * Vector3(1, 0, 1), Vector3(1, 0, 1), 0.001)
	assert_vec_almost_eq(_size(Course.PILLARS[1]) * Vector3(1, 0, 1), Vector3(2, 0, 2), 0.001)
	assert_eq(Course.CARS.size(), 3, "řada tří aut")
	for i in range(1, Course.CARS.size()):
		var a: Array = Course.CARS[i - 1]
		var b: Array = Course.CARS[i]
		var gap := absf(float(b[0]) - float(a[0])) - (float(a[2]) + float(b[2])) * 0.5
		assert_true(gap >= 1.2, "mezera mezi auty %d a %d je průchozí (%.2f m)" % [i - 1, i, gap])
	assert_true(Vault.is_vaultable_size(_size(Course.FENCE)), "plot jde přeskočit")
	assert_eq(Course.SLALOM.size(), 5, "slalom z pěti sloupků")
	for i in range(1, Course.SLALOM.size()):
		var d := Vector2(float(Course.SLALOM[i][0]) - float(Course.SLALOM[i - 1][0]),
			float(Course.SLALOM[i][1]) - float(Course.SLALOM[i - 1][1])).length()
		assert_almost_eq(d, 3.0, 0.001, "sloupky slalomu po 3 m")


func test_straight_has_a_line_every_metre_for_thirty_metres() -> void:
	var lines: Array[Vector3] = Course.line_positions()
	assert_eq(lines.size(), 31, "čáry na 0 až 30 m")
	for i in lines.size():
		assert_almost_eq(lines[i].x - lines[0].x, float(i), 0.001, "čára %d je po metru" % i)
		assert_almost_eq(lines[i].z, lines[0].z, 0.001, "rovinka je rovná")
	assert_true(absf(lines[0].x) < Course.HALF and absf(lines[-1].x) < Course.HALF, "rovinka se vejde")


func test_blocks_do_not_overlap_and_start_and_straight_are_free() -> void:
	var blocks: Array = Course.blocks()
	assert_eq(blocks.size(), 2 + 3 + 1 + 5, "sloupy, auta, plot a slalom")
	for i in blocks.size():
		var a: Array = blocks[i]
		assert_true(absf(float(a[0])) + float(a[2]) * 0.5 < Course.HALF - 1.0
			and absf(float(a[1])) + float(a[3]) * 0.5 < Course.HALF - 1.0, "kvádr %d je uvnitř" % i)
		for j in range(i + 1, blocks.size()):
			var b: Array = blocks[j]
			var apart := absf(float(a[0]) - float(b[0])) >= (float(a[2]) + float(b[2])) * 0.5 + 1.0 \
				or absf(float(a[1]) - float(b[1])) >= (float(a[3]) + float(b[3])) * 0.5 + 1.0
			assert_true(apart, "kvádry %d a %d mají mezi sebou aspoň 1 m" % [i, j])
	assert_true(Scenarios.is_walkable(Course.START, blocks, Course.HALF, 0.6), "start je volný")
	for p in Course.line_positions():
		assert_true(Scenarios.is_walkable(p, blocks, Course.HALF, 1.5), "rovinka bez překážek")
