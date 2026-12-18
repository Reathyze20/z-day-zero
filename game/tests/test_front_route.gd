extends "res://tests/test_case.gd"
## Kotva, přechody a trasa fronty po ulicích (sireni.md kap. 15, pravidla 54–56).

const Model := preload("res://scripts/spread/spread_model.gd")
const Front := preload("res://scripts/spread/front_logic.gd")
const Graph := preload("res://scripts/spread/zone_graph.gd")
const ZoneTests := preload("res://tests/test_zone_graph.gd")
const Plocha := preload("res://scenes/level/sireni_plocha.gd")

const HOME_RECT := Rect2(8, -48, 16, 12)
const HOME_DOOR := Vector2(16, -36)


## Plocha šíření: zóny 3 × 2 po 60 m, ulice a domov jako ve scéně.
func _plocha() -> Dictionary:
	var g := Graph.from_level(Plocha.level_plan())
	g["streets"] = Plocha.streets()
	g["homes"] = [{"rect": HOME_RECT, "door": HOME_DOOR}]
	return g


func test_anchor_home_door_street_or_player() -> void:
	var g := _plocha()
	var streets: Array = g["streets"]
	var homes: Array = g["homes"]
	_v2eq(Front.anchor(streets, Vector2(12, -44), homes), Vector2(16, -30), 0.001,
		"hráč doma: bod ulice nejbližší dveřím")
	_v2eq(Front.anchor(streets, Vector2(45, -18), homes), Vector2(45, -30), 0.001,
		"venku: bod ulice nejbližší hráči")
	_v2eq(Front.anchor(streets, Vector2(-60, 75), homes), Vector2(-60, 75), 0.001,
		"ulice dál než 30 m: poloha hráče")
	_v2eq(Front.anchor([], Vector2(5, 5), homes), Vector2(5, 5), 0.001, "bez ulic: poloha hráče")


func test_crossing_nearest_line_else_edge_mid() -> void:
	var g := Graph.from_zones(ZoneTests.grid_zones(2, 1, 100.0))
	_v2eq(Front.crossing(g, &"z_0_0", &"z_1_0", Vector2(50, 90), Vector2(150, 90)), Vector2(100, 50), 0.001,
		"bez ulic střed sdílené hrany")
	g["streets"] = [PackedVector2Array([Vector2(0, 20), Vector2(200, 20)]), PackedVector2Array([Vector2(0, 80), Vector2(200, 80)])]
	_v2eq(Front.crossing(g, &"z_0_0", &"z_1_0", Vector2(50, 90), Vector2(150, 90)), Vector2(100, 80), 0.001,
		"ulice nejbližší přímce hlava → kotva")
	_v2eq(Front.crossing(g, &"z_0_0", &"z_1_0", Vector2(50, 10), Vector2(150, 30)), Vector2(100, 20), 0.001)


func test_route_through_player_zone_passes_anchor_and_overshoots() -> void:
	var g := _plocha()
	var p := Model.default_params()
	var anchor := Front.anchor(g["streets"], Vector2(12, -44), g["homes"])
	var a := Front.route_waypoints(g, &"z_0_0", &"z_1_0", Graph.center(g, &"z_0_0"), anchor, p)
	var b := Front.route_waypoints(g, &"z_0_0", &"z_1_0", Graph.center(g, &"z_0_0"), anchor, p)
	assert_eq(a, b, "deterministická")
	_v2eq(a[1], Vector2(-30, -30), 0.001, "vstupní přechod je ulice přes hranu zón")
	var closest: float = INF
	for pt: Vector2 in a:
		closest = minf(closest, pt.distance_to(anchor))
		assert_true(not HOME_RECT.has_point(pt), "bod trasy %s neleží v domově" % pt)
	assert_true(closest <= float(p["tune_front_pass_dist"]), "trasa projde u kotvy")
	_v2eq(a[a.size() - 1], Vector2(16 + float(p["tune_front_overshoot"]), -30), 0.001,
		"přestřelí po téže ulici směrem od vstupu")


