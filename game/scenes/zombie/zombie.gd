extends CharacterBody3D
## Infikovaný (milník 0.0.3): bloudí, slyší hluk, vidí v kuželu, pronásleduje, hledá
## a chytí hráče. Rozhodování je v ZombieBrain (čisté funkce), tady je jen scéna:
## smysly (paprsky proti zdím), pohyb po navmesh a barva kapsle podle stavu.
## Hráče bere jen přes skupinu `player`, hluk jen přes `Events.noise_emitted`.

const Brain := preload("res://scripts/zombie/zombie_brain.gd")
const Stamina := preload("res://scripts/player/stamina.gd")

## Fyzikální vrstva zdí (bit 2): paprsek zraku a sluchu se ptá jen na ni.
const WALL_MASK: int = 2
## Výška „očí“ a uší pro paprsky (zdi a překážky jsou vyšší).
const SENSE_HEIGHT: float = 1.0
## Rozhlížení v SEARCH je tolikrát pomalejší než běžné otáčení.
const LOOK_AROUND_FACTOR: float = 0.2

@export_range(0.5, 2.0, 0.05) var tune_wander_speed: float = 1.0
@export_range(3.0, 20.0, 0.5) var tune_wander_radius: float = 8.0
@export_range(0.0, 6.0, 0.1) var tune_wander_pause_min: float = 1.0
@export_range(0.0, 6.0, 0.1) var tune_wander_pause_max: float = 3.0
@export_range(1.5, 3.5, 0.05) var tune_investigate_speed: float = 2.2
@export_range(3.5, 6.5, 0.05) var tune_chase_speed: float = 4.5
@export_range(4.5, 6.5, 0.05) var tune_burst_speed: float = 6.0
@export_range(1.0, 5.0, 0.1) var tune_burst_duration: float = 3.0
@export_range(2.0, 15.0, 0.5) var tune_burst_cooldown: float = 6.0
@export_range(0.0, 1.0, 0.05) var tune_notice_time: float = 0.35
@export_range(0.5, 6.0, 0.1) var tune_lose_sight_time: float = 2.5
@export_range(2.0, 15.0, 0.5) var tune_search_time: float = 6.0
@export_range(0.5, 2.0, 0.05) var tune_arrive_distance: float = 1.0
@export_range(6.0, 30.0, 0.5) var tune_sight_range: float = 14.0
@export_range(20.0, 80.0, 1.0) var tune_sight_half_angle: float = 45.0
@export_range(0.2, 1.0, 0.05) var tune_sight_sneak_factor: float = 0.5
@export_range(0.0, 4.0, 0.1) var tune_sense_radius: float = 1.5
@export_range(0.5, 2.0, 0.05) var tune_hearing_factor: float = 1.0
@export_range(0.0, 1.0, 0.05) var tune_wall_muffle: float = 0.5
@export_range(0.0, 0.5, 0.01) var tune_hearing_error: float = 0.15
@export_range(0.0, 8.0, 0.5) var tune_search_extrapolate: float = 3.0
@export_range(2.0, 15.0, 0.5) var tune_turn_speed: float = 6.0
@export_range(0.5, 2.0, 0.05) var tune_attack_distance: float = 1.0
@export_range(0.5, 5.0, 0.1) var tune_grab_duration: float = 2.0
## Po uvolnění hráče je zombie chvíli „omámená“ (nevidí), jinak by ho hned chytila znovu.
@export_range(0.0, 4.0, 0.1) var tune_post_grab_daze: float = Brain.POST_GRAB_DAZE_DEFAULT

var state: Brain.State = Brain.State.WANDER
## Poslední známá pozice hráče (viděná nebo slyšená) a zda nějaká je.
var last_known: Vector3 = Vector3.ZERO
var has_last_known: bool = false
## Směr, kterým hráč naposledy utíkal (vodorovně).
var last_dir: Vector3 = Vector3.ZERO
var facing_yaw: float = 0.0
## Poslední slyšený hluk (pro debug): pozice, poloměr po zeslabení, čas v s od události.
var last_noise_pos: Vector3 = Vector3.ZERO
var last_noise_radius: float = 0.0
var last_noise_age: float = INF

## Proměna souseda (0.0.3c): zombie dovstávala po `activate()`. Soused podle toho rozhodne,
## jestli rovnou honí (`start_chase`). Lokální signál, posluchač je jen ten, kdo aktivoval.
signal risen(zombie: Node3D)
## Je zombie ve hře hned od startu scény? Aréna 0.0.3c ji nechává spát až do proměny souseda.
@export var start_active: bool = true
## Aktivní zombie je vidět, má kolizi, vnímá a hýbe se. Neaktivní je skrytá a mimo skupinu `zombie`.
var active: bool = true
var _rise_left: float = 0.0
var _rise_total: float = 0.0
var _collision_layer_on: int = 0
var _collision_mask_on: int = 0
@onready var _visual: Node3D = $Visual

