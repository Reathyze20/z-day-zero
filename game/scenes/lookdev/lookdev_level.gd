extends Node3D
## Greybox úroveň postavená v kódu: zem, silnice, budovy z kvádrů.
## Pokud pipeline vygenerovala model z art/assets.toml, umístí ho sem taky,
## ať je hned vidět, že Blender → Godot funguje.
## Pokus „živá miniatura“: prostředí (zem, silnice, kvádry a vygenerované budovy, ne postavy)
## dostane shader `miniature.gdshader` s procedurálním detailem; hodnoty jsou tune_* (panel F1).

const MINIATURE_SHADER := preload("res://scenes/lookdev/miniature.gdshader")

const GROUND_SIZE := 160.0

## [střed X, střed Z, šířka, hloubka, výška]
## Kvádry „rodinný dům“ a „bytovka“ u hráče nahradily vygenerované rodinné domy (pokus „živá miniatura“).
const BUILDINGS: Array = [
	[-14.0, 10.0, 12.0, 10.0, 4.0],   # obchod
	[16.0, 6.0, 10.0, 6.0, 3.5],      # garáže
	[-30.0, -2.0, 6.0, 6.0, 5.0],     # trafika / hospoda
	[30.0, 22.0, 14.0, 10.0, 7.0],    # škola
]

## Vygenerované modely: [cesta, pozice, natočení Y ve stupních]
const GENERATED: Array = [
	["res://assets/models/panelak_8p.glb", Vector3(0.0, 0.0, -38.0), 0.0],
	["res://assets/models/panelak_4p_zeleny.glb", Vector3(-36.0, 0.0, -30.0), 90.0],
	["res://assets/models/panelak_12p_vezak.glb", Vector3(34.0, 0.0, -36.0), 0.0],
	# Ulice rodinných domů podél silnice S–J, vchodem k silnici (model má vchod na +Z).
	["res://assets/models/rodinny_dum_b.glb", Vector3(-10.0, 0.0, -13.0), 90.0],
	["res://assets/models/rodinny_dum_a.glb", Vector3(-10.0, 0.0, -27.0), 90.0],
	["res://assets/models/rodinny_dum_c.glb", Vector3(10.5, 0.0, -11.0), -90.0],
	["res://assets/models/rodinny_dum_e.glb", Vector3(10.5, 0.0, -25.0), -90.0],
]

## Postavy bez AI jen na pohled (bližší záběr): [cesta, pozice, natočení Y, klip, posun klipu v s]
const FIGURES: Array = [
	# Řada napříč obrazem vedle hráče (0, -22), čelem ke kameře (model má předek na -Z, proto yaw ~225°), jako reference proměny.
	["res://assets/models/postava_hrac.glb", Vector3(-1.6, 0.0, -20.4), 230.0, "idle", 0.7],
	["res://assets/models/zombie_zakladni.glb", Vector3(1.6, 0.0, -23.6), 215.0, "idle", 0.4],
	["res://assets/models/zombie_zakladni.glb", Vector3(3.2, 0.0, -25.4), 240.0, "shamble", 0.0],
]

@export_group("Povrch „miniatura“")
## 0 = původní ploché materiály, 1 = shader „miniatura“.
@export_range(0, 1, 1) var tune_surface_mode: int = 1
## Hustota šumu (opakování na metr).
@export_range(0.01, 0.5, 0.005) var tune_noise_scale: float = 0.08
## Variace jasu barvy ze šumu.
@export_range(0.0, 0.6, 0.01) var tune_noise_color: float = 0.25
## Nerovnost povrchu (výška bumpu v metrech).
@export_range(0.0, 0.1, 0.001) var tune_noise_bump: float = 0.025
## Do jaké výšky (m) tmavne pata stěn.
@export_range(0.1, 4.0, 0.05) var tune_ao_height: float = 1.2
@export_range(0.0, 1.0, 0.01) var tune_ao_strength: float = 0.5
## Zesvětlení ploch odvrácených od kamery (náhrada odřených hran).
@export_range(0.0, 1.0, 0.01) var tune_edge_light: float = 0.3
## Posun odstínu podle instance (radiány kolem šedé osy) a světlosti.
@export_range(0.0, 0.5, 0.01) var tune_hue_shift: float = 0.12
@export_range(0.0, 0.3, 0.01) var tune_value_shift: float = 0.08

var _mat_ground := _flat(Color(0.38, 0.40, 0.24))
var _mat_road := _flat(Color(0.17, 0.17, 0.19))
var _mat_building := _flat(Color(0.72, 0.68, 0.60))
var _noise_tex: NoiseTexture2D
## Shader materiály podle zdrojového materiálu (sdílí je všechny stejné povrchy).
var _miniature_mats: Dictionary = {}
## [MeshInstance3D, index povrchu, ShaderMaterial] pro přepínání tune_surface_mode.
var _surfaces: Array = []
var _applied_key: Array = []


func _ready() -> void:
	add_to_group("tunable")
	_add_box("Ground", Vector3(0, -0.5, 0), Vector3(GROUND_SIZE, 1.0, GROUND_SIZE), _mat_ground)
	_add_box("RoadNS", Vector3(0, 0.01, 0), Vector3(7.0, 0.02, GROUND_SIZE), _mat_road, false)
	_add_box("RoadEW", Vector3(0, 0.01, 0), Vector3(GROUND_SIZE, 0.02, 7.0), _mat_road, false)
	for i in BUILDINGS.size():
		var b: Array = BUILDINGS[i]
		_add_box("Building%d" % i, Vector3(b[0], b[4] * 0.5, b[1]), Vector3(b[2], b[4], b[3]), _mat_building)
	for g: Array in GENERATED:
		_place_generated(g[0], g[1], g[2])
	for f: Array in FIGURES:
		_place_figure(f[0], f[1], f[2], f[3], f[4])
	_setup_miniature()


