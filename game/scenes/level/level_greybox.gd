extends Node3D
## Greybox úroveň postavená v kódu: zem, silnice, budovy z kvádrů.
## Pokud pipeline vygenerovala model z art/assets.toml, umístí ho sem taky,
## ať je hned vidět, že Blender → Godot funguje.

const GROUND_SIZE := 160.0

## [střed X, střed Z, šířka, hloubka, výška]
const BUILDINGS: Array = [
	[-14.0, -10.0, 10.0, 8.0, 6.0],   # rodinný dům
	[-14.0, 10.0, 12.0, 10.0, 4.0],   # obchod
	[14.0, -14.0, 8.0, 8.0, 9.0],     # bytovka
	[16.0, 6.0, 10.0, 6.0, 3.5],      # garáže
	[-30.0, -2.0, 6.0, 6.0, 5.0],     # trafika / hospoda
	[30.0, 22.0, 14.0, 10.0, 7.0],    # škola
]

## Vygenerované modely: [cesta, pozice, natočení Y ve stupních]
const GENERATED: Array = [
	["res://assets/models/panelak_8p.glb", Vector3(0.0, 0.0, -38.0), 0.0],
	["res://assets/models/panelak_4p_zeleny.glb", Vector3(-36.0, 0.0, -30.0), 90.0],
	["res://assets/models/panelak_12p_vezak.glb", Vector3(34.0, 0.0, -36.0), 0.0],
]

var _mat_ground := _flat(Color(0.36, 0.42, 0.30))
var _mat_road := _flat(Color(0.22, 0.22, 0.24))
var _mat_building := _flat(Color(0.55, 0.55, 0.57))


func _ready() -> void:
	_add_box("Ground", Vector3(0, -0.5, 0), Vector3(GROUND_SIZE, 1.0, GROUND_SIZE), _mat_ground)
	_add_box("RoadNS", Vector3(0, 0.01, 0), Vector3(7.0, 0.02, GROUND_SIZE), _mat_road, false)
	_add_box("RoadEW", Vector3(0, 0.01, 0), Vector3(GROUND_SIZE, 0.02, 7.0), _mat_road, false)
	for i in BUILDINGS.size():
		var b: Array = BUILDINGS[i]
		_add_box("Building%d" % i, Vector3(b[0], b[4] * 0.5, b[1]), Vector3(b[2], b[4], b[3]), _mat_building)
	for g: Array in GENERATED:
		_place_generated(g[0], g[1], g[2])


func _add_box(node_name: String, pos: Vector3, size: Vector3, mat: Material, collide := true) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	if not collide:
		mi.name = node_name
		mi.position = pos
		add_child(mi)
		return
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(mi)
	body.add_child(shape)
	add_child(body)


func _place_generated(path: String, pos: Vector3, yaw_deg: float) -> void:
	if not ResourceLoader.exists(path):
		push_warning("Model %s ještě není vygenerovaný (spusť ZDZ: Build all assets)." % path)
		return
	var scene := load(path) as PackedScene
	if scene == null:
		return
	var inst := scene.instantiate() as Node3D
	inst.position = pos
	inst.rotation_degrees.y = yaw_deg
	add_child(inst)
	# Jednoduchá kolize podle obalového kvádru modelu.
	var aabb := _combined_aabb(inst)
	if aabb.size != Vector3.ZERO:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = aabb.size
		shape.shape = box
		shape.position = aabb.get_center()
		body.add_child(shape)
		inst.add_child(body)


func _combined_aabb(root: Node3D) -> AABB:
	var result := AABB()
	var first := true
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var local_xf := root.global_transform.affine_inverse() * m.global_transform if root.is_inside_tree() else m.transform
		var box := local_xf * m.get_aabb()
		result = box if first else result.merge(box)
		first = false
	return result


static func _flat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 1.0
	return m
