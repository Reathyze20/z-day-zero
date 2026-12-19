class_name SireniPlocha
extends Node3D
## Greybox plocha pro šíření (0.0.9a, `docs/levels/sireni_plocha.json`): 180 × 120 m, zóny 3 × 2 po 60 m,
## ulice 8 m, devět kvádrových domů s dveřmi (domov hráče je `safe_home`). Jen kvádry a plochy.
## Zdi a domy jsou ve fyzikálních vrstvách 1 + 2 (vrstva 2 = zdi pro paprsky zraku a spawnu).
## Navmesh se peče při startu z kvádrů. Zóny a budovy jsou konstanty a test hlídá, že se shodují s plánem JSON.
## Body zájmu (`wander_poi`), dveře (`zombie_spawn`) i domov (`safe_home`) nesou metadata `zone_id`,
## aby si je zombie a SpreadDirector našli podle zóny.

const ZoneGraph := preload("res://scripts/spread/zone_graph.gd")
const PickupItemScene := preload("res://scenes/items/pickup_item.tscn")

const WORLD_LAYER: int = 1
const WALL_LAYER: int = 2
const WALL_HEIGHT: float = 3.0
const T: float = 0.4
const DOOR_WIDTH: float = 2.4
const SIZE := Vector2(180.0, 120.0)
const STREET_WIDTH: float = 8.0
const PLAYER_START := Vector3(16.0, 0.1, -30.0)

## [id, x, z, šířka, hloubka, byty]; stejné jako `zones` v plánu.
const ZONES: Array = [
	["z_0_0", -90.0, -60.0, 60.0, 60.0, 120], ["z_1_0", -30.0, -60.0, 60.0, 60.0, 160],
	["z_2_0", 30.0, -60.0, 60.0, 60.0, 140], ["z_0_1", -90.0, 0.0, 60.0, 60.0, 100],
	["z_1_1", -30.0, 0.0, 60.0, 60.0, 180], ["z_2_1", 30.0, 0.0, 60.0, 60.0, 120],
]
## [id, x, z, šířka, hloubka, dveře X, dveře Z, domov?]
const BUILDINGS: Array = [
	["b_home", 8.0, -48.0, 16.0, 12.0, 16.0, -36.0, true],
	["b_dum_a", -24.0, -48.0, 16.0, 12.0, -16.0, -36.0, false],
	["b_dum_b", -24.0, -24.0, 16.0, 12.0, -16.0, -24.0, false],
	["b_dum_c", 8.0, -24.0, 16.0, 12.0, 16.0, -24.0, false],
	["b_w1", -70.0, -48.0, 16.0, 12.0, -62.0, -36.0, false],
	["b_e1", 54.0, -48.0, 16.0, 12.0, 62.0, -36.0, false],
	["b_w2", -70.0, 12.0, 16.0, 12.0, -62.0, 12.0, false],
	["b_m2", 10.0, 12.0, 16.0, 12.0, 18.0, 12.0, false],
	["b_e2", 54.0, 12.0, 16.0, 12.0, 62.0, 12.0, false],
]
## Předměty na zemi: [X, Z, id záznamu v game/data/items].
const ITEMS: Array = [
	[14.0, -28.0, "chair"], [20.0, -32.0, "bottle"], [4.0, -27.0, "bucket"],
	[-12.0, -31.0, "lath"], [-4.0, -4.0, "pan"], [40.0, -28.0, "crowbar"], [-40.0, -28.0, "hammer"],
]

var _region: NavigationRegion3D
var _built: bool = false
var _walls: Array = []


func _ready() -> void:
	build()
	var player := Actors.first_player(get_tree())  # dočasně místní hráč (co-op), viz Actors.first_player
	if player != null:
		player.global_position = PLAYER_START


## Zóny jako vstup pro `ZoneGraph.from_level` (stejný tvar jako plán JSON).
static func level_plan() -> Dictionary:
	var zones: Array = []
	for z: Array in ZONES:
		zones.append({"id": z[0], "rect": [z[1], z[2], z[3], z[4]], "dwellings": z[5]})
	return {"zones": zones}


## Osy ulic (x, z) pro trasu fronty (sireni.md pravidla 54–56); stejné jako plochy `Street_*`.
static func streets() -> Array:
	var hx: float = SIZE.x * 0.5
	var hz: float = SIZE.y * 0.5
	return [PackedVector2Array([Vector2(-hx, -30.0), Vector2(hx, -30.0)]),
		PackedVector2Array([Vector2(0.0, -hz), Vector2(0.0, hz)]),
		PackedVector2Array([Vector2(-hx, 30.0), Vector2(hx, 30.0)])]


