extends "res://tests/test_case.gd"
## Greybox plocha šíření (0.0.9a): shoda konstant scény s plánem JSON, dveře ve zdech, graf zón.

const Plocha := preload("res://scenes/level/sireni_plocha.gd")
const ZoneGraph := preload("res://scripts/spread/zone_graph.gd")


func _plan() -> Dictionary:
	var path: String = ProjectSettings.globalize_path("res://").path_join("../docs/levels/sireni_plocha.json")
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	assert_true(parsed is Dictionary, "plán sireni_plocha.json se načetl")
	return parsed if parsed is Dictionary else {"zones": [], "buildings": [], "doors": []}


func test_zones_match_level_plan() -> void:
	var plan := _plan()
	var zones: Array = plan["zones"]
	assert_eq(zones.size(), Plocha.ZONES.size(), "počet zón")
	for i in mini(zones.size(), Plocha.ZONES.size()):
		var z: Dictionary = zones[i]
		var c: Array = Plocha.ZONES[i]
		assert_eq(String(z["id"]), String(c[0]), "id zóny %d" % i)
		assert_almost_eq(float(z["rect"][0]), float(c[1]))
		assert_almost_eq(float(z["rect"][1]), float(c[2]))
		assert_almost_eq(float(z["rect"][2]), float(c[3]))
		assert_almost_eq(float(z["rect"][3]), float(c[4]))
		assert_eq(int(z["dwellings"]), int(c[5]), "byty zóny %s" % c[0])


func test_buildings_and_doors_match_level_plan() -> void:
	var plan := _plan()
	var buildings: Array = plan["buildings"]
	assert_eq(buildings.size(), Plocha.BUILDINGS.size(), "počet budov")
	for b: Array in Plocha.BUILDINGS:
		var found := false
		for pb: Dictionary in buildings:
			if String(pb["id"]) == String(b[0]):
				found = true
				assert_almost_eq(float(pb["rect"][0]), float(b[1]))
				assert_almost_eq(float(pb["rect"][1]), float(b[2]))
		assert_true(found, "budova %s je v plánu" % b[0])
		var door_found := false
		for d: Dictionary in plan["doors"]:
			if String(d["building"]) == String(b[0]):
				door_found = true
				assert_almost_eq(float(d["at"][0]), float(b[5]))
				assert_almost_eq(float(d["at"][1]), float(b[6]))
		assert_true(door_found, "dveře budovy %s jsou v plánu" % b[0])


func test_zone_graph_of_plan_is_3x2_grid() -> void:
	var graph := ZoneGraph.from_level(Plocha.level_plan())
	assert_eq(ZoneGraph.ids(graph).size(), 6)
	var n: Array = ZoneGraph.neighbors(graph, &"z_1_0")
	assert_eq(n.size(), 3, "prostřední horní zóna má 3 sousedy")
	assert_true(n.has(&"z_0_0") and n.has(&"z_2_0") and n.has(&"z_1_1"))
	assert_eq(ZoneGraph.neighbors(graph, &"z_0_0").size(), 2, "roh má 2 sousedy")


func test_player_start_is_in_zone_z_1_0() -> void:
	var zid := Plocha.zone_at(Vector2(Plocha.PLAYER_START.x, Plocha.PLAYER_START.z))
	assert_eq(zid, &"z_1_0")


func test_door_gap_is_not_covered_by_walls() -> void:
	for b: Array in Plocha.BUILDINGS:
		var walls := Plocha.building_walls(b)
		assert_eq(walls.size(), 5, "%s: tři celé stěny a čtvrtá rozdělená dveřmi" % b[0])
		for w: Array in walls:
			var cx: float = w[0]
			var cz: float = w[1]
			var inside: bool = absf(float(b[5]) - cx) < float(w[2]) * 0.5 and absf(float(b[6]) - cz) < float(w[3]) * 0.5
			assert_true(not inside, "%s: dveře leží ve zdi" % b[0])


func test_poi_outside_door_is_outside_building() -> void:
	for b: Array in Plocha.BUILDINGS:
		var p: Vector3 = Plocha.door_outside(b)
		var inside: bool = p.x > float(b[1]) and p.x < float(b[1]) + float(b[3]) \
			and p.z > float(b[2]) and p.z < float(b[2]) + float(b[4])
		assert_true(not inside, "%s: bod před dveřmi je venku" % b[0])
		assert_true(Plocha.zone_at(Vector2(p.x, p.z)) != &"", "%s: bod před dveřmi je v nějaké zóně" % b[0])


func test_scenario_menu_keys() -> void:
	var sc := preload("res://scenes/level/spread_scenarios.gd")
	assert_eq(sc.index_for_key(KEY_1), 0)
	assert_eq(sc.index_for_key(KEY_KP_4), 3)
	assert_eq(sc.index_for_key(KEY_8), 7, "scénář 8 = evakuace (0.0.10)")
	assert_eq(sc.LIST[7]["id"], "evakuace")
	assert_eq(sc.LIST[sc.index_for_key(KEY_9)]["id"], "hriste", "9 = hřiště (pilot je hlavní scéna, 0.0.12)")
	assert_eq(sc.LIST[sc.index_for_key(KEY_0)]["id"], "arena", "0 = aréna")
	assert_eq(sc.LIST.size(), 10)
