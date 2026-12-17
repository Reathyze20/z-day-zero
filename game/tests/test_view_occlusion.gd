extends "res://tests/test_case.gd"
## Zakrytí výhledu překážkami (docs/design/smysly.md, pravidla 37–41): půdorysy tvarů, hrany čelem k oku,
## poloměr výhledu ve směru, zakrytí bodu a shoda stínu se zakrytím postav.

const Occ := preload("res://scripts/player/view_occlusion.gd")


func _box(center: Vector2, size: Vector2) -> PackedVector2Array:
	var h := size * 0.5
	return PackedVector2Array([center + Vector2(-h.x, -h.y), center + Vector2(h.x, -h.y),
		center + Vector2(h.x, h.y), center + Vector2(-h.x, h.y)])


func test_footprint_of_box_is_its_ground_rectangle() -> void:
	var xf := Transform3D(Basis.IDENTITY, Vector3(3.0, 1.5, -2.0))
	var poly := Occ.footprint(Occ.box_corners(Vector3(2.0, 3.0, 4.0)), xf)
	assert_eq(poly.size(), 4, "čtyři rohy: %s" % poly)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in poly:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	assert_almost_eq(lo.x, 2.0, 0.0001)
	assert_almost_eq(hi.x, 4.0, 0.0001)
	assert_almost_eq(lo.y, -4.0, 0.0001, "osa Z je druhá složka")
	assert_almost_eq(hi.y, 0.0, 0.0001)


func test_footprint_of_rotated_box_turns_with_it() -> void:
	var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(45.0)), Vector3.ZERO)
	var poly := Occ.footprint(Occ.box_corners(Vector3(2.0, 1.0, 2.0)), xf)
	assert_eq(poly.size(), 4)
	var far := 0.0
	for p in poly:
		far = maxf(far, absf(p.x))
	assert_almost_eq(far, sqrt(2.0), 0.0001, "kosočtverec: roh na ose")


## Tvar zakryje výhled, jen když svisle sahá přes výšku očí (jako dřívější paprsek v 1 m).
func test_spans_height_only_across_eye_level() -> void:
	var corners := Occ.box_corners(Vector3(1.0, 1.5, 1.0))
	assert_true(Occ.spans_height(corners, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.75, 0.0)), 1.0), "auto 1,5 m")
	assert_true(not Occ.spans_height(corners, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.3, 0.0)), 1.1),
		"nízký kus pod očima")
	assert_true(not Occ.spans_height(corners, Transform3D(Basis.IDENTITY, Vector3(0.0, 3.0, 0.0)), 1.0), "nad hlavou")


## Hrany čelem k oku (relativně k oku, po dvojicích): u boxu před hráčem jen přivrácené strany.
func test_front_edges_face_the_eye() -> void:
	var box := _box(Vector2(0.0, -5.0), Vector2(2.0, 2.0))
	var edges := Occ.front_edges(Vector2(0.0, 0.0), [box], 20.0)
	assert_eq(edges.size(), 2, "přímo před boxem jen jedna strana: %s" % edges)
	for p in edges:
		assert_almost_eq(p.y, -4.0, 0.0001, "bližší strana boxu")
	var diag := Occ.front_edges(Vector2(3.0, 0.0), [box], 20.0)
	assert_eq(diag.size(), 4, "šikmo dvě strany")
	var shifted := Occ.front_edges(Vector2(10.0, 0.0), [box], 20.0)
	assert_true(shifted[0].x < 0.0, "hrany jsou relativně k oku")


func test_front_edges_skip_far_and_enclosing_shapes() -> void:
	var far := _box(Vector2(0.0, -30.0), Vector2(2.0, 2.0))
	assert_eq(Occ.front_edges(Vector2.ZERO, [far], 20.0).size(), 0, "mimo dosah")
	var around := _box(Vector2.ZERO, Vector2(2.0, 2.0))
	assert_eq(Occ.front_edges(Vector2.ZERO, [around], 20.0).size(), 0, "oko uvnitř tvaru: tvar se nepočítá")
	var wall := _box(Vector2(0.0, -21.0), Vector2(60.0, 1.0))
	assert_eq(Occ.front_edges(Vector2.ZERO, [wall], 21.0).size(), 2, "dlouhá zeď: rozhoduje nejbližší bod hrany")


## Směr 0 míří na -Z (jako `view_yaw`), úhel roste k -X.
func test_angle_convention_matches_view_yaw() -> void:
	assert_almost_eq(Occ.angle_of(Vector2(0.0, -1.0)), 0.0, 0.0001)
	assert_almost_eq(Occ.angle_of(Vector2(-1.0, 0.0)), PI * 0.5, 0.0001)
	assert_almost_eq(Occ.angle_of(Vector2(1.0, 0.0)), PI * 1.5, 0.0001, "vždy 0 až 2π")
	var d := Occ.dir_of(PI * 0.5)
	assert_almost_eq(d.x, -1.0, 0.0001)
	assert_almost_eq(d.y, 0.0, 0.0001)