## Stejné rozhraní jako město (`SpreadDirector` ho čte pro graf).
func spread_streets() -> Array:
	return streets()


## Stěny budovy: čtyři zdi, na hraně s dveřmi mezera `DOOR_WIDTH`. Řádky `[střed X, střed Z, š, h]`.
static func building_walls(b: Array) -> Array:
	var x: float = b[1]
	var z: float = b[2]
	var w: float = b[3]
	var d: float = b[4]
	var dx: float = b[5]
	var dz: float = b[6]
	var out: Array = []
	var half: float = DOOR_WIDTH * 0.5
	# Severní a jižní hrana (podél X).
	for edge_z: float in [z, z + d]:
		if is_equal_approx(dz, edge_z):
			out.append(_seg_x(x, dx - half, edge_z))
			out.append(_seg_x(dx + half, x + w, edge_z))
		else:
			out.append(_seg_x(x, x + w, edge_z))
	# Západní a východní hrana (podél Z).
	for edge_x: float in [x, x + w]:
		if is_equal_approx(dx, edge_x):
			out.append(_seg_z(z, dz - half, edge_x))
			out.append(_seg_z(dz + half, z + d, edge_x))
		else:
			out.append(_seg_z(z, z + d, edge_x))
	return out


static func _seg_x(x0: float, x1: float, z: float) -> Array:
	return [(x0 + x1) * 0.5, z, x1 - x0 + T, T]


static func _seg_z(z0: float, z1: float, x: float) -> Array:
	return [x, (z0 + z1) * 0.5, T, z1 - z0 + T]


## Bod před dveřmi venku (3 m od hrany budovy).
static func door_outside(b: Array) -> Vector3:
	var dx: float = b[5]
	var dz: float = b[6]
	var out_dir := Vector2.ZERO
	if is_equal_approx(dz, b[2]):
		out_dir = Vector2(0.0, -1.0)
	elif is_equal_approx(dz, float(b[2]) + float(b[4])):
		out_dir = Vector2(0.0, 1.0)
	elif is_equal_approx(dx, b[1]):
		out_dir = Vector2(-1.0, 0.0)
	else:
		out_dir = Vector2(1.0, 0.0)
	return Vector3(dx + out_dir.x * 3.0, 0.0, dz + out_dir.y * 3.0)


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
	_add_box("Ground", Vector3(0.0, -0.5, 0.0), Vector3(SIZE.x + 20.0, 1.0, SIZE.y + 20.0),
		Color(0.34, 0.40, 0.29), WORLD_LAYER, source)
	_add_streets()
	_add_zone_borders()
	var hx: float = SIZE.x * 0.5
	var hz: float = SIZE.y * 0.5
	# Obvodové zdi (hranice plochy).
	_wall("Border_N", [0.0, -hz - 0.25, SIZE.x + 1.0, 0.5], source)
	_wall("Border_S", [0.0, hz + 0.25, SIZE.x + 1.0, 0.5], source)
	_wall("Border_W", [-hx - 0.25, 0.0, 0.5, SIZE.y + 1.0], source)
	_wall("Border_E", [hx + 0.25, 0.0, 0.5, SIZE.y + 1.0], source)
	for b: Array in BUILDINGS:
		var walls := building_walls(b)
		for i in walls.size():
			_wall("%s_w%d" % [b[0], i], walls[i], source)
		if bool(b[7]):
			_add_home_marker(b)
	NavigationServer3D.bake_from_source_geometry_data(nav, source)
	_region.navigation_mesh = nav
	_add_markers()
	_add_items()


## Všechny kvádry úrovně `[střed X, střed Z, šířka, hloubka, výška]` (mapa záznamu pokusů).
func level_walls() -> Array:
	return _walls.duplicate()


func _wall(node_name: String, w: Array, source: NavigationMeshSourceGeometryData3D) -> void:
	_walls.append([w[0], w[1], w[2], w[3], WALL_HEIGHT])
	_add_box(node_name, Vector3(w[0], WALL_HEIGHT * 0.5, w[1]), Vector3(w[2], WALL_HEIGHT, w[3]),
		Color(0.55, 0.55, 0.57), WORLD_LAYER | WALL_LAYER, source)


## Ulice jsou jen tmavší plochy nad zemí (bez kolize), ať je vidět, kudy fronta půjde.
func _add_streets() -> void:
	_add_plane("Street_EW", Vector3(0.0, 0.02, -30.0), Vector2(SIZE.x, STREET_WIDTH), Color(0.22, 0.22, 0.24))
	_add_plane("Street_NS", Vector3(0.0, 0.021, 0.0), Vector2(STREET_WIDTH, SIZE.y), Color(0.22, 0.22, 0.24))
	_add_plane("Street_EW2", Vector3(0.0, 0.02, 30.0), Vector2(SIZE.x, STREET_WIDTH), Color(0.25, 0.25, 0.27))


