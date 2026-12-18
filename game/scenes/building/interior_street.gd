extends Node3D
## Testovací ulice interiérů (0.0.5a, nejlevnější test kap. 7.4): tři kvádrové budovy podél ulice
## (dům 1 patro, dům 2 patra, malý bytový dům 3 patra) s interiéry z plánu, navigace ulice se napeče
## z terénu a hranolů budov, interiéry se na ni napojí odkazy ve vstupních dveřích. Bez města.
## Změny dveří drží `BuildingDiff` (pravidlo 46); F4 přestaví interiéry ze seedu a z rozdílů.

const Plan := preload("res://scripts/building/building_plan.gd")
const BuildingDiff := preload("res://scripts/building/building_diff.gd")
const Build := preload("res://scripts/building/building_build.gd")

const WORLD_LAYER: int = 1
const SEED: int = 1
## [id, typ, patra, x0, z0, šířka x, hloubka z]; vstupní dveře uprostřed jižní strany (k ulici, +z).
const BUILDINGS: Array = [
	["dum1", "rodinny_dum", 1, -26.0, -11.0, 10.0, 8.0],
	["dum2", "rodinny_dum", 2, -8.0, -12.0, 12.0, 9.0],
	["byty3", "bytovy_dum_maly", 3, 12.0, -13.0, 16.0, 10.0],
]
const GROUND_SIZE := Vector2(90.0, 50.0)
## Tlačitelný nábytek (0.0.7 Domov, pravidla 13–20): [id budovy, id nábytku]. Skříň stojí u vstupní stěny vedle
## dveří (přisunout ji před dveře je posun o ~1 m podél stěny), na první volné straně; jinak v chodbě za dveřmi.
const PUSHABLE_SCENE := "res://scenes/building/pushable.tscn"
const FURNITURE: Array = [["dum1", "dum1/skrin"]]
## Testovací byt (Domov 38, `docs/levels/domov_byt.json`): domov má i zadní dveře do dvora (sever, −z), stůl
## a 4 prkna s kladivem v pokojích daleko od vstupu. Předměty: [id dat, x, z, natočení]; `stul` je z `STUL_DATA`.
const HOME_ID := "dum1"
const BACK_DOORS: Array = ["dum1"]
const STUL_DATA := "res://data/furniture/stul.tres"
const ITEM_SCENE := "res://scenes/items/pickup_item.tscn"
const HOME_ITEMS: Array = [
	["stul", -18.5, -5.0, 0.0],
	["prkna", -19.6, -8.6, 0.0],
	["prkna", -19.2, -8.6, 0.0],
	["prkna", -18.8, -8.6, 0.0],
	["prkna", -18.4, -8.6, 0.0],
	["hammer", -18.0, -7.6, 0.0],
]
const WALL_MASK: int = 2
const OBSTACLE_H: float = 40.0

var diff: RefCounted = BuildingDiff.new()
var interiors: Dictionary = {}
## id nábytku → `Pushable` (žije v ulici, F4 ho nepřestaví; poloha je v `diff`).
var furniture: Dictionary = {}
var _region: NavigationRegion3D


func _ready() -> void:
	build()
	Events.door_state_changed.connect(_on_door_state_changed)
	Events.door_pry_changed.connect(_on_door_pry_changed)
	Events.barricade_changed.connect(_on_barricade_changed)
	Events.curtain_changed.connect(_on_curtain_changed)
	Events.furniture_moved.connect(_on_furniture_moved)


## Hranoly budov podle `BUILDINGS`: {id: {footprint, floors, slots, type}}.
static func building_specs() -> Dictionary:
	var out := {}
	for b: Array in BUILDINGS:
		var x0: float = b[3]
		var z0: float = b[4]
		var w: float = b[5]
		var d: float = b[6]
		var fp := PackedVector2Array([Vector2(x0, z0), Vector2(x0 + w, z0), Vector2(x0 + w, z0 + d),
			Vector2(x0, z0 + d)])
		var slots: Array = [[Vector2(x0 + w * 0.5, z0 + d), Vector2(0.0, 1.0)]]
		if BACK_DOORS.has(b[0]):
			slots.append([Vector2(x0 + w * 0.5, z0), Vector2(0.0, -1.0)])
		out[b[0]] = {"footprint": fp, "floors": b[2], "type": b[1], "slots": slots}
	return out


