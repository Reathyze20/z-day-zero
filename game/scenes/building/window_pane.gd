extends StaticBody3D
## Okno (Interiéry 24–27): sklo jen ve vrstvě 1 (zrak a hluk projdou, pohyb ne). Stav `WindowState`.
## Zombie, která hráče vidí oknem a nemá k němu cestu, do okna bouchá (skupina `bang_barrier`, stejné
## rozhraní jako `Door`). Od 0.0.7 (Domov) má okno barikádu: sklo má výdrž, úder ho rozbije (BROKEN),
## přibitá prkna ho drží (BOARDED, blokuje zrak oběma směry, pravidlo 10).
## Uzel leží ve středu skla, lokální +Z je normála ven (nastaví `Interior`).

enum WindowState { INTACT, BROKEN, BOARDED }

const BarricadeLogic := preload("res://scripts/building/barricade_logic.gd")
const OpeningBarricade := preload("res://scenes/building/opening_barricade.gd")
const WindowCurtain := preload("res://scenes/building/window_curtain.gd")

const SHAKE_TIME: float = 0.2
const WORLD_LAYER: int = 1

var window_id: String = ""
var state: int = WindowState.INTACT
## Výška spodní hrany okna nad středem uzlu (záporná), m.
var sill_offset: float = 0.0
## Šířka a výška skla (m), nastaví `Interior`.
var width: float = 1.0
var height: float = 1.2
var barricade: OpeningBarricade
## Závěs (0.0.9b): na každém okně, i rozbitém; nenabízí se na zatlučeném.
var curtain: WindowCurtain
var _shake_left: float = 0.0
var _rest: Vector3 = Vector3.ZERO


func _ready() -> void:
	add_to_group("window")
	add_to_group("bang_barrier")
	_rest = position
	barricade = OpeningBarricade.new()
	barricade.name = "Barricade"
	barricade.opening_id = window_id
	barricade.glass = state != WindowState.BROKEN
	add_child(barricade)
	curtain = WindowCurtain.new()
	curtain.name = "Curtain"
	curtain.opening_id = window_id
	curtain.width = width
	curtain.height = height
	curtain.position.z = 0.02
	add_child(curtain)
	_sync()


func curtain_offered() -> bool:
	return state != WindowState.BOARDED


## Brání okno v průchodu a bouchání má smysl (sklo nebo prkna)?
func blocks() -> bool:
	return barricade.blocks() if barricade != null else state != WindowState.BROKEN


func barricade_base_hp(t: Dictionary) -> float:
	return BarricadeLogic.window_base_hp(barricade.glass if barricade != null else true, t)


func barricade_frame() -> Dictionary:
	return {"width": width, "bottom": sill_offset, "top": -sill_offset, "board_z": -0.06}


## Sklo povolilo (pravidlo 6): okno BROKEN, sklo zmizí.
func barricade_broken() -> void:
	_sync()


func barricade_refresh() -> void:
	_sync()


## Stav a kolize skla podle barikády: prkna → BOARDED, jinak celé (INTACT) nebo rozbité (BROKEN).
func _sync() -> void:
	if barricade == null:
		return
	if barricade.boards > 0:
		state = WindowState.BOARDED
	else:
		state = WindowState.INTACT if barricade.glass else WindowState.BROKEN
	collision_layer = WORLD_LAYER if barricade.glass else 0
	# Domov 28: rozbitým oknem bez prken jde lézt (skupina jen u takových, zombie neprochází všechna okna).
	if climbable():
		add_to_group("climbable_window")
	elif is_in_group("climbable_window"):
		remove_from_group("climbable_window")
	for c in get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).visible = barricade.glass


## Jde oknem lézt (Domov 28)? Rozbité sklo bez prken. Dosah zombie (spodní hrana) hlídá zombie.
func climbable() -> bool:
	return state == WindowState.BROKEN


func normal() -> Vector3:
	var n := global_transform.basis.z
	n.y = 0.0
	return n.normalized()


## Popis pro bouchání (`DoorLogic.bang_barrier`): střed otvoru, normála, spodní hrana okna.
func bang_info() -> Dictionary:
	return {"pos": global_position, "normal": normal(), "sill": global_position.y + sill_offset, "node": self,
		"window": true}


## Úder zombie (pravidlo 26, Domov 23): sklo se zachvěje a barikáda dostane poškození. Hluk úderu vysílá
## zombie. Vrací true, když okno povolilo.
func bang(zombie: Node3D) -> bool:
	_shake_left = SHAKE_TIME
	set_physics_process(true)
	return barricade.hit(zombie) if barricade != null else false


func _physics_process(delta: float) -> void:
	if _shake_left <= 0.0:
		position = _rest
		set_physics_process(false)
		return
	_shake_left = maxf(_shake_left - delta, 0.0)
	position = _rest + basis.z * sin(_shake_left * 80.0) * 0.02
