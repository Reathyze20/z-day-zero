extends Node3D
## Kousač (0.0.3c Proměna a útěk): skriptovaná tmavě rudá kapsle, ne zombie. Nemá smysly
## ani AI, nemá kolizi (hráče neblokuje a neublíží mu). Doběhne po navmesh k sousedovi,
## kousne (`bit`), chvíli stojí, odběhne zpátky na místo, kde se objevil, a zmizí.

const Brain := preload("res://scripts/neighbour/neighbour_brain.gd")

## Kousač právě kousl (doběhl do dosahu).
signal bit(biter: Node3D)

enum Phase { IDLE, RUN_IN, LINGER, RUN_OUT }

## Na kolik metrů se kousač „dotkne“ bodu cesty nebo místa zmizení.
const WAYPOINT_REACH: float = 0.25

var phase: Phase = Phase.IDLE
var _spawn: Vector3
var _target: Vector3
var _speed: float = 6.0
var _linger: float = 0.6
var _reach: float = 1.0
var _linger_left: float = 0.0
var _path: PackedVector3Array = PackedVector3Array()
var _path_i: int = 0
var _path_ready: bool = false


## Spustí scénku: z `spawn` běží rychlostí `speed` k `target`, kousne v dosahu `reach`,
## stojí `linger` s a vrátí se do `spawn`.
func run(spawn: Vector3, target: Vector3, speed: float, linger: float, reach: float) -> void:
	_spawn = spawn
	_target = target
	_speed = speed
	_linger = linger
	_reach = reach
	global_position = spawn
	_face(target)
	phase = Phase.RUN_IN
	_path_ready = false


func _physics_process(delta: float) -> void:
	match phase:
		Phase.RUN_IN:
			if Brain.bite_landed(_flat_distance(global_position, _target), _reach):
				phase = Phase.LINGER
				_linger_left = _linger
				_face(_target)
				bit.emit(self)
			else:
				_step(delta, _target)
		Phase.LINGER:
			_linger_left -= delta
			if _linger_left <= 0.0:
				phase = Phase.RUN_OUT
				_path_ready = false
		Phase.RUN_OUT:
			if _flat_distance(global_position, _spawn) <= WAYPOINT_REACH:
				queue_free()
			else:
				_step(delta, _spawn)


## Krok k `goal` po navmesh (cestu spočítá, až je mapa připravená; jinak rovně).
func _step(delta: float, goal: Vector3) -> void:
	if not _path_ready:
		var map := get_world_3d().navigation_map
		if NavigationServer3D.map_get_iteration_id(map) > 0:
			_path = NavigationServer3D.map_get_path(map, global_position, goal, true)
			_path_i = 0
			_path_ready = true
	var next := goal
	if _path_ready:
		while _path_i < _path.size() and _flat_distance(global_position, _path[_path_i]) < WAYPOINT_REACH:
			_path_i += 1
		if _path_i < _path.size():
			next = _path[_path_i]
	var to := Vector3(next.x - global_position.x, 0.0, next.z - global_position.z)
	var step := _speed * delta
	if to.length() <= step:
		global_position = Vector3(next.x, global_position.y, next.z)
	else:
		global_position += to.normalized() * step
	if to.length() > 0.01:
		rotation.y = atan2(-to.x, -to.z)


func _face(pos: Vector3) -> void:
	var to := pos - global_position
	if Vector2(to.x, to.z).length() > 0.01:
		rotation.y = atan2(-to.x, -to.z)


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
