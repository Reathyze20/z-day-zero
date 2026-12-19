extends "res://tests/test_case.gd"
## Smoke test arény: napeče se navmesh a je v ní průchod i do místnosti.

const ArenaScript := preload("res://scenes/level/zombie_arena.gd")
const InputActionsScript := preload("res://scripts/autoload/input_actions.gd")
const VaultLogic := preload("res://scripts/level/vault_logic.gd")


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


## Hřiště (2026-12-16): greybox kryty mimo body zájmu, předměty, start hráče a ladicí spawn F5;
## vysoké kryty (zídky, auta) zakrývají výhled (vrstva zdí), nízký plot ne.
func test_playground_cover_is_clear_of_pois_items_and_start() -> void:
	var cover: Array = ArenaScript.COVER
	assert_true(cover.size() >= 4, "aspoň 2 zídky, auto a plot")
	var spots: Array[Vector2] = [Vector2(8.0, 12.0), Vector2(ArenaScript.DEBUG_ZOMBIE_SPAWN.x, ArenaScript.DEBUG_ZOMBIE_SPAWN.z)]
	for poi: Array in ArenaScript.POIS:
		spots.append(Vector2(poi[0], poi[1]))
	for it: Array in ArenaScript.ITEMS:
		spots.append(Vector2(it[0], it[1]))
	var clearance := 0.6
	var low := 0
	for c: Array in cover:
		assert_true(absf(c[0]) + c[2] * 0.5 < ArenaScript.HALF and absf(c[1]) + c[3] * 0.5 < ArenaScript.HALF, "kryt %s v aréně" % [c])
		if not ArenaScript.blocks_view(c[4]):
			low += 1
		for s in spots:
			var inside: bool = absf(s.x - c[0]) < c[2] * 0.5 + clearance and absf(s.y - c[1]) < c[3] * 0.5 + clearance
			assert_true(not inside, "kryt %s zasahuje k %s" % [c, s])
	assert_eq(low, 1, "jeden nízký plot, který výhled nezakryje")


func test_playground_cover_built_only_when_enabled() -> void:
	var plain: Node3D = ArenaScript.new()
	plain.call("build")
	assert_eq(plain.find_children("Cover*", "StaticBody3D", true, false).size(), 0, "scénář bez krytů")
	assert_eq((plain.call("level_walls") as Array).size(), ArenaScript.WALLS.size())
	plain.free()
	var arena: Node3D = ArenaScript.new()
	arena.set("with_cover", true)
	arena.call("build")
	var bodies := arena.find_children("Cover*", "StaticBody3D", true, false)
	assert_eq(bodies.size(), ArenaScript.COVER.size())
	for i in bodies.size():
		var body := bodies[i] as StaticBody3D
		var c: Array = ArenaScript.COVER[int(String(body.name).trim_prefix("Cover"))]
		var wall_bit := (body.collision_layer & ArenaScript.WALL_LAYER) != 0
		assert_eq(wall_bit, ArenaScript.blocks_view(c[4]), "%s: vrstva zdí podle výšky" % body.name)
		assert_true((body.collision_layer & ArenaScript.WORLD_LAYER) != 0, "%s: překáží v pohybu" % body.name)
	assert_eq((arena.call("level_walls") as Array).size(), ArenaScript.WALLS.size() + ArenaScript.COVER.size())
	arena.free()


## Kryty nezablokují průchody: s kryty jsou všechny body zájmu dosažitelné ze startu hráče po mřížce
## 0,25 m kolem kvádrů nafouknutých o poloměr navmesh agenta 0,5 m (vzor `test_zombie_wander`).
func test_playground_cover_keeps_all_pois_reachable() -> void:
	var cell := 0.25
	var half: float = ArenaScript.HALF
	var cells := int(2.0 * half / cell)
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, cells + 1, cells + 1)
	grid.cell_size = Vector2(cell, cell)
	grid.offset = Vector2(-half, -half)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	var boxes: Array = ArenaScript.WALLS + ArenaScript.COVER
	for gx in cells + 1:
		for gz in cells + 1:
			var x := -half + gx * cell
			var z := -half + gz * cell
			for w: Array in boxes:
				if absf(x - float(w[0])) < float(w[2]) * 0.5 + 0.5 and absf(z - float(w[1])) < float(w[3]) * 0.5 + 0.5:
					grid.set_point_solid(Vector2i(gx, gz))
					break
	var start := Vector2i(roundi((8.0 + half) / cell), roundi((12.0 + half) / cell))
	for poi: Array in ArenaScript.POIS:
		var id := Vector2i(roundi((float(poi[0]) + half) / cell), roundi((float(poi[1]) + half) / cell))
		assert_true(not grid.get_point_path(start, id).is_empty(), "POI %s dosažitelný s kryty" % [poi])


## Tělo a útěk, pravidla 22 a 52: nízký plot hřiště je `Vaultable` (ve skupině `vaultable`, překáží
## v pohybu) a navmesh přes něj vede, zombie ho přeleze místo obcházení. Zídky a auta ne.
func test_playground_low_fence_is_vaultable_and_navmesh_crosses_it() -> void:
	var arena: Node3D = ArenaScript.new()
	arena.set("with_cover", true)
	arena.call("build")
	var nav := (arena.get_node("NavigationRegion") as NavigationRegion3D).navigation_mesh
	for i in ArenaScript.COVER.size():
		var c: Array = ArenaScript.COVER[i]
		var body := arena.find_child("Cover%d" % i, true, false)
		var low := VaultLogic.is_vaultable_size(Vector3(c[2], c[4], c[3]))
		assert_eq(body is Vaultable, low, "Cover%d přelezitelný podle velikosti" % i)
		assert_eq(body.is_in_group("vaultable"), low, "Cover%d ve skupině" % i)
		assert_eq(_navmesh_covers(nav, Vector2(c[0], c[1])), low, "Cover%d: navmesh přes střed" % i)
	assert_eq(arena.find_children("Cover*", "Vaultable", true, false).size(), 1, "jen nízký plot")
	arena.free()


static func _navmesh_covers(nav: NavigationMesh, p: Vector2) -> bool:
	var verts := nav.get_vertices()
	for i in nav.get_polygon_count():
		var poly := nav.get_polygon(i)
		var pts := PackedVector2Array()
		var ground := true
		for idx in poly:
			pts.append(Vector2(verts[idx].x, verts[idx].z))
			ground = ground and verts[idx].y < 1.0  # střechy aut a zídek se nepočítají
		if ground and Geometry2D.is_point_in_polygon(p, pts):
			return true
	return false