## Vstupní dveře budovy k ulici (normála nejvíc do +z); zadní dveře do dvora jsou druhé vstupní.
func main_entry(building_id: String) -> Door:
	var interior: Interior = interiors.get(building_id)
	if interior == null:
		return null
	var best: Door = null
	for did: String in interior.doors:
		var d := interior.doors[did] as Door
		if d.is_entry and (best == null or d.normal().z > best.normal().z):
			best = d
	return best


func build() -> void:
	_region = NavigationRegion3D.new()
	_region.name = "StreetNav"
	add_child(_region)
	var source := NavigationMeshSourceGeometryData3D.new()
	var ground := _ground()
	source.add_faces((ground.get_child(0) as MeshInstance3D).mesh.get_faces(), ground.transform)
	var specs := building_specs()
	for id: String in specs:
		var s: Dictionary = specs[id]
		var fp: PackedVector2Array = s["footprint"]
		var r := Rect2(fp[0], fp[2] - fp[0])
		# Hranol vysoký 40 m: navigace na jeho střeše je daleko od všech pater (nechytí se jí nic).
		var h := OBSTACLE_H
		var box := BoxMesh.new()
		box.size = Vector3(r.size.x, h, r.size.y)
		source.add_faces(box.get_faces(), Transform3D(Basis.IDENTITY,
			Vector3(r.get_center().x, h * 0.5, r.get_center().y)))
	var nav := NavigationMesh.new()
	nav.agent_radius = 0.35
	nav.agent_height = 1.75
	nav.cell_size = 0.25
	nav.cell_height = 0.25
	NavigationServer3D.bake_from_source_geometry_data(nav, source)
	_region.navigation_mesh = nav
	spawn_interiors()
	_spawn_furniture()
	_spawn_home_items()


## (Znovu) postaví interiéry ze seedu a rozdílů (F4 a test „zahodit, vytvořit, stejný stav“).
func spawn_interiors() -> void:
	for id: String in interiors:
		var old: Node = interiors[id]
		if is_instance_valid(old):
			remove_child(old)
			old.queue_free()
			Events.interior_dropped.emit(id)
	interiors.clear()
	var specs := building_specs()
	var rules := get_tree().get_first_node_in_group("interiors_rules")
	var tune: Dictionary = rules.call("plan_tune") if rules != null else {}
	for id: String in specs:
		var s: Dictionary = specs[id]
		var plan := Plan.make(s["footprint"], int(s["floors"]), s["slots"], String(s["type"]), SEED, id, tune)
		var interior := Interior.new()
		interior.setup(plan, SEED, diff)
		add_child(interior)
		interiors[id] = interior
		Events.interior_spawned.emit(id)


func _spawn_furniture() -> void:
	for f: Array in FURNITURE:
		var interior: Interior = interiors.get(f[0])
		if interior == null:
			continue
		var door := main_entry(String(f[0]))
		if door == null:
			continue
		var cab := (load(PUSHABLE_SCENE) as PackedScene).instantiate() as Pushable
		cab.furniture_id = String(f[1])
		cab.name = String(f[1]).replace("/", "_")
		add_child(cab)
		var spots := _furniture_spots(door, cab.half_extents())
		cab.global_transform = spots[0]
		cab.home = cab.global_transform
		furniture[cab.furniture_id] = cab
		_settle_furniture.call_deferred(cab, spots)


## Stůl, prkna a kladivo v bytě (Domov 38). Leží v ulici jako běžné předměty (F4 interiér přestaví, je nevrací).
func _spawn_home_items() -> void:
	for it: Array in HOME_ITEMS:
		var item := (load(ITEM_SCENE) as PackedScene).instantiate() as Node3D
		var id := String(it[0])
		item.name = "HomeItem_%s_%d" % [id, get_child_count()]
		item.set("data", load(STUL_DATA if id == "stul" else "res://data/items/%s.tres" % id))
		item.position = Vector3(float(it[1]), 0.0, float(it[2]))
		item.rotation.y = float(it[3])
		add_child(item)


