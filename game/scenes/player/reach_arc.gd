extends Node3D
## Výseč dosahu na zemi (obrana kolo 2, pravidlo 38): plochý poloprůhledný klín kolem hráče
## s poloměrem = dosah drženého předmětu (bez tolerance) a úhlem `tune_hit_arc`. Míří ke kurzoru,
## během švihu do zamčeného směru, při zásahu krátce blikne bíle. Vidět je i mimo debug build.
## Sekce 12.3 (pravidlo 89): se zombií v dosahu je jasnější, když připravený úder čeká, je žlutá.
## Sekce 14 (pravidlo 108): nápřah do hlavy plní výseč od hráče ven (`set_charge`), plně nabitá je červená.
## Řídí ji `Melee` (`show_arc`, `flash`), sama jen kreslí. Ve světových souřadnicích (`top_level`).

const Logic := preload("res://scripts/player/melee_logic.gd")

const SEGMENTS: int = 24
## Výška nad zemí, ať výseč nebliká se zemí, m.
const HEIGHT: float = 0.02
## Greybox barvy: klidová světle šedá, záblesk zásahu bílý.
const COLOR: Color = Color(0.85, 0.85, 0.8, 0.25)
const IN_REACH_COLOR: Color = Color(0.85, 0.85, 0.8, 0.45)
const READY_COLOR: Color = Color(1.0, 0.85, 0.2, 0.5)
const FLASH_COLOR: Color = Color(1.0, 1.0, 1.0, 0.75)
## Nápřah do hlavy (pravidlo 108): nabíjení oranžové, plně nabito červené. Kreslí se kousek nad výsečí.
const CHARGE_COLOR: Color = Color(1.0, 0.55, 0.1, 0.45)
const CHARGE_FULL_COLOR: Color = Color(1.0, 0.15, 0.1, 0.65)
const CHARGE_LIFT: float = 0.005

var _mesh: ArrayMesh
var _instance: MeshInstance3D
var _material: StandardMaterial3D
## Poloměr a úhel, pro které je postavená geometrie (přestaví se jen při změně).
var _built: Vector2 = Vector2(-1.0, -1.0)
var _flash_left: float = 0.0
## Stav nastavený z `Melee` (`set_state`): zombie v dosahu, připravený úder čeká.
var _in_reach: bool = false
var _waiting: bool = false
## Nabití nápřahu 0–1 (`set_charge`) a jeho výseč (stejná geometrie, zmenšená).
var _charge: float = 0.0
var _charge_instance: MeshInstance3D
var _charge_material: StandardMaterial3D


func _ready() -> void:
	top_level = true
	_mesh = ArrayMesh.new()
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.albedo_color = COLOR
	_instance = MeshInstance3D.new()
	_instance.name = "ArcMesh"
	_instance.mesh = _mesh
	_instance.material_override = _material
	_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_instance)
	_charge_material = _material.duplicate() as StandardMaterial3D
	_charge_instance = MeshInstance3D.new()
	_charge_instance.name = "ChargeMesh"
	_charge_instance.mesh = _mesh
	_charge_instance.material_override = _charge_material
	_charge_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_charge_instance.position = Vector3(0.0, CHARGE_LIFT, 0.0)
	_charge_instance.visible = false
	add_child(_charge_instance)
	visible = false


## Jeden snímek výseče: `on` = hráč drží předmět. `delta` odpočítává záblesk.
func show_arc(on: bool, at: Vector3, yaw: float, reach: float, arc_deg: float, delta: float) -> void:
	_flash_left = maxf(_flash_left - delta, 0.0)
	visible = on
	if not on:
		return
	var key := Vector2(reach, arc_deg)
	if not key.is_equal_approx(_built):
		_rebuild(reach, arc_deg)
	global_position = Vector3(at.x, at.y + HEIGHT, at.z)
	rotation = Vector3(0.0, yaw, 0.0)
	_material.albedo_color = state_color(Logic.arc_state(_in_reach, _waiting, _flash_left > 0.0))
	var k := charge_scale(_charge)
	_charge_instance.visible = k > 0.0
	if k > 0.0:
		_charge_instance.scale = Vector3(k, 1.0, k)
		_charge_material.albedo_color = charge_color(_charge)


## Měřítko výseče nabití (pravidlo 108): 0 nic, 1 celý dosah.
static func charge_scale(fraction: float) -> float:
	return clampf(fraction, 0.0, 1.0)


## Barva výseče nabití: nabíjí se oranžově, plně nabitá je červená (pravidlo 108).
static func charge_color(fraction: float) -> Color:
	return CHARGE_FULL_COLOR if fraction >= 1.0 else CHARGE_COLOR


## Barva výseče pro stav (pravidlo 89).
static func state_color(state: Logic.ArcState) -> Color:
	match state:
		Logic.ArcState.FLASH:
			return FLASH_COLOR
		Logic.ArcState.READY:
			return READY_COLOR
		Logic.ArcState.IN_REACH:
			return IN_REACH_COLOR
	return COLOR


## Stav z `Melee`: `in_reach` = živá zombie v kuželu do dosahu + tolerance, `swing_waiting` = úder čeká (BUG-26: ne `ready`, to stíní signál `Node.ready`).
func set_state(in_reach: bool, swing_waiting: bool) -> void:
	_in_reach = in_reach
	_waiting = swing_waiting


## Nabití nápřahu 0–1 z `Melee` (0 = výseč nabití skrytá).
func set_charge(fraction: float) -> void:
	_charge = fraction


## Bliknutí při zásahu na `duration` s.
func flash(duration: float) -> void:
	_flash_left = maxf(duration, 0.0)


func is_flashing() -> bool:
	return _flash_left > 0.0


func _rebuild(reach: float, arc_deg: float) -> void:
	_built = Vector2(reach, arc_deg)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = Logic.arc_fan(reach, arc_deg, SEGMENTS)
	_mesh.clear_surfaces()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
