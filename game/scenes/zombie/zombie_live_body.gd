extends Node3D
## Živý svět, tělo (docs/design/zivy_svet.md, pravidla 1–8 a 20–22): pád o zeď nebo roh, zakopnutí
## o ležící a odstrčení v hloučku. Dítě zombie; zombie ho volá jedním řádkem po `move_and_slide`
## (`after_slide`). Logika je v `FallLogic` a `BodyContact`, tady jen stav, dotazy na svět a projevy.
## Čísla jsou `tune_*` na zombii (panel F1 a úrovně je kopírují z první zombie na ostatní).

const Fall := preload("res://scripts/zombie/fall_logic.gd")
const BodyContact := preload("res://scripts/zombie/body_contact_logic.gd")
const Brain := preload("res://scripts/zombie/zombie_brain.gd")
const Synth := preload("res://scripts/audio/synth.gd")

## Okno historie směru pro úhel zatáčky (s, pravidlo 3).
const TURN_WINDOW: float = 0.3
## Hlouček = zombie do tolika m (pravidlo 3).
const CROWD_RADIUS: float = 1.5
## Kontakt se zdí: normála kolize s tak malou svislou složkou je zeď, ne podlaha (|y| pod tímto).
const WALL_NORMAL_Y: float = 0.5
## Poloměr kapsle zombie (m) a výška paprsků k blízké zdi nad nohama.
const BODY_RADIUS: float = 0.35
const RAY_HEIGHT: float = 0.9
## Jak často (s) rychlá zombie hledá ležící sousedku, o kterou zakopne (pravidlo 20, výkon).
const TRIP_SCAN_INTERVAL: float = 0.1
## Zvuk `tmp_zombie_fall` (jen pro hráče): tupý dopad těla, slyšet do RANGE_M.
const RATE: int = 22050
const SOUND_LENGTH: float = 0.32
const SOUND_HZ: float = 65.0
const SOUND_LP: float = 0.05
const SOUND_NOISE: float = 0.55
const SOUND_SEED: int = 9191
const SOUND_VOLUME_DB: float = -4.0
const SOUND_RANGE_M: float = 25.0

## Vzorky zvuku pádu se spočítají jednou pro všechny zombie.
static var _stream: AudioStreamWAV = null

var zombie: Zombie
## Vlastní hodiny (s); cooldowny jsou časy na nich, takže nezáleží na tom, kdy zombie vznikla.
var _t: float = 0.0
var _history := PackedVector3Array()
var _gap_until: float = 0.0
var _own_until: float = 0.0
var _global_until: float = 0.0
## Pořadí hodu (pravidlo 4): s `rng_seed()` dává deterministický hod.
var _rolls: int = 0
var _trip_scan_left: float = 0.0
## Ležící zombie (instance_id), o které už tahle zakopla (pravidlo 20: jednou na dvojici).
var _tripped_over: Dictionary = {}
var _blocked_t: float = 0.0
var _shove_until: float = 0.0
var _push_vel := Vector3.ZERO
var _push_left: float = 0.0
var _audio: AudioStreamPlayer3D = null


func _ready() -> void:
	Events.zombie_fell.connect(_on_any_fell)


## Krok po `move_and_slide` (zombie.gd). `pre_slide` = rychlost, kterou chtěl pohyb před posunem
## (u zdi ji posun srazí), `irritated` = podrážděné INVESTIGATE (pravidlo 13).
func after_slide(pre_slide: Vector3, delta: float, irritated: bool) -> void:
	_t += delta
	var flat := Vector2(pre_slide.x, pre_slide.z)
	var v := flat.length()
	var turn := Fall.turn_deg(_history, flat)
	_history = Fall.record(_history, flat, _t, TURN_WINDOW)
	_tick_push(delta)
	if not zombie.body_free():
		_blocked_t = 0.0
		return
	_tick_shove(v, delta)
	if v >= zombie.tune_wall_fall_min_speed:
		_try_wall_fall(v, turn, irritated)
	if v > BodyContact.TRIP_MIN_SPEED:
		_trip_scan_left -= delta
		if _trip_scan_left <= 0.0:
			_trip_scan_left = TRIP_SCAN_INTERVAL
			_try_trip(v, turn)


## Může tahle zombie být odstrčená nebo strkat (pravidlo 21, `tune_shove_cooldown`)?
func shove_ready() -> bool:
	return _t >= _shove_until


