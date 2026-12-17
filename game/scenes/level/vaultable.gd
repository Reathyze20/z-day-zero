class_name Vaultable
extends StaticBody3D
## Přelezitelná překážka (Tělo a útěk, pravidla 22–31): nízký plot, zídka do 1,2 m. Kvádr (smí být
## natočený kolem svislé osy) velikosti `size` se středem v uzlu, ve vrstvě světa (překáží v pohybu, výhled nezakryje).
## Navmesh se z ní nepeče, takže cesta zombie vede přes ni; zombie ji přeleze (`zombie.gd`, CLIMB)
## a hráč přeskočí (`player.gd`, akce `vault`). Hráč, který splňuje podmínky směru, zvýrazní hranu
## (`hint`); F3 ukazuje hrany všech přelezitelných překážek.

const Vault := preload("res://scripts/level/vault_logic.gd")

const HINT_COLOR: Color = Color(1.0, 0.95, 0.35)
const DEBUG_COLOR: Color = Color(0.2, 0.95, 1.0, 0.8)
## Pruh na horní hraně: přesah nad překážku a šířka (m).
const STRIP_HEIGHT: float = 0.06
const STRIP_MARGIN: float = 0.04

## Rozměry kvádru (m): X šířka, Y výška, Z hloubka.
@export var size: Vector3 = Vector3(4.0, 0.9, 0.2)

var _hint_strip: MeshInstance3D
var _debug_strip: MeshInstance3D
var _hinted_frame: int = -10
## Bliknutí hrany po mezerníku, který ještě nejde provést (pravidlo 66), zbývající s.
var _flash_left: float = 0.0
## Délka bliknutí (s) a frekvence (Hz).
const FLASH_TIME: float = 0.3
const FLASH_HZ: float = 10.0


func _init() -> void:
	add_to_group("vaultable")


func _ready() -> void:
	_hint_strip = _strip(HINT_COLOR, STRIP_HEIGHT, 0.0)
	_hint_strip.visible = false
	if OS.is_debug_build():
		_debug_strip = _strip(DEBUG_COLOR, STRIP_HEIGHT * 0.5, -0.02)
		_debug_strip.visible = false
	else:
		set_process_unhandled_input(false)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_overlay") and _debug_strip != null:
		_debug_strip.visible = not _debug_strip.visible


func _process(delta: float) -> void:
	# Zvýraznění drží jen tak dlouho, dokud ho některý hráč každý fyzikální snímek žádá (co-op).
	var hinted := Engine.get_physics_frames() - _hinted_frame <= 1
	var flashing := false
	if _flash_left > 0.0:
		_flash_left = maxf(_flash_left - delta, 0.0)
		flashing = fmod((FLASH_TIME - _flash_left) * FLASH_HZ, 1.0) < 0.5
	_hint_strip.visible = flashing or (hinted and _flash_left <= 0.0)


## Střed kvádru ve světě.
func center() -> Vector3:
	return global_position


## Vztah bodu k překážce (`Vault.crossing`); natočený kvádr (šikmý plot ve městě) podle `global_rotation.y`.
func crossing(pos: Vector3) -> Dictionary:
	return Vault.crossing_yawed(center(), size, global_rotation.y, pos)


## Splňuje `pos` s pohybem `move_dir` podmínky přeskoku do `max_distance` od líce (`Vault.can_vault`)?
func can_vault(pos: Vector3, move_dir: Vector3, max_distance: float, max_angle: float) -> bool:
	return Vault.can_vault_yawed(center(), size, global_rotation.y, pos, move_dir, max_distance, max_angle)


## Zvýraznit hranu v tomto snímku (pravidlo 29).
func hint() -> void:
	_hinted_frame = Engine.get_physics_frames()


## Bliknout hranou (pravidlo 66): mezerník u hrany, kde přeskok ještě nejde, dostal odezvu.
func flash() -> void:
	_flash_left = FLASH_TIME


func is_hinted() -> bool:
	return Engine.get_physics_frames() - _hinted_frame <= 1


## Pruh přes horní hranu kvádru (greybox, bez stínu, neosvětlený).
func _strip(color: Color, height: float, lift: float) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size.x + STRIP_MARGIN, height, size.z + STRIP_MARGIN)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0.0, size.y * 0.5 + height * 0.5 + lift, 0.0)
	add_child(mi)
	return mi