var _home: Vector3
var _rng := RandomNumberGenerator.new()
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _target_pos: Vector3 = Vector3.ZERO
var _has_target: bool = false
var _path: PackedVector3Array = PackedVector3Array()
var _path_i: int = 0
var _path_ready: bool = false
var _pending_noise_valid: bool = false
var _pending_noise: Vector3 = Vector3.ZERO
var _notice_progress: float = 0.0
var _lost_time: float = 0.0
var _search_time_left: float = 0.0
var _search_looking: bool = false
var _search_extra_target: Vector3 = Vector3.ZERO
var _search_look_elapsed: float = 0.0
var _attack_time_left: float = 0.0
var _pause_left: float = 0.0
var _burst_elapsed: float = INF
var _since_last_burst: float = INF
var _look_dir: float = 1.0
var _daze_left: float = 0.0
var _material: StandardMaterial3D

@onready var _body: MeshInstance3D = $Visual/Body


func _ready() -> void:
	add_to_group("zombie")
	add_to_group("tunable")
	_rng.randomize()
	_home = global_position
	_material = StandardMaterial3D.new()
	_body.material_override = _material
	_apply_color()
	_start_wander_pause()
	Events.noise_emitted.connect(_on_noise)
	_collision_layer_on = collision_layer
	_collision_mask_on = collision_mask
	if not start_active:
		deactivate()


func _physics_process(delta: float) -> void:
	if _rise_left > 0.0:
		_tick_rise(delta)
		return
	last_noise_age += delta
	_burst_elapsed += delta
	_since_last_burst += delta
	_daze_left = maxf(_daze_left - delta, 0.0)

	var players := _player_nodes()
	var sight := _sense_players(players)
	var target: Node3D = sight["target"]
	if _daze_left > 0.0:
		target = null
	var sees: bool = target != null
	var heard := _pending_noise_valid

	if sees:
		_notice_progress += delta
	else:
		_notice_progress = 0.0
	if state == Brain.State.CHASE:
		_lost_time = Brain.update_lose_timer(_lost_time, sees, heard, delta)
	else:
		_lost_time = 0.0

	_tick_state_timers(delta)
	if state == Brain.State.CHASE:
		_update_last_known(target, heard)

	var distance := INF
	if sees:
		distance = _flat_distance(global_position, target.global_position)
	var inputs := {
		"sees_target": sees,
		"heard_noise": heard,
		"notice_progress": _notice_progress,
		"notice_time": tune_notice_time,
		"lost_time": _lost_time,
		"lose_sight_time": tune_lose_sight_time,
		"search_time_left": _search_time_left if _search_looking else tune_search_time,
		"arrived": _arrived(),
		"distance_to_target": distance,
		"attack_distance": tune_attack_distance,
		"attack_time_left": _attack_time_left,
	}
	var previous := state
	var result := Brain.next_state(state, inputs)
	var next: Brain.State = result["state"]
	if heard and next == Brain.State.INVESTIGATE:
		_update_investigate_target(_pending_noise)
	if next != previous:
		_enter_state(next, previous, target)
		if result["emit_caught"] and target != null:
			_grab(target)
	_pending_noise_valid = false

	_move(delta, target)
	_apply_gravity_and_slide(delta)


## Hráči ve skupině `player` (co-op: žádný není „ten jediný“).
func _player_nodes() -> Array[Node3D]:
	var result: Array[Node3D] = []
	for node in get_tree().get_nodes_in_group("player"):
		var p := node as Node3D
		if p != null:
			result.append(p)
	return result


## Vybere nejbližšího hráče, kterého zombie vidí. Vrací {"target": Node3D nebo null}.
func _sense_players(players: Array[Node3D]) -> Dictionary:
	var positions: Array[Vector3] = []
	var seen: Array = []
	var eye := global_position + Vector3(0.0, SENSE_HEIGHT, 0.0)
	for p in players:
		positions.append(p.global_position)
		var sneaking := false
		var pl := p as Player
		if pl != null:
			sneaking = pl.current_mode == Stamina.Mode.SNEAK
		var range_m := Brain.sight_range(tune_sight_range, sneaking, tune_sight_sneak_factor)
		var target_eye := p.global_position + Vector3(0.0, SENSE_HEIGHT, 0.0)
		var in_view := Brain.can_see(eye, facing_yaw, p.global_position, range_m,
			deg_to_rad(tune_sight_half_angle), tune_sense_radius, false)
		# Paprsek jen pro kandidáty, kteří by jinak byli vidět (šetří fyziku).
		seen.append(in_view and not _wall_between(eye, target_eye))
	var idx := Brain.closest_visible(global_position, positions, seen)
	return {"target": players[idx] if idx >= 0 else null}