## Kandidáti polohy skříně u dveří `door`: u vstupní stěny vpravo a vlevo od dveří (natočená podél stěny),
## pak v chodbě za dveřmi napříč i podél.
func _furniture_spots(door: Door, half: Vector2) -> Array[Transform3D]:
	var n := door.normal()
	var t := door.global_transform.basis.x
	t.y = 0.0
	t = t.normalized()
	var width := float((door.call("barricade_frame") as Dictionary)["width"])
	var yaw := door.global_rotation.y
	var base := Vector3(door.global_position.x, door.global_position.y, door.global_position.z)
	var along := basis_yaw(yaw)
	var across := basis_yaw(yaw + PI * 0.5)
	var out: Array[Transform3D] = []
	for side in [1.0, -1.0]:
		out.append(Transform3D(along, base - n * (Build.WALL_T * 0.5 + half.y + 0.05)
			+ t * side * (width * 0.5 + half.x + 0.15)))
	out.append(Transform3D(along, base - n * (Build.WALL_T * 0.5 + half.y + 1.6)))
	out.append(Transform3D(across, base - n * (Build.WALL_T * 0.5 + half.x + 1.2)))
	return out


static func basis_yaw(yaw: float) -> Basis:
	return Basis(Vector3.UP, yaw)


## Po prvním fyzikálním kroku (kolize interiéru jsou v prostoru) dá skříň na první volné místo, pak polohu
## z `BuildingDiff`, má-li ji.
func _settle_furniture(cab: Pushable, spots: Array[Transform3D]) -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_instance_valid(cab):
		return
	var space := get_world_3d().direct_space_state
	var size: Vector3 = cab.data.size if cab.data != null else Vector3.ONE
	var box := BoxShape3D.new()
	box.size = Vector3(size.x - 0.02, size.y - 0.1, size.z - 0.02)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.collision_mask = WORLD_LAYER | WALL_MASK
	q.exclude = [cab.get_rid()]
	for spot in spots:
		q.transform = Transform3D(spot.basis, spot.origin + Vector3(0.0, size.y * 0.5, 0.0))
		if space.intersect_shape(q, 1).is_empty():
			cab.global_transform = spot
			break
	cab.home = cab.global_transform
	cab.restore_from(diff)


func _ground() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.position = Vector3(0.0, -0.5, 0.0)
	body.collision_layer = WORLD_LAYER
	var mesh := BoxMesh.new()
	mesh.size = Vector3(GROUND_SIZE.x, 1.0, GROUND_SIZE.y)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.36, 0.40, 0.33)
	mat.roughness = 1.0
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	body.add_child(mi)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = mesh.size
	shape.shape = box
	body.add_child(shape)
	_region.add_child(body)
	return body


func _unhandled_input(event: InputEvent) -> void:
	if OS.is_debug_build() and event.is_action_pressed("scenario_restart"):
		spawn_interiors()


func find_door(door_id: String) -> Door:
	for id: String in interiors:
		var interior: Interior = interiors[id]
		if is_instance_valid(interior) and interior.doors.has(door_id):
			return interior.doors[door_id]
	return null


func _on_door_state_changed(_building_id: String, door_id: String, _state: int, _actor: Node3D) -> void:
	var door := find_door(door_id)
	if door != null:
		diff.call("record", door_id, door.state, door.pried, door.pry_progress)


func _on_door_pry_changed(_player: Node3D, door: Node3D, _started: bool, _progress: float) -> void:
	var d := door as Door
	if d != null:
		diff.call("record", d.door_id, d.state, d.pried, d.pry_progress)


## Barikáda otvoru do rozdílu budov (Domov, pravidlo 4).
func _on_barricade_changed(_opening: Node3D, opening_id: String, damage: float, boards: int, glass: bool) -> void:
	if opening_id != "":
		diff.call("record_opening", opening_id, damage, boards, glass)


## Závěs okna do rozdílu budov (0.0.9b, pravidlo 38).
func _on_curtain_changed(opening_id: String, covered: bool) -> void:
	if opening_id != "":
		diff.call("record_curtain", opening_id, covered)


## Poloha nábytku do rozdílu budov (Domov, pravidlo 20).
func _on_furniture_moved(_furniture: Node3D, furniture_id: String, pos: Vector3, yaw: float) -> void:
	if furniture_id != "":
		diff.call("record_furniture", furniture_id, pos, yaw)
