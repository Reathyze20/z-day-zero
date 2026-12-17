extends Node3D
## Hřiště pohybu (Tělo a útěk, pravidlo 76, F6 scénář „pohyb“): žádné zombie, jen hráč a překážky
## z `scripts/level/movement_course.gd` (sloupy 1 × 1 a 2 × 2 m, řada aut, nízký plot, slalom,
## rovinka 30 m s čarou po metru) na dlaždicích se sloupky (pravidlo 74). Geometrie vzniká v kódu.
## F4 = hráč zpět na start (a nové měření pohybu), F6 = zpět do scénáře proměny s menu scénářů,
## F7 = hřiště se zombiemi (jako z arény). Navmesh se nepeče, zombie tu nejsou.

const Course := preload("res://scripts/level/movement_course.gd")
const Floor := preload("res://scripts/level/floor_pattern.gd")
const ArenaScript := preload("res://scenes/level/zombie_arena.gd")
const VaultableScript := preload("res://scenes/level/vaultable.gd")

## Barvy greyboxu jako v aréně (zdi, vysoký a nízký kryt).
const WALL_COLOR := Color(0.55, 0.55, 0.57)
const CAR_COLOR := Color(0.62, 0.56, 0.48)
const LOW_COLOR := Color(0.48, 0.38, 0.26)
## Čára rovinky: šířka (m) a výška nad dlaždicemi, ať nebliká.
const LINE_WIDTH: float = 0.06
const LINE_LIFT: float = 0.01

var _built: bool = false


func _ready() -> void:
	build()
	# Až po `_ready` hráče (stojí ve scéně za tímto uzlem).
	_reset_players.call_deferred()
	set_process_unhandled_input(OS.is_debug_build())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("scenario_restart"):
		_reset_players()
		Events.attempt_started.emit(0, false)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("debug_scenarios"):
		get_tree().change_scene_to_file(ArenaScript.SCENARIO_SCENE)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("debug_switch_mode"):
		get_tree().change_scene_to_file(ArenaScript.PLAYGROUND_SCENE)
		get_viewport().set_input_as_handled()


## Postaví zem, obvodové zdi, dlaždice, překážky a čáry rovinky (jednou).
func build() -> void:
	if _built:
		return
	_built = true
	var side := 2.0 * Course.HALF
	_add_box("Ground", Vector3(0.0, -0.5, 0.0), Vector3(side + 10.0, 1.0, side + 10.0),
		Color(0.36, 0.42, 0.30), ArenaScript.WORLD_LAYER)
	var h := Course.WALL_HEIGHT
	var walls: Array = [
		[0.0, -Course.HALF - 0.25, side + 1.0, 0.5, h], [0.0, Course.HALF + 0.25, side + 1.0, 0.5, h],
		[-Course.HALF - 0.25, 0.0, 0.5, side + 1.0, h], [Course.HALF + 0.25, 0.0, 0.5, side + 1.0, h],
	]
	for i in walls.size():
		_add_block("Wall%d" % i, walls[i], WALL_COLOR,
			ArenaScript.WORLD_LAYER | ArenaScript.WALL_LAYER | ArenaScript.ACOUSTIC_LAYER)
	Floor.build(self, Vector3.ZERO, Vector2(side, side), Course.HALF, ArenaScript.WORLD_LAYER)
	for i in Course.PILLARS.size():
		_add_block("Pillar%d" % i, Course.PILLARS[i], WALL_COLOR, ArenaScript.WORLD_LAYER | ArenaScript.WALL_LAYER)
	for i in Course.CARS.size():
		_add_block("Car%d" % i, Course.CARS[i], CAR_COLOR, ArenaScript.WORLD_LAYER | ArenaScript.WALL_LAYER)
	for i in Course.SLALOM.size():
		_add_block("Slalom%d" % i, Course.SLALOM[i], LOW_COLOR, ArenaScript.WORLD_LAYER)
	# Plot je přelezitelný (Vaultable s hranou a zvýrazněním jako na hřišti).
	var fence: Array = Course.FENCE
	var fence_body: StaticBody3D = VaultableScript.new()
	fence_body.set("size", Vector3(fence[2], fence[4], fence[3]))
	_add_block("Fence", fence, LOW_COLOR, ArenaScript.WORLD_LAYER, fence_body)
	_add_lines()


## Hráči (co-op vedle sebe) na start hřiště, čelem podél rovinky.
func _reset_players() -> void:
	var offset := 0.0
	for node in get_tree().get_nodes_in_group("player"):
		if node.has_method("reset_to"):
			node.call("reset_to", Course.START + Vector3(0.0, 0.0, offset))
			offset -= 1.0


## Bílé čáry přes pruh rovinky po metru (jen vzhled, bez kolize).
func _add_lines() -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(LINE_WIDTH, 0.005, Course.LANE_WIDTH)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.WHITE
	mat.roughness = 1.0
	var lines: Array[Vector3] = Course.line_positions()
	for i in lines.size():
		var mi := MeshInstance3D.new()
		mi.name = "Line%d" % i
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = lines[i] + Vector3(0.0, LINE_LIFT, 0.0)
		add_child(mi)


## Kvádr ve formátu arény [střed X, střed Z, šířka X, hloubka Z, výška] postavený na zem.
func _add_block(node_name: String, b: Array, color: Color, layers: int, body: StaticBody3D = null) -> void:
	_add_box(node_name, Vector3(b[0], float(b[4]) * 0.5, b[1]), Vector3(b[2], b[4], b[3]), color, layers, body)


func _add_box(node_name: String, pos: Vector3, size: Vector3, color: Color, layers: int,
		body: StaticBody3D = null) -> void:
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
	add_child(body)