func _wall_between(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, WALL_MASK)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _on_noise(noise_pos: Vector3, radius: float) -> void:
	if radius <= 0.0 or state == Brain.State.ATTACK:
		return
	var eye := global_position + Vector3(0.0, SENSE_HEIGHT, 0.0)
	var wall := _wall_between(eye, Vector3(noise_pos.x, global_position.y + SENSE_HEIGHT, noise_pos.z))
	if not Brain.can_hear(global_position, noise_pos, radius, tune_hearing_factor, wall, tune_wall_muffle):
		return
	var effective := radius * tune_hearing_factor * (tune_wall_muffle if wall else 1.0)
	last_noise_pos = noise_pos
	last_noise_radius = effective
	last_noise_age = 0.0
	var perceived := Brain.noisy_target(noise_pos, global_position, tune_hearing_error, _rng)
	# Z více hluků v jednom kroku platí ten nejbližší.
	if not _pending_noise_valid or _flat_distance(global_position, perceived) < _flat_distance(global_position, _pending_noise):
		_pending_noise = perceived
	_pending_noise_valid = true


func _tick_state_timers(delta: float) -> void:
	match state:
		Brain.State.ATTACK:
			_attack_time_left = maxf(_attack_time_left - delta, 0.0)
		Brain.State.SEARCH:
			if _search_looking:
				_search_time_left = maxf(_search_time_left - delta, 0.0)
				_search_look_elapsed += delta
			elif _arrived():
				_search_looking = true
				_search_time_left = tune_search_time
				_search_look_elapsed = 0.0
				_search_extra_target = Brain.search_target(last_known, last_dir, tune_search_extrapolate)
		Brain.State.WANDER:
			if _pause_left > 0.0:
				_pause_left = maxf(_pause_left - delta, 0.0)


func _update_last_known(target: Node3D, heard: bool) -> void:
	if target != null:
		var previous := last_known
		last_known = target.global_position
		has_last_known = true
		var body := target as CharacterBody3D
		var flat := Vector3(body.velocity.x, 0.0, body.velocity.z) if body != null else Vector3.ZERO
		if flat.length() > 0.2:
			last_dir = flat.normalized()
		elif previous.distance_to(last_known) > 0.05:
			last_dir = Vector3(last_known.x - previous.x, 0.0, last_known.z - previous.z).normalized()
		_set_target(last_known)
	elif heard:
		last_known = _pending_noise
		has_last_known = true
		_set_target(last_known)


## Nový slyšený hluk přepíše cíl, když zombie nešetřila, je blíž než dosavadní cíl
## nebo je dosavadní cíl dosažen.
func _update_investigate_target(noise: Vector3) -> void:
	var replace := state != Brain.State.INVESTIGATE or not _has_target or _arrived() \
		or _flat_distance(global_position, noise) < _flat_distance(global_position, _target_pos)
	if replace:
		_set_target(noise)
		last_known = noise
		has_last_known = true


func _enter_state(next: Brain.State, previous: Brain.State, target: Node3D) -> void:
	state = next
	_apply_color()
	match next:
		Brain.State.WANDER:
			if previous == Brain.State.SEARCH:
				_home = global_position
			_start_wander_pause()
		Brain.State.INVESTIGATE:
			pass  # cíl nastavil _update_investigate_target (hluk vyvolal přechod)
		Brain.State.CHASE:
			_lost_time = 0.0
			if target != null:
				last_known = target.global_position
				has_last_known = true
				_set_target(last_known)
			if Brain.burst_ready(_since_last_burst, tune_burst_cooldown):
				_since_last_burst = 0.0
				_burst_elapsed = 0.0
		Brain.State.SEARCH:
			_search_looking = false
			_search_time_left = tune_search_time
			_search_look_elapsed = 0.0
			if has_last_known:
				_set_target(last_known)
			_look_dir = 1.0 if _rng.randf() < 0.5 else -1.0
		Brain.State.ATTACK:
			_attack_time_left = tune_grab_duration
			_has_target = false
	if previous == Brain.State.ATTACK:
		_daze_left = tune_post_grab_daze
		_notice_progress = 0.0