## Odstrčení se počítá i té, která strčila (cooldown platí pro obě).
func mark_shoved() -> void:
	_shove_until = _t + zombie.tune_shove_cooldown


# --- Pád o zeď (pravidla 1–7) ---------------------------------------------------------------------

func _try_wall_fall(v: float, turn: float, irritated: bool) -> void:
	if not Fall.can_try(_t, _gap_until, _own_until, _global_until):
		return
	var touching := _touching_wall()
	var near := not touching and turn > Fall.SHARP_TURN_DEG and _near_wall()
	if not Fall.is_opportunity(v, zombie.tune_wall_fall_min_speed, touching, turn, near):
		return
	if not _fall_allowed(irritated, true):
		return
	_gap_until = _t + Fall.OPPORTUNITY_GAP
	var crowd := _crowd()
	var p := Fall.chance(v, turn, crowd, {
		"base": zombie.tune_wall_fall_base, "max_chance": zombie.tune_wall_fall_max_chance,
		"min_speed": zombie.tune_wall_fall_min_speed, "burst_speed": zombie.tune_burst_speed,
		"turn_weight": zombie.tune_wall_fall_turn_weight, "crowd_weight": zombie.tune_wall_fall_crowd_weight})
	if Fall.falls(_next_roll(), p):
		_fall(&"wall", v, turn, crowd)


## Výjimky pravidla 5 (a stav pravidla 1, když `need_hunt`) bez cooldownů.
func _fall_allowed(irritated: bool, need_hunt: bool) -> bool:
	var st: int = zombie.state
	if not need_hunt and st != Brain.State.ATTACK and st != Brain.State.FEEDING:
		st = Brain.State.CHASE
	return Fall.eligible(st, irritated, zombie.lunge_time_left() > 0.0, zombie.is_climbing(),
		zombie.body_free(), Actors.nearest_player_distance(get_tree(), zombie.global_position),
		zombie.tune_wall_fall_radius)


## Dotek zdi v posledním posunu: kolize s plochou, jejíž normála je skoro vodorovná.
func _touching_wall() -> bool:
	for i in zombie.get_slide_collision_count():
		if absf(zombie.get_slide_collision(i).get_normal().y) < WALL_NORMAL_Y:
			return true
	return false


## Zeď do `tune_wall_fall_wall_margin` od kapsle: 4 vodorovné paprsky po osách.
func _near_wall() -> bool:
	var space := zombie.get_world_3d().direct_space_state
	var from := zombie.global_position + Vector3(0.0, RAY_HEIGHT, 0.0)
	var reach := BODY_RADIUS + zombie.tune_wall_fall_wall_margin
	for dir: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		# Maska zombie (svět): jiné zombie ani hráče paprsek nevidí, jako posun.
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * reach, zombie.collision_mask)
		if not space.intersect_ray(q).is_empty():
			return true
	return false


## Počet jiných aktivních zombií do 1,5 m (pravidlo 3). Volá se jen při příležitosti.
func _crowd() -> int:
	var n := 0
	for node in Actors.zombies(get_tree()):
		var other := node as Zombie
		if other == null or other == zombie or not other.active or other.dead:
			continue
		if Actors.flat_distance(other.global_position, zombie.global_position) <= CROWD_RADIUS:
			n += 1
	return n


func _next_roll() -> float:
	_rolls += 1
	return Fall.roll(zombie.rng_seed(), _rolls)


## Pád (pravidla 4, 6, 7): sražení, hluk typu ZOMBIE pro ostatní, zvuk pro hráče, záznam.
func _fall(cause: StringName, v: float, turn: float, crowd: int) -> void:
	_own_until = _t + zombie.tune_wall_fall_cooldown
	zombie.live_fall(zombie.tune_wall_fall_lie)
	_push_left = 0.0
	if zombie.tune_wall_fall_noise > 0.0:
		# Poloměr × `tune_zombie_noise_factor` dělá posluchačka (`Brain.heard_radius`), pravidlo 87.
		Events.noise_emitted.emit(zombie.global_position, zombie.tune_wall_fall_noise, zombie)
	_play_sound()
	Events.zombie_fell.emit(zombie, cause, {"speed": v, "turn": turn, "crowd": crowd, "in_view": _in_view()})


