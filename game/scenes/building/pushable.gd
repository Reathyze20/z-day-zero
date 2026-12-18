class_name Pushable
extends CharacterBody3D
## Tlačitelný nábytek (0.0.7 Domov, docs/design/domov.md, pravidla 13–20). Greybox kvádr v rozměrech
## `data.size`. Hýbe se jen kinematicky (`move_and_collide` proti zdem, nábytku a zombiím): nikdy neprojde
## zdí a nikdy nepostrčí zombii, narazí a zastaví se (16). Stojí ve vrstvě světa, takže blokuje hráče
## i zombie (19). Skupina `pushable`: otvor ho počítá do výdrže, když ho blokuje (17). Poloha jde přes
## `Events.furniture_moved` do `BuildingDiff` (20).

const WORLD_LAYER: int = 1
const WALL_LAYER: int = 2
const ZOMBIE_LAYER: int = 4
## Kolize je zvednutá nad podlahu, aby vodorovný posun neškrtal o zem.
const LIFT: float = 0.03
## Kolikrát se zbytek posunu smí svézt po překážce (zeď), než věc zastaví.
const SLIDES: int = 2
const COLOR := Color(0.42, 0.28, 0.16)
## Cuknutí při úderu do otvoru ve stupni „praská“ (Domov 33): délka (s) a výchylka (m), jen vzhled.
const TWITCH_TIME: float = 0.18
const TWITCH_AMOUNT: float = 0.03

@export var data: ItemData
## Trvalé id pro `BuildingDiff` (prázdné = poloha se neukládá).
@export var furniture_id: String = ""
## Výchozí poloha z plánu (kam ji vrátí bot nebo nový pokus bez rozdílu).
var home: Transform3D = Transform3D.IDENTITY

var _shape: CollisionShape3D
var _mesh: MeshInstance3D
var _mesh_rest: Vector3 = Vector3.ZERO
var _twitch_left: float = 0.0


func _ready() -> void:
	add_to_group("pushable")
	add_to_group("bump_prop")
	collision_layer = WORLD_LAYER
	collision_mask = WORLD_LAYER | WALL_LAYER | ZOMBIE_LAYER
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var size := data.size if data != null else Vector3.ONE
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = COLOR
	mat.roughness = 1.0
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	mi.material_override = mat
	mi.position.y = size.y * 0.5
	add_child(mi)
	_mesh = mi
	_mesh_rest = mi.position
	set_process(false)
	_shape = CollisionShape3D.new()
	_shape.name = "Shape"
	var box := BoxShape3D.new()
	box.size = Vector3(size.x, size.y - LIFT, size.z)
	_shape.shape = box
	_shape.position.y = LIFT + (size.y - LIFT) * 0.5
	add_child(_shape)


func mass() -> float:
	return data.mass if data != null else 1.0


## Poloviční rozměry půdorysu (lokální X, Z) jako v `BarricadeLogic.blocks_opening`.
func half_extents() -> Vector2:
	var size := data.size if data != null else Vector3.ONE
	return Vector2(size.x, size.z) * 0.5


## Posune věc o `motion` (vodorovně). Naráží na zdi, nábytek, postavy; po zdi se svézt smí, o zombii se
## zastaví (nikdy ji nepostrčí). Vrací skutečný posun.
func push_by(motion: Vector3) -> Vector3:
	motion.y = 0.0
	var start := global_position
	var rest := motion
	for i in SLIDES + 1:
		if rest.length() < 0.00001:
			break
		var hit := move_and_collide(rest)
		if hit == null:
			break
		var other := hit.get_collider() as CollisionObject3D
		if other != null and (other.collision_layer & ZOMBIE_LAYER) != 0:
			break
		var n := hit.get_normal()
		n.y = 0.0
		if n.length() < 0.001:
			break
		rest = hit.get_remainder().slide(n.normalized())
		rest.y = 0.0
	var moved := global_position - start
	moved.y = 0.0
	return moved


## Cuknutí při úderu do otvoru, který věc blokuje (Domov 33, stupeň „praská“). Hýbe jen modelem, ne kolizí.
func twitch() -> void:
	if _mesh == null:
		return
	_twitch_left = TWITCH_TIME
	set_process(true)


func _process(delta: float) -> void:
	_twitch_left = maxf(_twitch_left - delta, 0.0)
	if _twitch_left <= 0.0:
		_mesh.position = _mesh_rest
		set_process(false)
		return
	var k := _twitch_left / TWITCH_TIME
	_mesh.position = _mesh_rest + Vector3(sin(_twitch_left * 70.0), 0.0, cos(_twitch_left * 55.0)) * TWITCH_AMOUNT * k


## Odsunutí při povolení otvoru (pravidlo 5): stejná kinematika, pak uložit polohu.
func shove(offset: Vector3) -> void:
	push_by(offset)
	commit()


## Postaví věc na místo (plán úrovně, bot) a uloží polohu.
func place(pos: Vector3, yaw: float) -> void:
	global_position = pos
	global_rotation = Vector3(0.0, yaw, 0.0)
	commit()


## Poloha z `BuildingDiff`, když ji má (pravidlo 20). Neukládá znovu.
func restore_from(diff: RefCounted) -> void:
	if furniture_id == "" or diff == null or not bool(diff.call("has_furniture", furniture_id)):
		return
	var f: Dictionary = diff.call("furniture", furniture_id)
	global_position = f["pos"]
	global_rotation = Vector3(0.0, float(f["yaw"]), 0.0)


## Konec tlačení nebo odsunutí: poloha do rozdílu budov.
func commit() -> void:
	Events.furniture_moved.emit(self, furniture_id, global_position, global_rotation.y)
