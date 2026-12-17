extends Node3D
## Testovací aréna pro zombie (0.0.3), ~30 × 30 m z greybox kvádrů: obvodové zdi,
## příčka s úzkým průchodem, malá místnost s otvorem (úkryt), dva sloupy a dvě „auta“.
## Zdi a překážky jsou ve fyzikálních vrstvách 1 + 2 (vrstva 2 = zdi pro paprsky zraku a sluchu).
## Navmesh se napeče při startu z kolizí kvádrů (pro 0.0.4 ji nahradí město).
## Hřiště (`with_cover`, 2026-12-16) přidá greybox kryty `COVER`; scénář proměny a boti je nemají.

const WORLD_LAYER: int = 1
const WALL_LAYER: int = 2
## Akustická zeď (smysly, pravidlo 19): budovy a silné zdi tlumí zvuk, sloupy, auta a ploty ne.
const ACOUSTIC_LAYER: int = 8
const WALL_HEIGHT: float = 3.0
const HALF: float = 15.0
const T: float = 0.4

const PickupItemScene := preload("res://scenes/items/pickup_item.tscn")
const VaultableScript := preload("res://scenes/level/vaultable.gd")
const Vault := preload("res://scripts/level/vault_logic.gd")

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

## Greybox kryty jen pro hřiště (2026-12-16): [střed X, střed Z, šířka X, hloubka Z, výška] jako
## `WALLS`. Kryt vyšší než `VIEW_BLOCK_HEIGHT` je i ve vrstvě zdí (zakryje výhled zombie), nižší
## (plot) jen překáží v pohybu. Aspoň 0,6 m od bodů zájmu, předmětů a startu, průchody ≥ 1,9 m.
const COVER: Array = [
	[-7.0, -8.0, 4.0, T, 2.0],  # zídka za příčkou na západě
	[6.0, -8.0, T, 4.0, 2.0],  # zídka za příčkou na východě (roh u průchodu)
	[-9.0, -1.0, 4.2, 1.8, 1.5],  # auto mezi příčkou a místností
	[-2.0, 3.0, 1.8, 4.2, 1.5],  # auto u otvoru místnosti
	[3.0, 1.5, 4.0, 0.2, 0.9],  # nízký plot (výhled nezakryje; přelezitelný, 0.0.3e)
]
## Kryt aspoň takhle vysoký zakryje výhled (oči zombie jsou v 1 m), m.
const VIEW_BLOCK_HEIGHT: float = 1.2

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

## Loot (0.0.6): domov = hromada u startu (pravidlo 17, vzdálenost od ní zvyšuje bohatost kontejnerů).
const HOME_POSITION := Vector3(10.0, 0.0, 13.0)

## Kontejnery (0.0.6, docs/design/loot.md 4a): [X, Z, id, druh]. Druhy a tabulky v `loot_rules.gd`. Bez kolize
## (jen značka na zemi a hledací bod), ať se nemění navmesh. `obchod_police` je zjevně vybrakovaná.
const LOOT_CONTAINERS: Array = [
	[13.0, 8.0, "popelnice_1", "popelnice"],
	[9.0, 4.6, "auto_kufr_1", "auto_kufr"],
	[-11.0, 4.0, "skrinka_1", "skrinka"],
	[-12.0, -10.0, "sklep_1", "sklep_bedna"],
	[13.0, -11.0, "garaz_1", "garaz_police"],
	[0.0, -13.2, "kryt_1", "kryt_co"],
	[-12.0, 12.5, "obchod_1", "obchod_police"],
]

## Kohoutek (0.0.6, pravidlo 29): [X, Z].
const WATER_TAP_POSITION := Vector2(11.5, 13.5)


## Nejvzdálenější bod výřezu od domova (jmenovatel vzdálenostního bonusu), rohy arény.
static func loot_max_distance() -> float:
	var best := 0.0
	for sx in [-HALF, HALF]:
		for sz in [-HALF, HALF]:
			best = maxf(best, Vector2(sx - HOME_POSITION.x, sz - HOME_POSITION.z).length())
	return best


