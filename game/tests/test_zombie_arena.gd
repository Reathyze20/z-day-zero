extends "res://tests/test_case.gd"
## Smoke test arény: napeče se navmesh a je v ní průchod i do místnosti.

const ArenaScript := preload("res://scenes/level/zombie_arena.gd")


func test_arena_bakes_walkable_navmesh() -> void:
	var arena: Node3D = ArenaScript.new()
	arena.call("build")
	var region := arena.get_node("NavigationRegion") as NavigationRegion3D
	assert_true(region.navigation_mesh.get_polygon_count() > 0, "navmesh má polygony")
	arena.free()


## Body zájmu pro procházení (0.0.3b): 12-16 bodů, známé typy, uvnitř arény a dál od zdí
## než poloměr navmesh agenta (jinak by ležely mimo síť).
func test_arena_pois_are_on_walkable_ground() -> void:
	var pois: Array = ArenaScript.POIS
	assert_true(pois.size() >= 12 and pois.size() <= 16, "12-16 POI, je %d" % pois.size())
	var clearance := 0.5 + 0.1
	for poi: Array in pois:
		var pos := Vector2(poi[0], poi[1])
		assert_true(poi[2] in ["gate", "corner", "open"], "typ %s" % poi[2])
		assert_true(absf(pos.x) <= ArenaScript.HALF - clearance and absf(pos.y) <= ArenaScript.HALF - clearance,
			"POI %s v aréně" % pos)
		for w: Array in ArenaScript.WALLS:
			var half_x: float = w[2] * 0.5 + clearance
			var half_z: float = w[3] * 0.5 + clearance
			var inside := absf(pos.x - w[0]) < half_x and absf(pos.y - w[1]) < half_z
			assert_true(not inside, "POI %s je moc blízko zdi %s" % [pos, w])


func test_arena_build_creates_poi_markers() -> void:
	var arena: Node3D = ArenaScript.new()
	arena.call("build")
	var markers := arena.find_children("Poi*", "Marker3D", false, false)
	assert_eq(markers.size(), ArenaScript.POIS.size())
	for m in markers:
		assert_true(m.is_in_group("wander_poi"), "skupina wander_poi")
		assert_true(m.has_meta("poi_type"), "metadata poi_type")
	arena.free()
