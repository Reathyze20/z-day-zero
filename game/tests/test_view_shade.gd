extends "res://tests/test_case.gd"
## Ztmavení mimo pohled (docs/design/smysly.md, pravidla 28–30): tvar výřezu podle zorného pole.

const Shade := preload("res://scripts/player/view_shade.gd")
const View := preload("res://scripts/player/view_logic.gd")


func _params() -> Dictionary:
	return View.view_params(55.0, 100.0, 20.0, 10.0, 1.5)


func test_boundary_radius_follows_center_periphery_and_sense() -> void:
	var p := _params()
	assert_almost_eq(Shade.boundary_radius(0.0, p), 20.0, 0.001, "před hráčem dosah středu")
	assert_almost_eq(Shade.boundary_radius(40.0, p), 20.0, 0.001, "ještě ve středu")
	assert_almost_eq(Shade.boundary_radius(80.0, p), 10.0, 0.001, "bok = periferie")
	assert_almost_eq(Shade.boundary_radius(180.0, p), 1.5, 0.001, "za zády jen dotek")
	assert_almost_eq(Shade.boundary_radius(-80.0, p), 10.0, 0.001, "symetricky")


func test_boundary_radius_is_smooth_at_edges() -> void:
	var p := _params()
	var inside := Shade.boundary_radius(53.5, p)
	var edge := Shade.boundary_radius(55.0, p)
	var outside := Shade.boundary_radius(58.0, p)
	assert_true(inside > edge and edge >= outside, "plynulý pokles na hraně středu")
	assert_true(inside < 20.0 and inside > 15.0, "už před hranou začíná klesat, ne skokem")
	assert_almost_eq(edge, 10.0, 0.001, "na hraně středu už platí dosah periferie")
	assert_almost_eq(outside, 10.0, 0.001)


func test_boundary_radius_without_sense_is_zero_behind() -> void:
	var p := View.view_params(55.0, 100.0, 20.0, 10.0, 0.0)
	assert_almost_eq(Shade.boundary_radius(180.0, p), 0.0, 0.001)


func test_build_arrays_shape() -> void:
	var a := Shade.build_arrays(0.0, _params(), 3.0, 8, 40.0)
	var verts: PackedVector3Array = a["vertices"]
	var colors: PackedColorArray = a["colors"]
	var idx: PackedInt32Array = a["indices"]
	assert_eq(verts.size(), 24, "3 prstence po 8 úsecích")
	assert_eq(colors.size(), 24)
	assert_eq(idx.size(), 8 * 2 * 6, "dva pásy po 2 trojúhelnících na úsek")
	for i in idx:
		assert_true(i >= 0 and i < verts.size())
	assert_almost_eq(colors[0].a, 0.0, 0.0001, "vnitřní prstenec čirý")
	assert_almost_eq(colors[8].a, 1.0, 0.0001, "vnější prstenec plný")
	assert_almost_eq(colors[16].a, 1.0, 0.0001, "daleký prstenec plný")


func test_build_arrays_inner_ring_is_boundary_and_outer_is_soft_wider() -> void:
	var a := Shade.build_arrays(0.0, _params(), 3.0, 8, 40.0)
	var verts: PackedVector3Array = a["vertices"]
	# Úsek 0 míří na světový úhel 0 (do -Z), tedy přímo před hráčem při yaw 0.
	assert_almost_eq(Vector2(verts[0].x, verts[0].z).length(), 20.0, 0.01, "vnitřní hrana = dosah středu")
	assert_almost_eq(Vector2(verts[8].x, verts[8].z).length(), 23.0, 0.01, "vnější = hrana + soft")
	assert_almost_eq(Vector2(verts[16].x, verts[16].z).length(), 40.0, 0.01, "daleký prstenec")
	assert_true(verts[0].z < 0.0, "před hráčem při yaw 0 je -Z")


func test_build_arrays_rotates_with_view_yaw() -> void:
	var a := Shade.build_arrays(PI, _params(), 3.0, 8, 40.0)
	var verts: PackedVector3Array = a["vertices"]
	# Při yaw 180° míří střed do +Z; úsek 0 (světový úhel 0, do -Z) je teď za zády.
	assert_almost_eq(Vector2(verts[0].x, verts[0].z).length(), 1.5, 0.01, "za zády jen dotek")
	assert_almost_eq(Vector2(verts[4].x, verts[4].z).length(), 20.0, 0.01, "úsek 4 (do +Z) míří na pohled")


## Stín za překážkou (pravidlo 38): vnitřní okraj je menší z hranice pohledu a překážky, za lícem
## naroste do plna za `shadow_soft`, hranice pohledu si nechává svůj soft.
func test_build_rings_cut_at_obstacle() -> void:
	var angles := PackedFloat64Array([0.0, PI * 0.5, PI, PI * 1.5])
	var reach := PackedFloat64Array([5.0, 50.0, 0.8, 9.0])
	var a := Shade.build_rings(0.0, _params(), 3.0, angles, reach, 0.5, 40.0)
	var verts: PackedVector3Array = a["vertices"]
	assert_eq(verts.size(), 12)
	assert_eq((a["indices"] as PackedInt32Array).size(), 4 * 2 * 6)
	var r := func(i: int) -> float: return Vector2(verts[i].x, verts[i].z).length()
	assert_almost_eq(r.call(0), 5.0, 0.001, "před hráčem zeď v 5 m")
	assert_almost_eq(r.call(4), 5.5, 0.001, "plný stín 0,5 m za lícem")
	assert_almost_eq(r.call(1), 10.0, 0.001, "do boku volno: hranice periferie")
	assert_almost_eq(r.call(5), 13.0, 0.001, "a její soft")
	assert_almost_eq(r.call(2), 0.8, 0.001, "za zády zeď blíž než dotek")
	assert_almost_eq(r.call(3), 9.0, 0.001, "zeď těsně před hranicí periferie")
	assert_almost_eq(r.call(7), 9.5, 0.001, "soft stínu, ne pohledu (nesmí prosvítat za zeď)")
	assert_true(verts[1].x < 0.0, "směr π/2 míří na -X")
	assert_almost_eq(r.call(8), 40.0, 0.001, "daleký prstenec")
