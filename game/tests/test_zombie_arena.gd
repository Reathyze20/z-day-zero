extends "res://tests/test_case.gd"
## Smoke test arény: napeče se navmesh a je v ní průchod i do místnosti.

const ArenaScript := preload("res://scenes/level/zombie_arena.gd")
const InputActionsScript := preload("res://scripts/autoload/input_actions.gd")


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


## Obrana (0.0.3d, sekce 5): 8 předmětů na pevných místech, ≥ 0,6 m od zdí, v aréně.
func test_arena_items_match_spec_and_clear_walls() -> void:
	var expected := {
		"chair": Vector2(5, 12), "bucket": Vector2(12, 11), "bottle": Vector2(6, 6), "lath": Vector2(12, 3),
		"pan": Vector2(-11, 7), "knife": Vector2(-7, 4), "crowbar": Vector2(12, -7), "hammer": Vector2(-2, -11.5),
	}
	var items: Array = ArenaScript.ITEMS
	assert_eq(items.size(), 8)
	var clearance := 0.6
	for it: Array in items:
		var pos := Vector2(it[0], it[1])
		var id: String = it[2]
		assert_true(expected.has(id), "neznámý předmět %s" % id)
		assert_vec_almost_eq(Vector3(pos.x, 0, pos.y), Vector3(expected[id].x, 0, expected[id].y), 0.001, id)
		assert_true(ResourceLoader.exists("res://data/items/%s.tres" % id), "záznam %s" % id)
		assert_true(absf(pos.x) <= ArenaScript.HALF - clearance and absf(pos.y) <= ArenaScript.HALF - clearance,
			"%s v aréně" % id)
		for w: Array in ArenaScript.WALLS:
			var inside: bool = absf(pos.x - w[0]) < w[2] * 0.5 + clearance and absf(pos.y - w[1]) < w[3] * 0.5 + clearance
			assert_true(not inside, "%s je moc blízko zdi %s" % [id, w])


func test_arena_build_creates_items_in_group() -> void:
	var arena: Node3D = ArenaScript.new()
	arena.call("build")
	var nodes := arena.find_children("Item*", "Node3D", false, false)
	assert_eq(nodes.size(), ArenaScript.ITEMS.size())
	for n in nodes:
		assert_true(n.get("data") != null, "%s má data" % n.name)
	arena.free()


## P2 0.0.3d: ladicí druhá zombie (F5) má pevné místo v aréně, mimo zdi, a akci F5.
func test_debug_zombie_spawn_is_fixed_and_clear_of_walls() -> void:
	var at: Vector3 = ArenaScript.DEBUG_ZOMBIE_SPAWN
	var clearance := 0.6
	assert_true(absf(at.x) <= ArenaScript.HALF - clearance and absf(at.z) <= ArenaScript.HALF - clearance, "v aréně")
	for w: Array in ArenaScript.WALLS:
		var inside: bool = absf(at.x - w[0]) < w[2] * 0.5 + clearance and absf(at.z - w[1]) < w[3] * 0.5 + clearance
		assert_true(not inside, "moc blízko zdi %s" % [w])
	InputActionsScript.register()
	var f5 := InputEventKey.new()
	f5.physical_keycode = KEY_F5
	f5.pressed = true
	assert_true(InputMap.event_is_action(f5, "debug_spawn_zombie"), "F5 = debug_spawn_zombie")
