extends "res://tests/test_case.gd"
## Díly stavby interiéru z plánu (docs/design/interiery.md, pravidla 11, 23, 28).

const Plan := preload("res://scripts/building/building_plan.gd")
const Build := preload("res://scripts/building/building_build.gd")


static func _box(w: float, h: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h), Vector2(0, h)])


func test_wall_pieces_around_door() -> void:
	var p := Build.wall_pieces(4.0, [{"from": 1.0, "to": 2.0, "bottom": 0.0, "top": 2.1}], 2.8)
	assert_eq(p.size(), 3, "vlevo, nad dveřmi, vpravo")
	assert_almost_eq(float(p[0]["from"]), -0.1, 0.001, "roh zavřený o půl tloušťky")
	assert_almost_eq(float(p[1]["bottom"]), 2.1, 0.001, "nadpraží")
	assert_almost_eq(float(p[2]["to"]), 4.1, 0.001, "konec zavřený")


func test_wall_pieces_around_window() -> void:
	var p := Build.wall_pieces(3.0, [{"from": 1.0, "to": 2.0, "bottom": 0.9, "top": 2.1}], 2.8)
	assert_eq(p.size(), 4, "vlevo, parapet, nadpraží, vpravo")


func test_subtract_rect() -> void:
	var out := Build.subtract(Rect2(0, 0, 4, 4), Rect2(1, 1, 2, 2))
	var area := 0.0
	for r in out:
		area += r.get_area()
	assert_almost_eq(area, 12.0, 0.001, "zbytek bez díry")
	assert_eq(Build.subtract(Rect2(0, 0, 1, 1), Rect2(5, 5, 1, 1)).size(), 1, "bez průniku beze změny")


func test_nav_avoids_ramp_and_hole() -> void:
	var plan := Plan.make(_box(12.0, 9.0), 3, [[Vector2(6, 9), Vector2(0, 1)]], "bytovy_dum_maly", 5, "b")
	for f in 3:
		var parts := Plan.stair_parts(plan["stairs"], f, 3)
		for r in Build.nav_rects(plan, f):
			for key in ["ramp", "hole"]:
				var b: Rect2 = parts[key]
				if b.has_area():
					assert_true(not r.intersection(b).has_area(), "patro %d: navigace mimo %s" % [f, key])


func test_ramp_quad_joins_floors() -> void:
	var plan := Plan.make(_box(12.0, 9.0), 2, [[Vector2(6, 9), Vector2(0, 1)]], "rodinny_dum", 5, "b")
	var q := Build.ramp_quad(plan, 0)
	assert_eq(q.size(), 4, "rampa z přízemí")
	assert_almost_eq(q[0].y, 0.0, 0.001, "dole na podlaze")
	assert_almost_eq(q[2].y, 3.0, 0.001, "nahoře v patře")
	assert_eq(Build.ramp_quad(plan, 1).size(), 0, "z posledního patra nevede")
	# Dolní hrana leží na okraji navigace podesty patra 0, horní na okraji podesty patra 1.
	assert_true(_edge_touches(Build.nav_rects(plan, 0), Vector2(q[0].x, q[0].z), Vector2(q[1].x, q[1].z)),
		"dole navazuje")
	assert_true(_edge_touches(Build.nav_rects(plan, 1), Vector2(q[2].x, q[2].z), Vector2(q[3].x, q[3].z)),
		"nahoře navazuje")


func test_slab_has_hole_only_above_ramp() -> void:
	var plan := Plan.make(_box(12.0, 9.0), 2, [[Vector2(6, 9), Vector2(0, 1)]], "rodinny_dum", 5, "b")
	var full := 0.0
	for r: Dictionary in plan["rooms"]:
		full += (r["rect"] as Rect2).get_area()
	var s1 := 0.0
	for r in Build.slab_rects(plan, 1):
		s1 += r.get_area()
	var hole: Rect2 = Plan.stair_parts(plan["stairs"], 1, 2)["hole"]
	assert_almost_eq(s1, full - hole.get_area(), 0.01, "podlaha patra bez díry")
	var roof := 0.0
	for r in Build.slab_rects(plan, 2):
		roof += r.get_area()
	assert_almost_eq(roof, full, 0.01, "střecha celá")


func test_door_strip_connects_room_navs() -> void:
	var door := {"a": Vector2(4.5, 3.0), "b": Vector2(5.5, 3.0), "normal": Vector2(0, 1)}
	var s := Build.door_strip(door)
	assert_almost_eq(s.size.x, 0.3, 0.001, "1 m bez 2 × 0,35")
	assert_almost_eq(s.position.y, 3.0 - Build.NAV_INSET, 0.001, "od navigace jedné místnosti")
	assert_almost_eq(s.end.y, 3.0 + Build.NAV_INSET, 0.001, "k navigaci druhé")


func test_rails_on_upper_floor() -> void:
	var plan := Plan.make(_box(12.0, 9.0), 3, [[Vector2(6, 9), Vector2(0, 1)]], "bytovy_dum_maly", 5, "b")
	assert_true(Build.rails(plan, 1).size() >= 2, "mezi pruhy a u srázu díry")


static func _edge_touches(rects: Array[Rect2], a: Vector2, b: Vector2) -> bool:
	for r in rects:
		var g := r.grow(0.01)
		if g.has_point(a) and g.has_point(b):
			return true
	return false


func test_build_steps_split_floor_into_walls_and_doors() -> void:
	var plan := Plan.make(_box(12.0, 9.0), 2, [[Vector2(6, 9), Vector2(0, 1)]], "rodinny_dum", 5, "b")
	var steps := Build.build_steps(plan)
	var walls := 0
	var doors := 0
	for s in steps:
		if s.x == Build.Step.WALL:
			walls += 1
		elif s.x == Build.Step.DOOR:
			doors += 1
	var solid := 0
	for w: Dictionary in plan["walls"]:
		if int(w["kind"]) == Plan.WallKind.SOLID:
			solid += 1
	assert_eq(walls, ((plan["walls"] as Array).size() - solid) * 2, "každá zeď v každém patře je vlastní krok")
	assert_eq(doors, Plan.doors_on_floor(plan, 0).size() + Plan.doors_on_floor(plan, 1).size(), "dveře po jedněch")
	assert_eq(steps[0], Vector3i(Build.Step.FLOOR, 0, 0), "nejdřív uzel přízemí")
	assert_eq(steps[steps.size() - 1].x, Build.Step.FINISH, "nakonec střecha, průchody a navigace")
	var floors_seen: Array[int] = []
	for s in steps:
		if s.x == Build.Step.FLOOR:
			floors_seen.append(s.y)
	assert_eq(floors_seen, [0, 1] as Array[int], "patra po sobě")