## P2 0.0.3d: pevné místo ladicí druhé zombie (F5, jen debug build), ověření „dvě = sebevražda“.
const DEBUG_ZOMBIE_SPAWN := Vector3(8.0, 0.1, -11.0)
const ZombieScene := preload("res://scenes/zombie/zombie.tscn")
## Režimy pro F7 (2026-12-16, do merge 0.0.3c F6): hřiště (hlavní scéna) a scénář proměny souseda (boti, F4 / Shift+F4).
const PLAYGROUND_SCENE := "res://scenes/level/playground.tscn"
const SCENARIO_SCENE := "res://scenes/level/zombie_arena.tscn"

## Hřiště: postavit i kryty `COVER` (navmesh se peče i z nich).
@export var with_cover: bool = false

var _region: NavigationRegion3D
var _built: bool = false
var _debug_zombie: Node3D


func _ready() -> void:
	build()
	set_process_unhandled_input(OS.is_debug_build())


## F5 = druhá zombie na `DEBUG_ZOMBIE_SPAWN` (opakovaně ji vrátí na místo), F4 ji odstraní.
## F7 = přepnutí hřiště ↔ scénář proměny (`other_mode_scene`).
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_spawn_zombie"):
		spawn_debug_zombie()
	elif event.is_action_pressed("scenario_restart"):
		remove_debug_zombie()
	elif event.is_action_pressed("debug_switch_mode"):
		var current := get_tree().current_scene
		get_tree().change_scene_to_file(other_mode_scene(current.scene_file_path if current != null else ""))


## Hřiště ↔ scénář proměny: z hřiště do scénáře, odjinud na hřiště.
static func other_mode_scene(current_scene: String) -> String:
	return SCENARIO_SCENE if current_scene == PLAYGROUND_SCENE else PLAYGROUND_SCENE


## Druhá zombie převezme ladění (`tune_*` a domov) od první zombie ve scéně, sama v panelu
## F1 není. Hned jde prověřit místo, kde stojí nejbližší hráč, ať se boj dvou dá zkusit hned.
## Bez signálu pozornosti: zachrčení by tu nebylo reakcí na nic, co hráč udělal.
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
		zombie.call("start_investigate", (players[0] as Node3D).global_position, false)
	_debug_zombie = zombie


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
			Color(0.55, 0.55, 0.57), WORLD_LAYER | WALL_LAYER | ACOUSTIC_LAYER, source)
	if with_cover:
		for i in COVER.size():
			var c: Array = COVER[i]
			var high := blocks_view(c[4])
			var size := Vector3(c[2], c[4], c[3])
			# Přelezitelný kryt (0.0.3e, pravidlo 52) se do navmesh nepeče: zombie ho přeleze.
			var vaultable := Vault.is_vaultable_size(size)
			var body: StaticBody3D = VaultableScript.new() if vaultable else StaticBody3D.new()
			if vaultable:
				body.set("size", size)
			_add_box("Cover%d" % i, Vector3(c[0], c[4] * 0.5, c[1]), size,
				Color(0.62, 0.56, 0.48) if high else Color(0.48, 0.38, 0.26),
				WORLD_LAYER | (WALL_LAYER if high else 0), null if vaultable else source, body)
	NavigationServer3D.bake_from_source_geometry_data(nav, source)
	_region.navigation_mesh = nav
	_add_pois()
	_add_items()
	_add_loot()


## Zakryje kryt dané výšky výhled zombie (je ve vrstvě zdí)?
static func blocks_view(height: float) -> bool:
	return height >= VIEW_BLOCK_HEIGHT


## Všechny kvádry úrovně (zdi a u hřiště i kryty): spawn na hřišti a mapa záznamu pokusů.
func level_walls() -> Array:
	return WALLS + COVER if with_cover else WALLS.duplicate()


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


## Kontejnery a domov (0.0.6 Loot): uzel „Loot“ s laděním a kontejnery z `LOOT_CONTAINERS`.
func _add_loot() -> void:
	var field := LootField.new()
	field.name = "Loot"
	add_child(field)
	field.build(self, LOOT_CONTAINERS, HOME_POSITION, loot_max_distance())


## Kvádr s kolizí a vzhledem; `source` = null se do navmesh nepeče, `body` = vlastní tělo (Vaultable).
func _add_box(node_name: String, pos: Vector3, size: Vector3, color: Color, layers: int,
		source: NavigationMeshSourceGeometryData3D, body: StaticBody3D = null) -> void:
	if body == null:
		body = StaticBody3D.new()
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
	if source != null:
		source.add_faces(mesh.get_faces(), Transform3D(Basis.IDENTITY, pos))
