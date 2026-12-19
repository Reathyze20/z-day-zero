extends Node3D
## Testovací aréna pro zombie (0.0.3), ~30 × 30 m z greybox kvádrů: obvodové zdi,
## příčka s úzkým průchodem, malá místnost s otvorem (úkryt), dva sloupy a dvě „auta“.
## Zdi a překážky jsou ve fyzikálních vrstvách 1 + 2 (vrstva 2 = zdi pro paprsky zraku a sluchu).
## Navmesh se napeče při startu z kolizí kvádrů (pro 0.0.4 ji nahradí město).

const WORLD_LAYER: int = 1
const WALL_LAYER: int = 2
const WALL_HEIGHT: float = 3.0
const HALF: float = 15.0
const T: float = 0.4

const PickupItemScene := preload("res://scenes/items/pickup_item.tscn")

## [střed X, střed Z, šířka X, hloubka Z, výška]
const WALLS: Array = [
	# Obvod.
	[0.0, -HALF - 0.25, 2.0 * HALF + 1.0, 0.5, WALL_HEIGHT],
	[0.0, HALF + 0.25, 2.0 * HALF + 1.0, 0.5, WALL_HEIGHT],
	[-HALF - 0.25, 0.0, 0.5, 2.0 * HALF + 1.0, WALL_HEIGHT],
	[HALF + 0.25, 0.0, 0.5, 2.0 * HALF + 1.0, WALL_HEIGHT],
	# Příčka v z = -4 s úzkým průchodem 2 m na x = 2 .. 4 (po odečtení poloměru navmesh zbývá 1 m).
	[-6.5, -4.0, 17.0, T, WALL_HEIGHT],
	[9.5, -4.0, 11.0, T, WALL_HEIGHT],
	# Místnost (x -13 .. -5, z 2 .. 9), otvor 2 m ve východní stěně (z 5 .. 7).
	[-9.0, 2.0, 8.0, T, WALL_HEIGHT],
	[-9.0, 9.0, 8.0, T, WALL_HEIGHT],
	[-13.0, 5.5, T, 7.0, WALL_HEIGHT],
	[-5.0, 3.5, T, 3.0, WALL_HEIGHT],
	[-5.0, 8.0, T, 2.0, WALL_HEIGHT],
	# Sloupy a „auta“ (kolizní kvádry, statická kulisa).
	[6.0, 4.0, 1.0, 1.0, WALL_HEIGHT],
	[-2.0, -9.0, 1.0, 1.0, WALL_HEIGHT],
	[9.0, 8.0, 2.0, 4.4, 2.0],
	[-1.0, 10.5, 4.4, 2.0, 2.0],
]

## Body zájmu pro procházení zombie (0.0.3b): [X, Z, typ]. Typ `gate` = průchod nebo otvor
## (úzké místo, větší váha), `corner` = kout, `open` = volné místo. Ručně rozmístěné aspoň 0,6 m
## od zdí (poloměr navmesh agenta je 0,5 m); zombie je při startu přichytí na navmesh.
## Ve městě (0.0.4) stejné rozhraní (skupina `wander_poi` + metadata `poi_type`) naplní generátor.
const POIS: Array = [
	[3.0, -5.5, "gate"], [3.0, -2.5, "gate"],  # průchod v příčce, sever / jih
	[-4.0, 6.0, "gate"], [-9.0, 5.5, "gate"],  # otvor místnosti venku / uvnitř
	[-12.0, 3.0, "corner"], [-12.0, 8.0, "corner"],  # kouty místnosti
	[12.0, 12.0, "corner"],  # jihovýchodní roh arény
	[-2.0, -7.0, "open"], [4.5, 4.0, "open"],  # u sloupů
	[6.5, 7.5, "open"], [-1.0, 8.0, "open"],  # u aut
	[0.0, 0.0, "open"], [11.0, 1.0, "open"],  # střed, východ
	[-10.0, -10.0, "open"], [0.0, -12.0, "open"], [10.0, -10.0, "open"],  # sever za příčkou
]