## Tenké linie hranic zón, ať hráč při ladění vidí, kde zóna končí (F3 je vybarví).
func _add_zone_borders() -> void:
	for gx: float in [-30.0, 30.0]:
		_add_plane("Border_x%d" % int(gx), Vector3(gx, 0.03, 0.0), Vector2(0.3, SIZE.y), Color(0.7, 0.65, 0.2))
	_add_plane("Border_z0", Vector3(0.0, 0.03, 0.0), Vector2(SIZE.x, 0.3), Color(0.7, 0.65, 0.2))


func _add_plane(node_name: String, pos: Vector3, size: Vector2, color: Color) -> void:
	var mesh := PlaneMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	add_child(mi)


## Místo uvnitř domova: roh mimo osu dveří (dveře jsou uprostřed jižní stěny), ne na očích z ulice.
## Používá F6 „fronta za 60 s“ a bot B1.
func home_position() -> Vector3:
	for b: Array in BUILDINGS:
		if bool(b[7]):
			return Vector3(float(b[1]) + 1.5, 0.1, float(b[2]) + 1.5)
	return Vector3.INF


## Domov hráče: obdélník ve skupině `safe_home` (SpreadDirector tam nikdy nevytvoří zombie).
func _add_home_marker(b: Array) -> void:
	var marker := Marker3D.new()
	marker.name = "SafeHome_%s" % b[0]
	marker.position = Vector3(float(b[1]) + float(b[3]) * 0.5, 0.0, float(b[2]) + float(b[4]) * 0.5)
	marker.set_meta("rect", Rect2(b[1], b[2], b[3], b[4]))
	marker.set_meta("door", Vector2(float(b[5]), float(b[6])))
	marker.set_meta("zone_id", String(zone_at(Vector2(marker.position.x, marker.position.z))))
	marker.add_to_group("safe_home")
	add_child(marker)


## Zóna, v jejíž obdélníku bod leží (prázdné jméno mimo plochu).
static func zone_at(pos: Vector2) -> StringName:
	for z: Array in ZONES:
		if pos.x >= z[1] and pos.x < float(z[1]) + float(z[3]) and pos.y >= z[2] and pos.y < float(z[2]) + float(z[4]):
			return StringName(z[0])
	return &""


## POI (`wander_poi`) a dveře (`zombie_spawn`) se jménem zóny v metadatech `zone_id`.
func _add_markers() -> void:
	var n: int = 0
	for z: Array in ZONES:
		var cx: float = float(z[1]) + float(z[3]) * 0.5
		var cz: float = float(z[2]) + float(z[4]) * 0.5
		# Střed zóny a čtyři body kolem (křižovatky a ulice), aspoň 6 m od zdí domů.
		for off: Vector2 in [Vector2(0, 0), Vector2(-20, 0), Vector2(20, 0), Vector2(0, -20), Vector2(0, 20)]:
			var p := Vector3(cx + off.x, 0.0, cz + off.y)
			if _inside_any_building(p, 1.0):
				continue
			_add_poi("Poi%d" % n, p, "open", String(z[0]))
			n += 1
	for b: Array in BUILDINGS:
		var out := door_outside(b)
		var zid := String(zone_at(Vector2(out.x, out.z)))
		_add_poi("Poi%d" % n, out, "gate", zid)
		n += 1
		var door := Marker3D.new()
		door.name = "Door_%s" % b[0]
		door.position = Vector3(out.x, 0.0, out.z)
		door.set_meta("zone_id", zid)
		door.set_meta("building", String(b[0]))
		door.add_to_group("zombie_spawn")
		add_child(door)
		_add_poi("Poi%d" % n, Vector3(float(b[1]) + float(b[3]) * 0.5, 0.0, float(b[2]) + float(b[4]) * 0.5),
			"corner", zid)
		n += 1


func _inside_any_building(p: Vector3, margin: float) -> bool:
	for b: Array in BUILDINGS:
		if p.x > float(b[1]) - margin and p.x < float(b[1]) + float(b[3]) + margin \
				and p.z > float(b[2]) - margin and p.z < float(b[2]) + float(b[4]) + margin:
			return true
	return false


func _add_poi(node_name: String, pos: Vector3, type: String, zone: String) -> void:
	var marker := Marker3D.new()
	marker.name = node_name
	marker.position = pos
	marker.set_meta("poi_type", type)
	marker.set_meta("zone_id", zone)
	marker.add_to_group("wander_poi")
	add_child(marker)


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
	if source != null:
		source.add_faces(mesh.get_faces(), Transform3D(Basis.IDENTITY, pos))