func _process(_delta: float) -> void:
	_apply_miniature()


## Projde prostředí (vše kromě postav) a každému povrchu připraví shader „miniatura“.
## Barvu převezme z původního materiálu: paletovou texturu (UV do políčka) a barvu albeda.
func _setup_miniature() -> void:
	_noise_tex = NoiseTexture2D.new()
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.02
	noise.fractal_octaves = 4
	_noise_tex.noise = noise
	_noise_tex.width = 256
	_noise_tex.height = 256
	_noise_tex.seamless = true
	_noise_tex.generate_mipmaps = true
	var index := 0
	for child in get_children():
		if child.has_meta("figure"):
			continue
		var inst_seed := instance_seed(index)
		index += 1
		for node in [child] + child.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			mi.set_instance_shader_parameter("instance_seed", inst_seed)
			for s in mi.mesh.get_surface_count():
				_surfaces.append([mi, s, _miniature_for(mi.get_active_material(s))])


func _miniature_for(source: Material) -> ShaderMaterial:
	if _miniature_mats.has(source):
		return _miniature_mats[source]
	var mat := ShaderMaterial.new()
	mat.shader = MINIATURE_SHADER
	mat.set_shader_parameter("noise_tex", _noise_tex)
	var base := source as BaseMaterial3D
	if base:
		mat.set_shader_parameter("base_color", base.albedo_color)
		if base.albedo_texture:
			mat.set_shader_parameter("palette_tex", base.albedo_texture)
	_miniature_mats[source] = mat
	return mat


## Parametry z tune_* do všech shaderů; jen když se změnily (panel F1 je mění za běhu).
func _apply_miniature() -> void:
	var key := [tune_surface_mode, tune_noise_scale, tune_noise_color, tune_noise_bump, tune_ao_height,
		tune_ao_strength, tune_edge_light, tune_hue_shift, tune_value_shift]
	if key == _applied_key:
		return
	_applied_key = key
	for mat: ShaderMaterial in _miniature_mats.values():
		mat.set_shader_parameter("noise_scale", tune_noise_scale)
		mat.set_shader_parameter("noise_color", tune_noise_color)
		mat.set_shader_parameter("noise_bump", tune_noise_bump)
		mat.set_shader_parameter("ao_height", tune_ao_height)
		mat.set_shader_parameter("ao_strength", tune_ao_strength)
		mat.set_shader_parameter("edge_light", tune_edge_light)
		mat.set_shader_parameter("hue_shift", tune_hue_shift)
		mat.set_shader_parameter("value_shift", tune_value_shift)
	for entry: Array in _surfaces:
		var mi := entry[0] as MeshInstance3D
		var override: Material = entry[2] if tune_surface_mode == 1 else null
		# Kvádry mají původní materiál v material_override, modely v materiálu povrchu.
		if mi.material_override and tune_surface_mode == 1:
			mi.set_meta("flat_material", mi.material_override)
			mi.material_override = null
		elif tune_surface_mode == 0 and mi.has_meta("flat_material"):
			mi.material_override = mi.get_meta("flat_material")
		mi.set_surface_override_material(entry[1], override)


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


func _place_figure(path: String, pos: Vector3, yaw_deg: float, clip: String, offset: float) -> void:
	if not ResourceLoader.exists(path):
		return
	var inst := (load(path) as PackedScene).instantiate() as Node3D
	inst.position = pos
	inst.rotation_degrees.y = yaw_deg
	inst.set_meta("figure", true)
	add_child(inst)
	var players := inst.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return
	var anim := players[0] as AnimationPlayer
	if anim.has_animation(clip):
		anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		anim.play(clip)
		anim.seek(offset, true)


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


## Váhy triplanárního vzorkování podle normály ve světě (součet 1). Vyšší `sharpness`
## = ostřejší přechod mezi průměty. Stejný vzorec má `miniature.gdshader`.
static func triplanar_weights(normal: Vector3, sharpness: float) -> Vector3:
	var a := normal.abs()
	var w := Vector3(pow(a.x, sharpness), pow(a.y, sharpness), pow(a.z, sharpness))
	var total := w.x + w.y + w.z
	return w / total if total > 0.0 else Vector3(0.0, 1.0, 0.0)


## Falešné AO u země: násobek jasu 0–1 podle výšky ve světě `y`. U paty svislé plochy
## ztmavne o `strength`, nad `height` metrů nic. Vodorovné plochy (|normal_y| ~ 1) neztmavnou.
static func ground_ao(y: float, normal_y: float, height: float, strength: float) -> float:
	var t := clampf(y / maxf(height, 0.001), 0.0, 1.0)
	var near_ground := 1.0 - t * t * (3.0 - 2.0 * t)
	var a := clampf((absf(normal_y) - 0.5) / 0.4, 0.0, 1.0)
	var vertical := 1.0 - a * a * (3.0 - 2.0 * a)
	return 1.0 - strength * near_ground * vertical


## Seed instance v rozsahu -1..1 z celého čísla (stabilní hash). Shader z něj posune
## odstín a světlost, ať dvě stejné budovy nevypadají jako kopie.
static func instance_seed(id: int) -> float:
	var h := (id * 2654435761 + 0x9E3779B9) & 0xFFFFFFFF
	h ^= h >> 16
	h = (h * 0x45D9F3B) & 0xFFFFFFFF
	h ^= h >> 16
	return float(h) / 4294967295.0 * 2.0 - 1.0


static func _flat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 1.0
	return m