## Předměty na zemi (0.0.3d Obrana, sekce 5): [X, Z, id záznamu v game/data/items].
## „Nejlepší věci daleko“: u startu hráče haraburdí, nůž a pánev v místnosti, páčidlo a kladivo
## za příčkou. Stejná místa jsou v plánu docs/levels/zombie_arena.json (`loot`).
const ITEMS: Array = [
	[5.0, 12.0, "chair"], [12.0, 11.0, "bucket"], [6.0, 6.0, "bottle"], [12.0, 3.0, "lath"],
	[-11.0, 7.0, "pan"], [-7.0, 4.0, "knife"],
	[12.0, -7.0, "crowbar"], [-2.0, -11.5, "hammer"],
]

## P2 0.0.3d: pevné místo ladicí druhé zombie (F5, jen debug build), ověření „dvě = sebevražda“.
const DEBUG_ZOMBIE_SPAWN := Vector3(8.0, 0.1, -11.0)
const ZombieScene := preload("res://scenes/zombie/zombie.tscn")
const Scenarios := preload("res://scripts/debug/scenarios.gd")

var _region: NavigationRegion3D
var _built: bool = false
var _debug_zombie: Node3D
## Zombie navíc ze scénáře Pozorování (`spawn_crowd`).
var _crowd: Array[Node3D] = []


func _ready() -> void:
	build()
	# Nový pokus (F4, Shift+F4, scénář F6) začíná bez zombie navíc z Pozorování.
	Events.attempt_started.connect(func(_index: int, _quick: bool) -> void: remove_crowd())
	Events.scenario_crowd_requested.connect(spawn_crowd)
	set_process_unhandled_input(OS.is_debug_build())


## F5 = druhá zombie na `DEBUG_ZOMBIE_SPAWN` (opakovaně ji vrátí na místo), F4 ji odstraní.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_spawn_zombie"):
		spawn_debug_zombie()
	elif event.is_action_pressed("scenario_restart"):
		remove_debug_zombie()


## Druhá zombie převezme ladění (`tune_*` a domov) od první zombie ve scéně, sama v panelu
## F1 není. Hned jde prověřit místo, kde stojí nejbližší hráč, ať se boj dvou dá zkusit hned.
func spawn_debug_zombie() -> void:
	remove_debug_zombie()
	var zombie := ZombieScene.instantiate() as Node3D
	zombie.name = "DebugZombie"
	zombie.set("start_active", false)
	var source := _first_zombie()
	if source != null:
		for prop in source.get_property_list():
			var prop_name: String = prop["name"]
			if prop_name.begins_with("tune_") or prop_name in ["fixed_wander_home", "wander_home"]:
				zombie.set(prop_name, source.get(prop_name))
	add_child(zombie)
	zombie.remove_from_group("tunable")
	zombie.call("activate", DEBUG_ZOMBIE_SPAWN, 0.0, 0.0)
	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty():
		zombie.call("start_investigate", (players[0] as Node3D).global_position)
	_debug_zombie = zombie


## Pozorování (scénář F6): zombie navíc bloudí arénou od začátku, každá s domovem tam, kde začíná.
## `spots` = [[X, Z, typ], ...]. Ladění `tune_*` převezmou od první zombie, rychlosti typu od zombie
## stejného typu; samy v panelu F1 nejsou. Nový pokus (F4, další scénář) je odklidí.
func spawn_crowd(spots: Array) -> void:
	remove_crowd()
	var source := _first_zombie()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in spots.size():
		var spot: Array = spots[i]
		var type_id := StringName(spot[2])
		var zombie := ZombieScene.instantiate() as Node3D
		zombie.name = "CrowdZombie%d" % (i + 1)
		if source != null:
			for prop in source.get_property_list():
				var prop_name: String = prop["name"]
				if prop_name.begins_with("tune_"):
					zombie.set(prop_name, source.get(prop_name))
		zombie.set("start_active", false)
		zombie.set("fixed_wander_home", false)
		zombie.set("zombie_type", String(type_id))
		var visual := zombie.get_node_or_null("Visual/ZombieVisual")
		if visual != null:
			visual.set("model_path", Scenarios.model_for_type(type_id))
		add_child(zombie)
		_untune(zombie)
		zombie.call("activate", Vector3(float(spot[0]), 0.1, float(spot[1])), rng.randf_range(-PI, PI), 0.0)
		_crowd.append(zombie)