func _grab(target: Node3D) -> void:
	var player := target as Player
	if player != null:
		player.grab(tune_grab_duration)
	last_known = target.global_position
	has_last_known = true
	last_dir = Vector3.ZERO
	Events.player_grabbed.emit(target, self)


func _start_wander_pause() -> void:
	_has_target = false
	_pause_left = _rng.randf_range(tune_wander_pause_min, maxf(tune_wander_pause_min, tune_wander_pause_max))
	_look_dir = 1.0 if _rng.randf() < 0.5 else -1.0


# --- Pohyb ---------------------------------------------------------------

func _move(delta: float, target: Node3D) -> void:
	var move_dir := Vector3.ZERO
	var speed := 0.0
	var face_target := Vector3.ZERO
	var has_face_target := false
	match state:
		Brain.State.WANDER:
			if _pause_left > 0.0:
				facing_yaw += _look_dir * tune_turn_speed * LOOK_AROUND_FACTOR * delta
			else:
				if not _has_target:
					_set_target(Brain.pick_wander_target(_home, tune_wander_radius, _rng))
				if _arrived():
					_start_wander_pause()
				else:
					speed = tune_wander_speed
		Brain.State.INVESTIGATE:
			if _has_target and not _arrived():
				speed = tune_investigate_speed
		Brain.State.CHASE:
			speed = Brain.chase_speed(_burst_elapsed, {
				"burst_speed": tune_burst_speed, "burst_duration": tune_burst_duration,
				"chase_speed": tune_chase_speed,
			})
			if _has_target and _arrived() and target == null:
				speed = 0.0
		Brain.State.SEARCH:
			if not _search_looking:
				if _has_target:
					speed = tune_investigate_speed
			else:
				var third := tune_search_time / 3.0
				if _search_look_elapsed < third and _search_extra_target != last_known:
					_set_target(_search_extra_target)
					if not _arrived():
						speed = tune_investigate_speed
				else:
					facing_yaw += _look_dir * tune_turn_speed * LOOK_AROUND_FACTOR * delta
		Brain.State.ATTACK:
			if target != null:
				face_target = target.global_position
				has_face_target = true
	# Reakční doba: zombie zastaví a otočí se ke zjištěnému hráči.
	if target != null and state != Brain.State.CHASE and state != Brain.State.ATTACK:
		face_target = target.global_position
		has_face_target = true
		speed = 0.0

	if speed > 0.0 and _has_target:
		_ensure_path()
		var waypoint: Variant = _advance_path()
		if waypoint != null:
			var next_pos: Vector3 = waypoint
			var flat := Vector3(next_pos.x - global_position.x, 0.0, next_pos.z - global_position.z)
			if flat.length() > 0.01:
				move_dir = flat.normalized()
	velocity.x = move_dir.x * speed
	velocity.z = move_dir.z * speed

	if has_face_target:
		_turn_towards(face_target.x - global_position.x, face_target.z - global_position.z, delta)
	elif move_dir != Vector3.ZERO:
		_turn_towards(move_dir.x, move_dir.z, delta)
	rotation.y = facing_yaw


func _turn_towards(dx: float, dz: float, delta: float) -> void:
	var wanted := atan2(-dx, -dz)
	var diff := angle_difference(facing_yaw, wanted)
	var step := tune_turn_speed * delta
	facing_yaw += clampf(diff, -step, step)


func _apply_gravity_and_slide(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = 0.0
	move_and_slide()


func _set_target(pos: Vector3) -> void:
	if _has_target and _target_pos.distance_squared_to(pos) < 0.0001:
		return
	_target_pos = pos
	_has_target = true
	_path_ready = false
	_ensure_path()


## Spočítá cestu po navmesh (až je mapa připravená). Používá přímo NavigationServer3D:
## navmesh leží kousek nad podlahou a NavigationAgent3D měří 3D vzdálenost k bodům cesty,
## takže by je zombie nikdy „nedosáhla“. Vodorovné sledování bodů je spolehlivější.
func _ensure_path() -> void:
	if _path_ready or not _has_target:
		return
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) <= 0:
		return
	_path = NavigationServer3D.map_get_path(map, global_position, _target_pos, true)
	_path_i = 0
	_path_ready = true


## Další bod cesty (vodorovně dál než 0,35 m od zombie) nebo null, když je cesta dojitá.
func _advance_path() -> Variant:
	while _path_i < _path.size() and _flat_distance(global_position, _path[_path_i]) < 0.35:
		_path_i += 1
	if _path_i >= _path.size():
		return null
	return _path[_path_i]


## Došla zombie k cíli? Blízko, nebo ji navigace označila za hotovou (cíl mimo síť).
func _arrived() -> bool:
	if not _has_target:
		return false
	if _flat_distance(global_position, _target_pos) <= tune_arrive_distance:
		return true
	return _path_ready and _advance_path() == null