## Směry plochy: rovnoměrné a navíc těsně vedle každého konce hrany, seřazené.
func test_sample_angles_add_corners_sorted() -> void:
	var plain := Occ.sample_angles(8, PackedVector2Array())
	assert_eq(plain.size(), 8)
	assert_almost_eq(plain[2], TAU * 2.0 / 8.0, 0.000001)
	var edges := PackedVector2Array([Vector2(-1.0, -4.0), Vector2(1.0, -4.0)])
	var a := Occ.sample_angles(8, edges)
	assert_eq(a.size(), 12, "dva konce × 2 směry navíc")
	for i in range(1, a.size()):
		assert_true(a[i] >= a[i - 1], "seřazené")
	var corner := Occ.angle_of(Vector2(1.0, -4.0))
	assert_true(a.has(wrapf(corner - Occ.CORNER_EPS, 0.0, TAU)) and a.has(wrapf(corner + Occ.CORNER_EPS, 0.0, TAU)),
		"přes nulu se zabalí do 0 až 2π")
	# Společný roh dvou navazujících hran je spojitý: stačí jeden směr přesně na něm.
	var chain := PackedVector2Array([Vector2(-1.0, -4.0), Vector2(1.0, -4.0), Vector2(1.0, -4.0), Vector2(1.0, -6.0)])
	var c := Occ.sample_angles(8, chain)
	assert_eq(c.size(), 8 + 2 + 1 + 2, "společný roh jen jednou")
	assert_true(c.has(Occ.angle_of(Vector2(1.0, -4.0))), "přesně na společném rohu")


## Poloměr výhledu ve směru: volno = `far`, jinak vzdálenost k přivrácené hraně.
func test_profile_hits_nearest_edge() -> void:
	var near := _box(Vector2(0.0, -5.0), Vector2(2.0, 2.0))
	var behind := _box(Vector2(0.0, -10.0), Vector2(8.0, 2.0))
	var edges := Occ.front_edges(Vector2.ZERO, [behind, near], 20.0)
	assert_almost_eq(_ray(edges, 0.0), 4.0, 0.0001, "rovně: bližší box")
	assert_almost_eq(_ray(edges, Occ.angle_of(Vector2(3.0, -9.0))), Vector2(3.0, -9.0).length(), 0.0001,
		"vedle bližšího boxu: zadní")
	assert_almost_eq(_ray(edges, PI * 0.5), 50.0, 0.0001, "do boku volno")
	assert_almost_eq(_ray(edges, Occ.angle_of(Vector2(0.5, -4.0))), Vector2(0.5, -4.0).length(), 0.0001, "šikmo na líc")


## Poloměr v jediném směru (profil chce seřazené směry).
func _ray(edges: PackedVector2Array, angle: float) -> float:
	return Occ.profile(PackedFloat64Array([angle]), edges, 50.0)[0]


func test_profile_handles_edge_across_zero_angle() -> void:
	# Hrana přímo před hráčem leží přes směr 0 (= 2π): obě strany se musí najít.
	var edges := Occ.front_edges(Vector2.ZERO, [_box(Vector2(0.0, -3.0), Vector2(4.0, 1.0))], 20.0)
	var angles := PackedFloat64Array([0.0, 0.1, TAU - 0.1])
	var d := Occ.profile(angles, edges, 50.0)
	assert_almost_eq(d[0], 2.5, 0.0001)
	assert_almost_eq(d[1], 2.5 / cos(0.1), 0.0001)
	assert_almost_eq(d[2], 2.5 / cos(0.1), 0.0001)


## Zakrytí bodu (pravidlo 39): úsečka oko–cíl protne přivrácenou hranu.
func test_blocked_behind_wall_not_beside() -> void:
	var edges := Occ.front_edges(Vector2.ZERO, [_box(Vector2(0.0, -5.0), Vector2(2.0, 2.0))], 20.0)
	assert_true(Occ.blocked(Vector2(0.0, -8.0), edges), "za boxem")
	assert_true(Occ.blocked(Vector2(0.9, -12.0), edges), "za rohem boxu")
	assert_true(not Occ.blocked(Vector2(0.0, -3.0), edges), "před boxem")
	assert_true(not Occ.blocked(Vector2(2.5, -8.0), edges), "vedle boxu")
	assert_true(not Occ.blocked(Vector2(0.0, 8.0), edges), "za zády")
	assert_true(Occ.blocked(Vector2(0.2, -5.0), edges), "uvnitř tvaru")


## Jeden zdroj pravdy: bod je zakrytý právě tehdy, když leží dál než poloměr výhledu v jeho směru.
func test_blocked_agrees_with_profile_on_grid() -> void:
	var polys := [_box(Vector2(0.0, -5.0), Vector2(2.0, 2.0)), _box(Vector2(4.0, 2.0), Vector2(1.0, 4.4)),
		_box(Vector2(-6.0, -1.0), Vector2(0.4, 12.0))]
	var origin := Vector2(0.3, 0.2)
	var edges := Occ.front_edges(origin, polys, 25.0)
	var mismatches := 0
	var hidden := 0
	for x in range(-12, 13):
		for z in range(-12, 13):
			var rel := Vector2(float(x) + 0.37, float(z) + 0.21) - origin
			var blocked := Occ.blocked(rel, edges)
			var reach := Occ.profile(PackedFloat64Array([Occ.angle_of(rel)]), edges, 50.0)[0]
			if blocked:
				hidden += 1
			if blocked != (rel.length() > reach):
				mismatches += 1
	assert_eq(mismatches, 0, "stín a zakrytí říkají totéž")
	assert_true(hidden > 40, "něco je opravdu zakryté: %d" % hidden)
