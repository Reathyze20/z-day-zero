extends "res://tests/test_case.gd"

const Ft := preload("res://scripts/neighbour/first_turn_logic.gd")

const ROUTE := [Vector2(0, 0), Vector2(10, 0), Vector2(10, 30)]


func _route() -> PackedVector2Array:
	return PackedVector2Array(ROUTE)


func test_point_on_route_by_fraction() -> void:
	# Trasa má 40 m: polovina je 20 m, tedy 10 m za zlomem na druhém úseku.
	var p := Ft.point_on_route(_route(), 0.5)
	assert_almost_eq(p["dist"], 20.0)
	assert_true((p["pos"] as Vector2).is_equal_approx(Vector2(10, 10)), "bod na druhém úseku")
	assert_true((p["dir"] as Vector2).is_equal_approx(Vector2(0, 1)), "směr úseku")


func test_point_on_route_clamps() -> void:
	assert_almost_eq(Ft.point_on_route(_route(), 0.0)["dist"], 0.0)
	assert_almost_eq(Ft.point_on_route(_route(), 2.0)["dist"], 40.0, 0.0001, "za koncem se zastaví")
	assert_true((Ft.point_on_route(PackedVector2Array(), 0.5)["pos"] as Vector2) == Vector2.ZERO, "prázdná trasa")


func test_start_needs_nervous_zone() -> void:
	# Spouštěč 0.0.3c sám nestačí: klidná zóna proměnu nespustí (pravidlo 34).
	assert_true(not Ft.should_start(false, true, 0.0, 240.0, true), "klid + spouštěč")
	assert_true(Ft.should_start(true, true, 0.0, 240.0, true), "nervozita + spouštěč")
	assert_true(not Ft.should_start(true, false, 10.0, 240.0, true), "nervozita bez spouštěče, pojistka ještě ne")


func test_fuse_after_timeout_only_out_of_view() -> void:
	# Pojistka (pravidlo 35): po `timeout` od nervozity, ale jen mimo dohled; před ním ne.
	assert_true(not Ft.should_start(true, false, 239.0, 240.0, false), "ještě před pojistkou")
	assert_true(Ft.should_start(true, false, 240.0, 240.0, false), "pojistka mimo dohled")
	assert_true(not Ft.should_start(true, false, 300.0, 240.0, true), "v záběru čeká, až zmizí")
	assert_true(not Ft.should_start(false, false, 900.0, 240.0, false), "bez nervozity nikdy")


func test_biter_candidates_lie_on_route_on_both_sides() -> void:
	# Soused je 20 m od startu trasy dlouhé 40 m; odstup 15 m dá body 5 m a 35 m od startu.
	var c := Ft.biter_candidates(_route(), 20.0, PackedFloat32Array([15.0]))
	assert_eq(c.size(), 2)
	assert_true(c[0].is_equal_approx(Vector2(5, 0)), "před sousedem")
	assert_true(c[1].is_equal_approx(Vector2(10, 25)), "za sousedem")
	# Odstup mimo trasu se vynechá.
	assert_eq(Ft.biter_candidates(_route(), 20.0, PackedFloat32Array([25.0])).size(), 0)


func test_pick_unseen_prefers_first_hidden_else_last() -> void:
	assert_eq(Ft.pick_unseen([true, false, false]), 1)
	assert_eq(Ft.pick_unseen([true, true]), 1, "všude vidět: nejvzdálenější")
	assert_eq(Ft.pick_unseen([]), -1)