## Globální cooldown (pravidlo 4): po jakémkoli pádu nespadne žádná zombie.
func _on_any_fell(_who: Node3D, _cause: StringName, _info: Dictionary) -> void:
	if zombie != null:
		_global_until = _t + zombie.tune_wall_fall_global_cooldown


## Vidí zombii nějaký hráč (ViewField ji ukazuje)?
func _in_view() -> bool:
	if not is_inside_tree():
		return false
	for player in Actors.players(get_tree()):
		var field := player.get_node_or_null("ViewField") as ViewField
		if field != null and field.is_shown(zombie):
			return true
	return false


func _play_sound() -> void:
	if not is_inside_tree():
		return
	if _stream == null:
		_stream = Synth.to_wav(Synth.thump_samples(SOUND_LENGTH, SOUND_HZ, SOUND_LP, SOUND_NOISE, SOUND_SEED,
			RATE), RATE)
	if _audio == null:
		_audio = AudioStreamPlayer3D.new()
		_audio.name = "FallSound"
		_audio.stream = _stream
		_audio.volume_db = SOUND_VOLUME_DB
		_audio.max_distance = SOUND_RANGE_M
		_audio.unit_size = 4.0
		_audio.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(_audio)
	_audio.play()


# --- Zakopnutí (pravidlo 20) ----------------------------------------------------------------------

func _try_trip(v: float, turn: float) -> void:
	var tree := get_tree()
	if Actors.nearest_player_distance(tree, zombie.global_position) > zombie.tune_wall_fall_radius:
		return
	for node in Actors.zombies(tree):
		var other := node as Zombie
		if other == null or other == zombie or not other.active or other.dead or not other.is_down():
			continue
		var id := other.get_instance_id()
		var dist := Actors.flat_distance(other.global_position, zombie.global_position)
		if not BodyContact.trips(v, dist, zombie.tune_body_trip_radius, _tripped_over.has(id)):
			continue
		_tripped_over[id] = true
		var allowed := Fall.can_try(_t, 0.0, _own_until, _global_until) and _fall_allowed(false, false)
		var fell := BodyContact.trip_falls(_next_roll(), zombie.tune_body_trip_fall_chance, allowed)
		# Pravidlo 22: bez hluku a řevu; pád má jen svůj dopad (pravidlo 7 přes pravidlo 20).
		Events.zombie_body_tripped.emit(zombie, other, fell)
		if fell:
			_fall(&"trip", v, turn, _crowd())
		else:
			zombie.live_stagger(zombie.tune_body_trip_stagger)
		return


# --- Odstrčení (pravidlo 21) ----------------------------------------------------------------------

## Zablokovaná zombie (pod 30 % chtěné rychlosti `tune_shove_block_time`) se nechá odstrčit
## rychlejší sousedkou, která se jí dotýká. Zombie spolu nekolidují, takže „zablokovaná druhou“ =
## zablokovaná (zeď, roh) a druhá je u ní.
func _tick_shove(v: float, delta: float) -> void:
	var speed := Vector2(zombie.velocity.x, zombie.velocity.z).length()
	_blocked_t = BodyContact.blocked_time(_blocked_t, speed, zombie.wanted_speed(v), delta)
	if _blocked_t < zombie.tune_shove_block_time or not shove_ready():
		return
	for node in Actors.zombies(get_tree()):
		var other := node as Zombie
		if other == null or other == zombie or not other.active or other.dead or other.live_body == null:
			continue
		var dist := Actors.flat_distance(other.global_position, zombie.global_position)
		var other_speed := Vector2(other.velocity.x, other.velocity.z).length()
		if not BodyContact.shoved(dist, _blocked_t, zombie.tune_shove_block_time, speed, other_speed,
				shove_ready(), other.live_body.shove_ready()):
			continue
		_push_vel = BodyContact.shove_velocity(other.velocity, other.global_position, zombie.global_position,
			zombie.tune_shove_speed)
		_push_left = BodyContact.SHOVE_TIME
		_blocked_t = 0.0
		mark_shoved()
		other.live_body.mark_shoved()
		zombie.live_sway()
		Events.zombie_shoved.emit(zombie, other)
		return


## Boční posun odstrčené (0,25 s) přes posun s kolizí, mimo rychlost mozku (ta, která strčila, nezpomalí).
func _tick_push(delta: float) -> void:
	if _push_left <= 0.0:
		return
	var step := minf(delta, _push_left)
	_push_left -= step
	zombie.move_and_collide(_push_vel * step)
