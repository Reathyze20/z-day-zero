extends "res://tests/test_case.gd"
## Graf zón šíření (0.0.9a, sireni.md kap. 10): geometrie jen z polygonu.

const Graph := preload("res://scripts/spread/zone_graph.gd")


## Mřížka sloupců × řádků po `size` m, formát města (polygon, center, neighbors).
static func grid_zones(cols: int, rows: int, size: float = 100.0) -> Array:
	var zones: Array = []
	for c in cols:
		for r in rows:
			var x0: float = c * size
			var y0: float = r * size
			var nb: Array = []
			if c > 0:
				nb.append("z_%d_%d" % [c - 1, r])
			if c < cols - 1:
				nb.append("z_%d_%d" % [c + 1, r])
			if r > 0:
				nb.append("z_%d_%d" % [c, r - 1])
			if r < rows - 1:
				nb.append("z_%d_%d" % [c, r + 1])
			zones.append({"id": "z_%d_%d" % [c, r],
				"polygon": [[x0, y0], [x0 + size, y0], [x0 + size, y0 + size], [x0, y0 + size]],
				"center": [x0 + size * 0.5, y0 + size * 0.5], "neighbors": nb, "dwellings": 100,
				"building_ids": []})
	return zones


func test_zone_of_regular_and_outside() -> void:
	var g := Graph.from_zones(grid_zones(2, 2))
	assert_eq(Graph.zone_of(g, Vector2(50, 50)), &"z_0_0")
	assert_eq(Graph.zone_of(g, Vector2(150, 150)), &"z_1_1")
	assert_eq(Graph.zone_of(g, Vector2(-30, 90)), &"z_0_0", "mimo polygony = nejbližší center")
	assert_eq(Graph.zone_of(g, Vector2(260, 40)), &"z_1_0")


func test_zone_of_irregular_polygon() -> void:
	# L-tvar a trojúhelník vedle něj: bod v zářezu L patří trojúhelníku, ne obdélníkovému obalu.
	var zones: Array = [
		{"id": "z_0_0", "polygon": [[0, 0], [100, 0], [100, 40], [40, 40], [40, 100], [0, 100]],
			"center": [20, 20], "neighbors": ["z_1_0"], "dwellings": 50},
		{"id": "z_1_0", "polygon": [[100, 0], [200, 0], [200, 100], [40, 100], [40, 40], [100, 40]],
			"center": [150, 70], "neighbors": ["z_0_0"], "dwellings": 50},
	]
	var g := Graph.from_zones(zones)
	assert_eq(Graph.zone_of(g, Vector2(70, 70)), &"z_1_0", "zářez L")
	assert_eq(Graph.zone_of(g, Vector2(20, 80)), &"z_0_0")


func test_edge_zone_and_source_candidates() -> void:
	var g := Graph.from_zones(grid_zones(2, 2))
	var b := Graph.bounds(g)
	for id in Graph.ids(g):
		assert_true(Graph.is_edge_zone(g, id, b), "v 2 × 2 jsou všechny zóny okrajové")
	var cand := Graph.source_candidates(g, &"z_0_0")
	assert_eq(cand.size(), 2, "sousedé startovní zóny")
	assert_true(cand.has(&"z_1_0") and cand.has(&"z_0_1"))
	assert_true(not cand.has(&"z_0_0"))
	# 3 × 3: střední zóna není okrajová, takže nebývá zdrojem.
	var g3 := Graph.from_zones(grid_zones(3, 3))
	assert_true(not Graph.is_edge_zone(g3, &"z_1_1", Graph.bounds(g3)))
	assert_eq(Graph.source_candidates(g3, &"z_0_1").size(), 2, "z_0_0 a z_0_2, střed vypadne")


func test_source_is_neither_start_nor_home_zone() -> void:
	var g := Graph.from_zones(grid_zones(2, 2))
	for home: StringName in Graph.ids(g):
		var cand := Graph.source_candidates(g, &"z_0_0", home)
		assert_true(not cand.is_empty(), "v 2 × 2 zbude kandidát, domov %s" % home)
		assert_true(not cand.has(&"z_0_0") and not cand.has(home), "zdroj není start ani domov %s" % home)
	assert_eq(Graph.source_candidates(g, &"z_0_0", &"z_1_0"), [&"z_0_1"] as Array[StringName])


func test_hops_between_zones() -> void:
	var g := Graph.from_zones(grid_zones(3, 2))
	assert_eq(Graph.hops(g, &"z_0_0", &"z_0_0"), 0)
	assert_eq(Graph.hops(g, &"z_0_0", &"z_1_0"), 1)
	assert_eq(Graph.hops(g, &"z_0_0", &"z_2_1"), 3, "diagonála přes dva kroky vodorovně a jeden svisle")
	assert_true(Graph.hops(g, &"z_0_0", &"z_9_9") > 100, "neznámá zóna = nedosažitelná")


func test_fit_source_keeps_valid_and_replaces_start_or_missing() -> void:
	var g := Graph.from_zones(grid_zones(2, 2))
	assert_eq(Graph.fit_source(g, &"z_1_1", &"z_0_0"), &"z_0_0", "platný vynucený zdroj zůstane (plocha)")
	assert_eq(Graph.fit_source(g, &"z_1_1", &""), &"", "bez vynucení rozhodne seed")
	var first: StringName = Graph.source_candidates(g, &"z_0_0")[0]
	assert_eq(Graph.fit_source(g, &"z_0_0", &"z_0_0"), first, "zdroj = start: první kandidát (město)")
	assert_eq(Graph.fit_source(g, &"z_0_0", &"z_9_9"), first, "zóna, kterou úroveň nemá")
	assert_eq(Graph.fit_source(g, &"z_0_0", &"z_1_0", &"z_1_0"), &"z_0_1", "vynucený zdroj = zóna domova se nahradí (pravidlo 52)")


func test_shared_edge_mid_and_from_level() -> void:
	var g := Graph.from_zones(grid_zones(2, 1))
	assert_eq(Graph.shared_edge_mid(g, &"z_0_0", &"z_1_0"), Vector2(100, 50))
	var plan := {"zones": [
		{"id": "z_0_0", "rect": [0, 0, 60, 60], "dwellings": 10},
		{"id": "z_1_0", "rect": [60, 0, 60, 60]},
		{"id": "z_1_1", "rect": [60, 60, 60, 60]}]}
	var gl := Graph.from_level(plan)
	assert_eq(Graph.neighbors(gl, &"z_1_0").size(), 2)
	assert_true(not Graph.neighbors(gl, &"z_0_0").has(&"z_1_1"), "diagonála nesousedí")


func test_area_in_circle_exact() -> void:
	var poly := PackedVector2Array([Vector2(0, 0), Vector2(200, 0), Vector2(200, 200), Vector2(0, 200)])
	var full: float = PI * 50.0 * 50.0
	assert_almost_eq(Graph.area_in_circle(poly, Vector2(100, 100), 50.0), full, full * 0.001, "celý kruh uvnitř")
	assert_almost_eq(Graph.area_in_circle(poly, Vector2(0, 100), 50.0), full * 0.5, full * 0.002, "půlkruh")
	assert_almost_eq(Graph.area_in_circle(poly, Vector2(0, 0), 50.0), full * 0.25, full * 0.002, "čtvrtkruh v rohu")
	assert_almost_eq(Graph.area_in_circle(poly, Vector2(-100, 0), 50.0), 0.0, 0.0001, "mimo")