func test_route_through_other_zone_uses_street_near_center() -> void:
	var g := _plocha()
	var p := Model.default_params()
	var r := Front.route_waypoints(g, &"z_1_0", &"z_1_1", Vector2(16, -30), Vector2.INF, p)
	_v2eq(r[0], Vector2(16, -30), 0.001, "začíná u hlavy")
	_v2eq(r[1], Vector2(0, 0), 0.001, "přechod po ulici sever–jih")
	_v2eq(r[r.size() - 1], Vector2(0, 30), 0.001, "bod ulice nejbližší středu zóny (0, 30)")
	var grid := Graph.from_zones(ZoneTests.grid_zones(2, 1, 100.0))
	assert_eq(Front.route_waypoints(grid, &"z_0_0", &"z_1_0", Vector2(50, 50), Vector2.INF, p),
		PackedVector2Array([Vector2(50, 50), Vector2(100, 50), Vector2(150, 50)]), "bez ulic jako dřív: center → hrana → center")


func test_front_fixes_anchor_on_entering_player_zone() -> void:
	var g := _plocha()
	var p := Model.default_params()
	var m := Model.new_model(g, 1, &"z_1_0", p, &"z_0_0")
	m["player_pos"] = Vector2(12, -44)
	Model.force_fall(m, &"z_0_0")
	var f := Front.new_front(g, &"z_0_0", p)
	var entered: bool = false
	var min_d: float = INF
	for i in 400:
		for e: Dictionary in Front.step(f, m, g, 0.5, p):
			if e["type"] == "entered" and e["to"] == &"z_1_0":
				entered = true
		if entered:
			min_d = minf(min_d, (f["head"] as Vector2).distance_to(Vector2(12, -44)))
			m["player_pos"] = Vector2(-80, 50)  # útěk po vstupu: kotva se už nemění
	assert_true(entered, "fronta vstoupila do zóny hráče")
	_v2eq(m["anchor"], Vector2(16, -30), 0.001, "kotva u dveří domova, pevná")
	assert_true(min_d <= 30.0, "hlava prošla ≤ 30 m od domova (%.1f m)" % min_d)


## Kotva mimo přímku vstup → přesah (hráč u jiné ulice než vstupní): hlava musí kotvou opravdu projít.
func test_head_walks_through_anchor_off_entry_street() -> void:
	var g := _plocha()
	var p := Model.default_params()
	var m := Model.new_model(g, 1, &"z_1_0", p, &"z_0_0")
	m["player_pos"] = Vector2(-10, -10)
	Model.force_fall(m, &"z_0_0")
	var f := Front.new_front(g, &"z_0_0", p)
	var min_d: float = INF
	for i in 800:
		Front.step(f, m, g, 0.25, p)
		if m.has("anchor"):
			min_d = minf(min_d, (f["head"] as Vector2).distance_to(m["anchor"]))
	assert_true(min_d < INF, "kotva vznikla")
	assert_true(min_d <= 0.5, "hlava prošla kotvou (nejblíž %.1f m)" % min_d)


## 15.9 krok 3: žádný bod trasy neleží v domově a stejný seed dá stejnou trasu (pro každý start fronty).
func test_route_points_outside_home_and_deterministic() -> void:
	var g := _plocha()
	var p := Model.default_params()
	for src: StringName in [&"z_0_0", &"z_0_1", &"z_2_1", &"z_2_0"]:
		var a := _route_trace(g, p, src)
		var b := _route_trace(g, p, src)
		assert_eq(a, b, "deterministická trasa ze %s" % src)
		for q: Vector2 in a:
			assert_true(not HOME_RECT.has_point(q), "bod trasy %s ze %s leží v domově" % [q, src])


func _route_trace(g: Dictionary, p: Dictionary, src: StringName) -> PackedVector2Array:
	var m := Model.new_model(g, 7, &"z_1_0", p, src)
	m["player_pos"] = Vector2(12, -44)
	Model.force_fall(m, src)
	var f := Front.new_front(g, src, p)
	var out := PackedVector2Array()
	for i in 600:
		Front.step(f, m, g, 0.5, p)
		if f.has("route"):
			for q: Vector2 in f["route"]:
				if out.is_empty() or out[out.size() - 1] != q:
					out.append(q)
	return out


func _v2eq(actual: Vector2, expected: Vector2, eps: float, message := "") -> void:
	assert_true(actual.distance_to(expected) <= eps, "očekáváno %s, dostal %s. %s" % [expected, actual, message])
