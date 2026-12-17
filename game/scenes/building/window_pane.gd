extends StaticBody3D
## Okno (Interiéry 24–27): sklo jen ve vrstvě 1 (zrak a hluk projdou, pohyb ne). Stav `WindowState`,
## v 0.0.5a jen INTACT. Zombie, která hráče vidí oknem a nemá k němu cestu, do okna bouchá
## (skupina `bang_barrier`, stejné rozhraní jako `Door`). Okno nepovolí.
## Uzel leží ve středu skla, lokální +Z je normála ven (nastaví `Interior`).

enum WindowState { INTACT, BROKEN, BOARDED }

const SHAKE_TIME: float = 0.2

var window_id: String = ""
var state: int = WindowState.INTACT
## Výška spodní hrany okna nad středem uzlu (záporná), m.
var sill_offset: float = 0.0
var _shake_left: float = 0.0
var _rest: Vector3 = Vector3.ZERO


func _ready() -> void:
	add_to_group("window")
	add_to_group("bang_barrier")
	_rest = position


func blocks() -> bool:
	return state != WindowState.BROKEN


func normal() -> Vector3:
	var n := global_transform.basis.z
	n.y = 0.0
	return n.normalized()


## Popis pro bouchání (`DoorLogic.bang_barrier`): střed otvoru, normála, spodní hrana okna.
func bang_info() -> Dictionary:
	return {"pos": global_position, "normal": normal(), "sill": global_position.y + sill_offset, "node": self,
		"window": true}


## Úder zombie (pravidlo 26): sklo se zachvěje, okno nepovolí. Hluk vysílá zombie.
func bang(_zombie: Node3D) -> void:
	_shake_left = SHAKE_TIME
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	if _shake_left <= 0.0:
		position = _rest
		set_physics_process(false)
		return
	_shake_left = maxf(_shake_left - delta, 0.0)
	position = _rest + basis.z * sin(_shake_left * 80.0) * 0.02
