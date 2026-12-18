extends Node3D
## První proměna ve městě se šířením (0.0.10 kolo H, docs/design/start_a_finale.md, pravidla 33–35).
## Na trasu start → dveře domova, do `tune_first_turn_route_frac` její délky, postaví dvojici soused + kousač
## z 0.0.3c (`neighbour.tscn`). Proměnu spustí, když je startovní zóna aspoň v nervozitě a platí spouštěč
## 0.0.3c (soused v záběru, hráč do `tune_trigger_radius`); nejpozději `tune_first_turn_timeout_s` (osa)
## od nervozity, když soused není v záběru. Kousač vzniká mimo záběr kamery na trase. Po proměně soused
## i kousač přejdou do poolu `SpreadDirector` (`adopt`) a počítají se do hustoty zóny jako ostatní zombie.
## Rozhoduje `FirstTurnLogic`, tady je jen scéna.

const Ft := preload("res://scripts/neighbour/first_turn_logic.gd")
const Model := preload("res://scripts/spread/spread_model.gd")
const CityLevel := preload("res://scenes/level/city_level.gd")
const NeighbourScript := preload("res://scenes/neighbour/neighbour.gd")
const NeighbourScene := preload("res://scenes/neighbour/neighbour.tscn")
const ZombieScene := preload("res://scenes/zombie/zombie.tscn")

## Odstupy (m po trase) od souseda, odkud může kousač přiběhnout; bere se nejbližší, který kamera nevidí.
const BITER_OFFSETS: PackedFloat32Array = [14.0, 20.0, 28.0]
## Výška bodu pro test záběru kamery (m).
const VIEW_HEIGHT: float = 1.0

@export var level_path: NodePath
@export var director_path: NodePath
## Kde na trase start → domov soused stojí (podíl její délky); blíž domovu je jistější až po nervozitě.
@export_range(0.3, 0.7, 0.05) var tune_first_turn_route_frac: float = 0.5
## Pojistka: nejpozději tolik s (na ose šíření) od nervozity se soused promění mimo dohled.
@export_range(120.0, 400.0, 10.0) var tune_first_turn_timeout_s: float = 240.0

var neighbour: NeighbourScript = null
var _zombie: Zombie = null
var _biter: Zombie = null
var _level: CityLevel = null
var _director: SpreadDirector = null
var _route: PackedVector2Array = PackedVector2Array()
var _route_dist: float = 0.0
var _nervous_at: float = -1.0
var _fired: bool = false
var _key: Array = []


func _ready() -> void:
	add_to_group("tunable")
	_level = get_node_or_null(level_path) as CityLevel
	_director = get_node_or_null(director_path) as SpreadDirector
	Events.zone_state_changed.connect(_on_zone_state)
	Events.neighbour_turned.connect(_on_neighbour_turned)
	Events.attempt_started.connect(_on_attempt_started)


func _physics_process(_delta: float) -> void:
	if _director == null or _level == null or not _level.is_built() or _director.model.is_empty():
		return
	var key: Array = [int(_director.seed_value), _director.start_zone, _level.plan.get("center"), tune_first_turn_route_frac]
	if key != _key and _director.start_zone != &"":
		_key = key
		_rebuild()
	var t: float = Model.axis_time(_director.model, _director.tune_spread_speed)
	if t < _nervous_at:
		_nervous_at = -1.0  # šíření se rozběhlo znovu
	if neighbour == null or _fired or not is_instance_valid(neighbour):
		return
	var since: float = t - _nervous_at if _nervous_at >= 0.0 else 0.0
	if Ft.should_start(_nervous_at >= 0.0, neighbour.trigger_condition_met(), since, tune_first_turn_timeout_s,
			neighbour.in_camera_view()):
		_fired = true
		neighbour.trigger_now()


## Pravidlo 33: nová dvojice na trase; stará (i s přebranými zombie) se zahodí.
func _rebuild() -> void:
	_clear()
	_fired = false
	_nervous_at = -1.0
	var state: Dictionary = (_director.model["state"] as Dictionary)
	if int(state.get(_director.start_zone, 0)) >= Model.ZoneState.NERVOUS:
		_nervous_at = Model.axis_time(_director.model, _director.tune_spread_speed)
	var routes: Array = _level.plan.get("routes", [])
	if routes.is_empty() or (routes[0] as PackedVector2Array).size() < 2:
		push_warning("První proměna: seed nemá trasu start → domov, soused se nepostaví")
		return
	_route = routes[0]
	var p: Dictionary = Ft.point_on_route(_route, tune_first_turn_route_frac)
	_route_dist = float(p["dist"])
	_zombie = _make_zombie("TurnZombie")
	_biter = _make_zombie("TurnBiter")
	var at: Vector2 = p["pos"]
	neighbour = NeighbourScene.instantiate() as NeighbourScript
	neighbour.name = "Neighbour"
	neighbour.position = Vector3(at.x, 0.0, at.y)
	neighbour.zombie_path = NodePath("../TurnZombie")
	neighbour.biter_path = NodePath("../TurnBiter")
	neighbour.auto_trigger = false
	neighbour.biter_stays = true
	neighbour.biter_spawn_picker = _pick_biter_spawn
	add_child(neighbour)
	print("[první proměna] soused na trase v %.0f m z %.0f m (%.0f, %.0f)" % [_route_dist,
		_route_dist / maxf(tune_first_turn_route_frac, 0.01), at.x, at.y])


func _make_zombie(zombie_name: String) -> Zombie:
	var z := ZombieScene.instantiate() as Zombie
	z.name = zombie_name
	z.start_active = false
	add_child(z)
	z.remove_from_group("tunable")  # ladění F1 bere z poolu ředitele
	return z


func _clear() -> void:
	for z in [_zombie, _biter]:
		if z != null and is_instance_valid(z):
			_director.unadopt(z)
	for child in get_children():
		remove_child(child)
		child.queue_free()
	neighbour = null
	_zombie = null
	_biter = null


## Pravidlo 33: kousač vzniká mimo záběr; první bod trasy za nebo před sousedem, který kamera nevidí.
func _pick_biter_spawn() -> Vector3:
	var cands: Array[Vector2] = Ft.biter_candidates(_route, _route_dist, BITER_OFFSETS)
	if cands.is_empty():
		return neighbour.global_position + Vector3(BITER_OFFSETS[0], 0.0, 0.0)
	var cam := get_viewport().get_camera_3d()
	var seen: Array[bool] = []
	for c in cands:
		seen.append(cam != null and cam.is_position_in_frustum(Vector3(c.x, VIEW_HEIGHT, c.y)))
	var at: Vector2 = cands[Ft.pick_unseen(seen)]
	return Vector3(at.x, 0.0, at.y)


func _on_zone_state(zone_id: StringName, new_state: int) -> void:
	if _director == null or zone_id != _director.start_zone or _nervous_at >= 0.0 or _director.model.is_empty():
		return
	if new_state >= Model.ZoneState.NERVOUS:
		_nervous_at = Model.axis_time(_director.model, _director.tune_spread_speed)


## Pravidlo 35: po proměně jsou soused i kousač běžné zombie ředitele a počítají se do zóny.
func _on_neighbour_turned(n: Node3D, z: Node3D) -> void:
	if n != neighbour or _director == null:
		return
	_director.adopt(z as Zombie)
	if _biter != null and _biter.active:
		_director.adopt(_biter)


func _on_attempt_started(_index: int, _quick: bool) -> void:
	if _director != null and _level != null and _level.is_built() and not _director.model.is_empty() \
			and _director.start_zone != &"":
		_rebuild()
