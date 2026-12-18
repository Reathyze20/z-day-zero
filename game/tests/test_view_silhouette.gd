extends "res://tests/test_case.gd"
## Režim viditelnosti a silueta (docs/design/zivy_svet.md, pravidla 29–32).

const Sil := preload("res://scripts/player/view_silhouette.gd")


func test_look_mode_zero_keeps_field_of_view() -> void:
	assert_eq(Sil.look(0, 1.0, false, false), Sil.Look.NORMAL, "vidět: normálně")
	assert_eq(Sil.look(0, 0.4, false, false), Sil.Look.NORMAL, "mizí: průhledná, ne silueta")
	assert_eq(Sil.look(0, 0.0, false, false), Sil.Look.HIDDEN, "mimo pole: skrytá")


func test_look_mode_one_draws_silhouette_outside_field() -> void:
	assert_eq(Sil.look(1, 1.0, false, false), Sil.Look.NORMAL, "v zorném poli: normálně")
	assert_eq(Sil.look(1, 0.5, false, false), Sil.Look.SILHOUETTE, "opouští pole: hned silueta")
	assert_eq(Sil.look(1, 0.0, false, false), Sil.Look.SILHOUETTE, "mimo pole: silueta, ne skrytí")


func test_look_mode_one_keeps_buildings_hidden() -> void:
	assert_eq(Sil.look(1, 0.0, true, false), Sil.Look.HIDDEN, "průhled budov skrývá i v režimu 1")
	assert_eq(Sil.look(1, 0.5, true, false), Sil.Look.NORMAL, "pod krytem mizí jako v režimu 0")


func test_look_ghost_mode_is_unchanged() -> void:
	assert_eq(Sil.look(1, 0.0, false, true), Sil.Look.NORMAL, "F3 ukazuje ducha, ne siluetu")
	assert_eq(Sil.look(0, 0.0, false, true), Sil.Look.NORMAL)


func test_color_is_grey_and_never_black() -> void:
	var c := Sil.color(0.2, 0.6)
	assert_almost_eq(c.r, 0.2, 0.0001)
	assert_almost_eq(c.g, 0.2, 0.0001)
	assert_almost_eq(c.b, 0.2, 0.0001)
	assert_almost_eq(c.a, 0.6, 0.0001)
	assert_true(Sil.color(0.0, 0.6).r >= Sil.MIN_LUMA, "jas nikdy pod 0,1 (pravidlo 30)")
	assert_almost_eq(Sil.color(0.9, 0.6).r, Sil.MAX_LUMA, 0.0001, "jas nad rozsah se ořízne")
	assert_almost_eq(Sil.color(0.2, 0.0).a, Sil.MIN_ALPHA, 0.0001, "silueta nikdy nezmizí")
	assert_almost_eq(Sil.color(0.2, 2.0).a, 1.0, 0.0001)


func test_dress_and_undress_restore_material() -> void:
	var own := StandardMaterial3D.new()
	var flash := StandardMaterial3D.new()
	var a := MeshInstance3D.new()
	a.material_override = own
	a.material_overlay = flash
	a.transparency = 0.4
	var b := MeshInstance3D.new()
	var saved: Dictionary = {}
	var mat := Sil.material(null, 0.2, 0.6)
	Sil.dress([a, b], saved, mat)
	assert_true(a.material_override == mat and b.material_override == mat, "jednobarevný materiál na všem")
	assert_true(a.material_overlay == null, "bez záblesku zásahu")
	assert_almost_eq(a.transparency, 0.0, 0.0001, "průhlednost nese materiál")
	Sil.dress([a, b], saved, mat)
	Sil.undress(saved)
	assert_true(a.material_override == own, "vlastní materiál zpět i po dvojím oblečení")
	assert_true(b.material_override == null)
	assert_true(saved.is_empty())
	a.free()
	b.free()
