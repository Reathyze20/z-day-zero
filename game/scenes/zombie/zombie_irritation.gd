extends RefCounted
## Podráždění a strhnutí jedné zombie (docs/design/zivy_svet.md, B a C, pravidla 9–19 a 22). Není to
## stav mozku: čítač úrovně 0–2 vedle `lure_source` a příznaky strhnutí. Pravidla jsou v čistých
## `IrritationLogic` a `PullLogic`; tady je stav, hledání sousedek a signály pro záznam.
## Laditelné hodnoty `tune_irritat*` a `tune_pull_*` patří zombii (F1, presety, `SpreadDirector._sync_tune`).

const Irritation := preload("res://scripts/zombie/irritation_logic.gd")
const Pull := preload("res://scripts/zombie/pull_logic.gd")
const Brain := preload("res://scripts/zombie/zombie_brain.gd")

## Jak často běžící zombie hledá sousedku ke strhnutí (s); paprsky výhledu jen pro bližší.
const PULL_SCAN_EVERY: float = 0.25

## Úroveň podráždění (0 klid, 1 ostražitá, 2 podrážděná) a čas do poklesu (s).
var level: int = Irritation.CALM
var timer: float = 0.0
## Druh nejbližšího slyšeného hluku v tomto snímku (`ZombieBrain.NoiseSource`), pro typ zdroje.
var pending_kind: int = Brain.NoiseSource.WORLD
## Za tuto honičku už strhla (pravidlo 18); je strhnutá a nestrhává (pravidlo 19). Obojí do WANDER.
var pull_used: bool = false
var pulled_hop: bool = false

var _z: Zombie
## Okno úrovně 1 z posledního podnětu (zóna podle místa, kde podnět zastihl zombii).
var _window: float = 6.0
var _stim_frame: int = -1
var _scan_left: float = 0.0
## Čekající strhnutí (`_pull_left` < 0 = žádné): za kolik s, kam a kdo strhl.
var _pull_left: float = -1.0
var _pull_at: Vector3 = Vector3.ZERO


func _init(zombie: Zombie) -> void:
	_z = zombie
	_window = zombie.tune_irritation_window


func is_irritated() -> bool:
	return level >= Irritation.IRRITATED


## Podnět (pravidlo 10): hluk, který zombii pošle do INVESTIGATE nebo k pohledu, i světlo (`lure`).
## Nejvýš jednou za fyzikální snímek. Vrací true, když je zombie po podnětu podrážděná (úroveň 2).
func stimulate(lure: int) -> bool:
	var frame := Engine.get_physics_frames()
	if frame == _stim_frame:
		return is_irritated()
	_stim_frame = frame
	_window = Irritation.window(_z.tune_irritation_window, _zone_state(), _z.tune_irritation_zone_factor)
	var before := level
	_apply(Irritation.step(level, timer, true, _window, _z.tune_irritation_hold, 0.0))
	if level > before:
		Events.zombie_irritated.emit(_z, level, Irritation.source_name(pending_kind, lure))
	return is_irritated()


## Návrat do WANDER (pravidla 17 a 19) a reset zombie: klid, nová honička, konec skoku.
## `cancel_pull` zahodí i čekající strhnutí (reset, F4).
func reset(cancel_pull: bool = false) -> void:
	level = Irritation.CALM
	timer = 0.0
	pull_used = false
	pulled_hop = false
	if cancel_pull:
		_pull_left = -1.0


## Jednou za krok mozku: pokles úrovně, dopad čekajícího strhnutí a hledání sousedky ke strhnutí.
func tick(delta: float) -> void:
	if level > Irritation.CALM:
		_apply(Irritation.step(level, timer, false, _window, _z.tune_irritation_hold, delta))
	if _pull_left >= 0.0:
		_pull_left -= delta
		if _pull_left < 0.0:
			_land_pull()
	var speed := Vector2(_z.velocity.x, _z.velocity.z).length()
	if not Pull.can_pull(_z.state == Brain.State.CHASE, speed, _z.tune_pull_min_speed, _z.tune_pull_radius,
			pull_used, pulled_hop):
		_scan_left = 0.0
		return
	_scan_left -= delta
	if _scan_left > 0.0:
		return
	_scan_left = PULL_SCAN_EVERY
	_try_pull()


## Lze tuto zombii teď strhnout (pravidlo 18)? Klidný stav, aktivní, bez skriptu a bez čekajícího strhnutí.
func can_be_pulled() -> bool:
	return Pull.can_be_pulled(_z.state) and _z.active and not _z.scripted and not _z.is_down() \
		and _pull_left < 0.0


## Strhla ji běžící `by`: po zpoždění podrážděné INVESTIGATE k `at` (pravidlo 18). Bez hluku (pravidlo 22).
func receive_pull(at: Vector3, delay_s: float) -> void:
	_pull_at = at
	_pull_left = maxf(delay_s, 0.0)


func _try_pull() -> void:
	var others: Array[Zombie] = []
	var at := PackedVector3Array()
	for node in Actors.zombies(_z.get_tree()):
		var other := node as Zombie
		if other == null or other == _z or other.irritation == null or not other.irritation.can_be_pulled():
			continue
		others.append(other)
		at.append(other.global_position)
	var i := Pull.pick_pull(_z.global_position, at, _z.tune_pull_radius,
		func(k: int) -> bool: return _clear_view(others[k].global_position))
	if i < 0:
		return
	pull_used = true
	# Cíl strhnuté = kam běžící právě míří (cíl pohybu), jinak poslední známé místo hráče.
	var goal: Variant = _z.move_target()
	var dest: Vector3 = _z.last_known if _z.has_last_known else _z.global_position
	if goal != null:
		dest = goal
	var target := others[i]
	target.irritation.receive_pull(dest, Pull.delay(_z.tune_pull_delay_min, _z.tune_pull_delay_max, randf()))
	Events.zombie_pulled.emit(target, _z, Actors.flat_distance(_z.global_position, target.global_position))


## Dopad strhnutí: úroveň 2 a INVESTIGATE s důvodem PULLED, jen když je zombie pořád v klidném stavu.
## Do CHASE přejde jen vlastním smyslem; do návratu do WANDER nestrhává (`pulled_hop`).
func _land_pull() -> void:
	if not Pull.can_be_pulled(_z.state) or not _z.active or _z.scripted:
		return
	level = Irritation.IRRITATED
	timer = _z.tune_irritation_hold
	pulled_hop = true
	Events.zombie_irritated.emit(_z, level, &"pulled")
	_z.enter_irritated(_pull_at, Brain.Reason.PULLED)


## Volný výhled jako u zraku zombie: paprsek zdí (`Zombie.WALL_MASK`) ve výšce očí obou zombií.
func _clear_view(to: Vector3) -> bool:
	var h := Vector3(0.0, Zombie.SENSE_HEIGHT, 0.0)
	var query := PhysicsRayQueryParameters3D.create(_z.global_position + h, to + h, Zombie.WALL_MASK)
	return _z.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Stav zóny šíření v místě zombie (pravidlo 16), -1 = bez šíření (aréna).
func _zone_state() -> int:
	if not _z.is_inside_tree():
		return -1
	var director := _z.get_tree().get_first_node_in_group("spread_director") as SpreadDirector
	return director.zone_state_at(_z.global_position) if director != null else -1


func _apply(r: Dictionary) -> void:
	level = int(r["level"])
	timer = float(r["timer"])