func remove_crowd() -> void:
	for zombie in _crowd:
		if is_instance_valid(zombie):
			remove_child(zombie)
			zombie.queue_free()
	_crowd.clear()


## Zombie a její uzel ladění typu ven z panelu F1 (ladí se na zombie ze scény).
func _untune(zombie: Node) -> void:
	zombie.remove_from_group("tunable")
	for child in zombie.get_children():
		child.remove_from_group("tunable")


func remove_debug_zombie() -> void:
	if is_instance_valid(_debug_zombie):
		remove_child(_debug_zombie)
		_debug_zombie.queue_free()
	_debug_zombie = null


func _first_zombie() -> Node3D:
	for node in get_tree().get_nodes_in_group("tunable"):
		if node != _debug_zombie and node.scene_file_path == ZombieScene.resource_path:
			return node as Node3D
	return null


## Postaví geometrii a napeče navmesh (jednou; volá se z _ready, v testech ručně).
func build() -> void:
	if _built:
		return
	_built = true
	_region = NavigationRegion3D.new()
	_region.name = "NavigationRegion"
	var nav := NavigationMesh.new()
	nav.agent_radius = 0.5
	nav.agent_height = 1.75
	nav.cell_size = 0.25
	nav.cell_height = 0.25
	add_child(_region)
	var source := NavigationMeshSourceGeometryData3D.new()
	_add_box("Ground", Vector3(0.0, -0.5, 0.0), Vector3(40.0, 1.0, 40.0), Color(0.36, 0.42, 0.30), WORLD_LAYER, source)
	for i in WALLS.size():
		var w: Array = WALLS[i]
		_add_box("Wall%d" % i, Vector3(w[0], w[4] * 0.5, w[1]), Vector3(w[2], w[4], w[3]),
			Color(0.55, 0.55, 0.57), WORLD_LAYER | WALL_LAYER, source)
	NavigationServer3D.bake_from_source_geometry_data(nav, source)
	_region.navigation_mesh = nav
	_add_pois()
	_add_items()


## Uzly bodů zájmu ve skupině `wander_poi` s metadatem `poi_type` (zombie je najde přes skupinu).
func _add_pois() -> void:
	for i in POIS.size():
		var poi: Array = POIS[i]
		var marker := Marker3D.new()
		marker.name = "Poi%d" % i
		marker.position = Vector3(poi[0], 0.0, poi[1])
		marker.set_meta("poi_type", String(poi[2]))
		marker.add_to_group("wander_poi")
		add_child(marker)


## Předměty ve skupině `item` (přidá je `pickup_item.gd` v `_ready`). Mimo navmesh, nepřekážejí.
func _add_items() -> void:
	for it: Array in ITEMS:
		var item := PickupItemScene.instantiate()
		item.name = "Item_%s" % it[2]
		item.set("data", load("res://data/items/%s.tres" % it[2]))
		item.position = Vector3(it[0], 0.0, it[1])
		add_child(item)


func _add_box(node_name: String, pos: Vector3, size: Vector3, color: Color, layers: int,
		source: NavigationMeshSourceGeometryData3D) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.collision_layer = layers
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(mi)
	body.add_child(shape)
	_region.add_child(body)
	source.add_faces(mesh.get_faces(), Transform3D(Basis.IDENTITY, pos))