func _apply_color() -> void:
	_material.albedo_color = Brain.STATE_COLORS[state]


## Časovač pro debug: reakce / ztráta stopy / hledání (jinak 0).
func debug_timer() -> float:
	match state:
		Brain.State.CHASE:
			return _lost_time
		Brain.State.SEARCH:
			return _search_time_left if _search_looking else 0.0
		Brain.State.ATTACK:
			return _attack_time_left
	return _notice_progress


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- Aktivace (0.0.3c Proměna a útěk) -------------------------------------
# Uzel se nikdy nevytváří znovu (zůstanou hodnoty z F1), jen se vypíná a zapíná.

## Uspí zombii: skrytá, bez kolize, smyslů a pohybu, mimo skupinu `zombie` (zůstává `tunable`).
func deactivate() -> void:
	active = false
	_rise_left = 0.0
	visible = false
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	remove_from_group("zombie")
	set_physics_process(false)
	if Events.noise_emitted.is_connected(_on_noise):
		Events.noise_emitted.disconnect(_on_noise)
	_visual.rotation = Vector3.ZERO
	_visual.position = Vector3.ZERO


## Probudí zombii na `at` natočenou na `yaw`. Nejdřív `rise_time` s vstává (nehýbe se,
## nevidí, neslyší), pak je ve WANDER v plné síle a vyšle `risen`.
func activate(at: Vector3, yaw: float, rise_time: float) -> void:
	global_position = at
	facing_yaw = yaw
	rotation.y = yaw
	_home = at
	_reset_brain()
	active = true
	visible = true
	collision_layer = _collision_layer_on
	collision_mask = _collision_mask_on
	add_to_group("zombie")
	set_physics_process(true)
	_rise_total = maxf(rise_time, 0.0)
	_rise_left = _rise_total
	if _rise_left > 0.0:
		_apply_rise_pose()
	else:
		_finish_rise()


## Okamžitá honička bez reakční doby, s úvodním sprintem (proměněný soused vidí hráče blízko).
func start_chase(target: Node3D) -> void:
	if not active or target == null:
		return
	_daze_left = 0.0
	_since_last_burst = INF
	_notice_progress = tune_notice_time
	_enter_state(Brain.State.CHASE, state, target)


## Šetření na `pos` bez slyšeného hluku (proměněný soused tuší hráče za zdí, pravidlo 9 z 0.0.3c).
func start_investigate(pos: Vector3) -> void:
	if not active:
		return
	_daze_left = 0.0
	_update_investigate_target(pos)
	_enter_state(Brain.State.INVESTIGATE, state, null)


## Vstává? (F3 souseda ukazuje zbývající čas.)
func rise_time_left() -> float:
	return _rise_left


func _tick_rise(delta: float) -> void:
	_rise_left = maxf(_rise_left - delta, 0.0)
	velocity.x = 0.0
	velocity.z = 0.0
	_apply_gravity_and_slide(delta)
	if _rise_left > 0.0:
		_apply_rise_pose()
	else:
		_finish_rise()


## Greybox vstání: tělo se zvedá z polohy na zemi (překlopené dopředu) do stoje.
func _apply_rise_pose() -> void:
	var lying := _rise_left / _rise_total if _rise_total > 0.0 else 0.0
	lying = lying * lying  # nejdřív se prudce zvedne, pak se dorovná
	_visual.rotation.x = -PI * 0.5 * lying
	_visual.position.y = 0.35 * lying


func _finish_rise() -> void:
	_rise_left = 0.0
	_visual.rotation = Vector3.ZERO
	_visual.position = Vector3.ZERO
	if not Events.noise_emitted.is_connected(_on_noise):
		Events.noise_emitted.connect(_on_noise)
	risen.emit(self)


## Čistý start mozku po probuzení: WANDER kolem `_home`, žádné staré stopy, hluky ani časovače.
func _reset_brain() -> void:
	state = Brain.State.WANDER
	_apply_color()
	last_known = Vector3.ZERO
	has_last_known = false
	last_dir = Vector3.ZERO
	last_noise_radius = 0.0
	last_noise_age = INF
	velocity = Vector3.ZERO
	_has_target = false
	_path_ready = false
	_pending_noise_valid = false
	_notice_progress = 0.0
	_lost_time = 0.0
	_search_time_left = 0.0
	_search_looking = false
	_search_look_elapsed = 0.0
	_attack_time_left = 0.0
	_burst_elapsed = INF
	_since_last_burst = INF
	_daze_left = 0.0
	_start_wander_pause()
