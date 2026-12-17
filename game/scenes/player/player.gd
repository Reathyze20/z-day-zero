class_name Player
extends CharacterBody3D
## Hráč v greyboxu: chůze, běh, sprint, plížení se staminou a hlukem po krocích.
## Pohyb je relativní ke kameře, takže W jde vždy „nahoru“ na obrazovce.
## Postava se otáčí k ukazateli myši (jako v Path of Exile), ne ve směru chůze.

const Stamina := preload("res://scripts/player/stamina.gd")
const Footsteps := preload("res://scripts/player/footsteps.gd")
const SprintInput := preload("res://scripts/player/sprint_input.gd")

@export var tune_walk_speed: float = 3.5
## Běh (Tělo a útěk, pravidlo 1): stejně rychle jako zombie v CHASE, honičku rozhoduje prostředí.
@export_range(4.0, 5.0, 0.05) var tune_run_speed: float = 4.5
@export var tune_sprint_speed: float = 6.5
@export var tune_sneak_speed: float = 1.6
## Poloměr hluku kroku plížení (m), výchozí 2 m z GDD. BUG-25: ladí riziko útoku zezadu; bot O7
## při 1,8–2,0 zasáhne nic netušící zombii ve ~40 % pokusů, při ≤ 1,5 skoro vždy.
@export_range(0.5, 3.0, 0.05) var tune_sneak_step_noise: float = 2.0
## Zrychlení, brzdění i obrat (pravidlo 6): z klidu na sprint do 0,1 s (z 18 na 65).
@export_range(40.0, 90.0, 1.0) var tune_acceleration: float = 65.0
## Výdrž (pravidla 3–5), dřív konstanty `Stamina`.
@export_range(1.0, 4.0, 0.1) var tune_run_drain: float = 2.0
@export_range(15.0, 35.0, 0.5) var tune_sprint_drain: float = 25.0
@export_range(8.0, 25.0, 0.5) var tune_stamina_regen: float = 15.0
@export_range(0.5, 2.0, 0.05) var tune_regen_delay: float = 1.0
@export_range(15.0, 50.0, 1.0) var tune_unlock_at: float = 30.0
## Hluk kroku běhu (m) a interval kroků (s), pravidlo 2.
@export_range(10.0, 14.0, 0.5) var tune_run_step_noise: float = 12.0
@export_range(0.35, 0.5, 0.01) var tune_run_step_interval: float = 0.42
## Ovládání sprintu (pravidla 8–12): 0 = A (ťuk Shiftu = běh, držení = sprint), 1 = B (Shift = běh,
## dvojité ťuknutí směru = sprint). Platí hned.
@export_range(0, 1, 1) var tune_sprint_scheme: int = 0
@export_range(0.15, 0.3, 0.01) var tune_sprint_tap_time: float = 0.2
@export_range(0.2, 0.4, 0.01) var tune_sprint_double_tap: float = 0.3
## Rychlost natáčení ke kurzoru (kolo 2 obrany, pravidlo 39: 12 → 25).
@export_range(10.0, 40.0, 0.5) var tune_turn_speed: float = 25.0
## Natočení kamery kolem osy Y (radiány). Nastavuje CameraRig.
var camera_yaw: float = deg_to_rad(45.0)
## Stav staminy (viz Stamina). Čte ho debug overlay.
var stamina_state: Dictionary = Stamina.initial()
## Režim pohybu v posledním kroku (Stamina.Mode). Čte ho debug overlay.
var current_mode: Stamina.Mode = Stamina.Mode.IDLE
## Drží hráč plížení (Ctrl)? I ve stoje (BUG-16 kolo 2): pro blízký smysl zombie se počítá jako plížení.
var sneak_held: bool = false
## Kam postava hledí (yaw ve světě, 0 = do -Z). Čte ho budoucí kužel výhledu / světlo / zbraň.
var facing_yaw: float = 0.0
## Stav výkladu Shiftu a směrů (`SprintInput`): přepínač běhu, ťuknutí.
var sprint_input: Dictionary = SprintInput.initial()
## Zbývající doba chycení zombií (s). Dokud je > 0, hráč se nemůže hýbat (zástupná rvačka).
var grab_time_left: float = 0.0
## Obrana 12.5: chycení v aréně drží až do resetu (`hold_grab`).
var _held: bool = false
## Kolikrát byl hráč chycen od startu scény. Čte ho debug overlay.
var grab_count: int = 0

@onready var _visual: Node3D = $Visual
## Boj zblízka (0.0.3d): dítě `Melee`, když ho scéna má (bez něj hráč jen chodí).
@onready var melee: Node = get_node_or_null("Melee")

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _step_timer: float = 0.0
## Zbývající hit-stop (obrana kolo 2, pravidlo 63), s. Zastaví jen tohoto hráče, ne svět.
var _freeze_left: float = 0.0
@onready var _char_visual: CharacterVisual = get_node_or_null("Visual/PlayerVisual") as CharacterVisual


func _ready() -> void:
	add_to_group("player")
	add_to_group("tunable")


func _physics_process(delta: float) -> void:
	if _freeze_left > 0.0:
		# Hit-stop: pohyb, stamina, kroky i natáčení stojí (časovače úderu zastaví `Melee`).
		_freeze_left = maxf(_freeze_left - delta, 0.0)
		_set_anim_paused(_freeze_left > 0.0)
		return
	grab_time_left = grab_step(grab_time_left, delta)
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if is_grabbed():
		input = Vector2.ZERO
	var direction := camera_relative(input, camera_yaw)

	sneak_held = Input.is_action_pressed("sneak")
	var dirs := 0 if is_grabbed() else held_dirs()
	if direction.length_squared() <= 0.001:
		dirs = 0
	sprint_input = SprintInput.tick(sprint_input, tune_sprint_scheme, Input.is_action_pressed("sprint"), dirs,
		sneak_held, delta, tune_sprint_tap_time, tune_sprint_double_tap)
	var requested: Stamina.Mode = sprint_input["mode"]
	current_mode = Stamina.effective_mode(stamina_state, requested)
	stamina_state = Stamina.step(stamina_state, requested, delta, stamina_params())

	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	horizontal = horizontal.move_toward(direction * _move_speed(), tune_acceleration * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	if not is_on_floor():
		velocity.y -= _gravity * delta

	move_and_slide()

	var footstep := Footsteps.step(_step_timer, current_mode, delta, tune_run_step_interval)
	_step_timer = footstep["timer"]
	if footstep["stepped"]:
		Events.noise_emitted.emit(global_position,
			Footsteps.radius(current_mode, tune_sneak_step_noise, tune_run_step_noise))

	# Od začátku úderu do zásahu je směr zamčený, tělo se za myší neotáčí (kolo 2, pravidlo 36).
	var locked: bool = melee != null and melee.call("is_aim_locked")
	var target_yaw: Variant = null if locked else _target_yaw(direction)
	if target_yaw != null:
		_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw, tune_turn_speed * delta)
		facing_yaw = _visual.rotation.y


## Laditelná čísla výdrže pro `Stamina.step` (pravidlo 4).
func stamina_params() -> Dictionary:
	return Stamina.params(tune_run_drain, tune_sprint_drain, tune_stamina_regen, tune_regen_delay, tune_unlock_at)


## Bity držených směrů (`SprintInput.DIR_*`) pro dvojité ťuknutí varianty B.
static func held_dirs() -> int:
	var dirs := 0
	if Input.is_action_pressed("move_forward"):
		dirs |= SprintInput.DIR_FORWARD
	if Input.is_action_pressed("move_back"):
		dirs |= SprintInput.DIR_BACK
	if Input.is_action_pressed("move_left"):
		dirs |= SprintInput.DIR_LEFT
	if Input.is_action_pressed("move_right"):
		dirs |= SprintInput.DIR_RIGHT
	return dirs


## Kam se má postava otočit: k myši (průsečík paprsku z kamery s rovinou země na výšce
## hráče). Bez kamery nebo myši (headless) se otáčí ve směru chůze, jinak zůstává.
func _target_yaw(direction: Vector3) -> Variant:
	var cursor: Variant = cursor_yaw()
	if cursor != null:
		return cursor
	if direction.length_squared() > 0.001:
		return atan2(-direction.x, -direction.z)
	return null


## Yaw od hráče k bodu kurzoru na zemi, nebo null (bez kamery, headless).
func cursor_yaw() -> Variant:
	var camera := get_viewport().get_camera_3d()
	if camera == null or DisplayServer.get_name() == "headless":
		return null
	var mouse := get_viewport().get_mouse_position()
	var hit: Variant = ground_point(camera.project_ray_origin(mouse), camera.project_ray_normal(mouse), global_position.y)
	if hit == null:
		return null
	return yaw_towards(global_position, hit)


## Směr úderu (kolo 2 obrany, pravidlo 35): ke kurzoru, bez kurzoru směr natočení.
func aim_yaw() -> float:
	var cursor: Variant = cursor_yaw()
	return float(cursor) if cursor != null else facing_yaw


## Okamžitě otočí tělo do `yaw` bez plynulého natáčení (kolo 2 obrany, pravidlo 36).
func face_now(yaw: float) -> void:
	_visual.rotation.y = yaw
	facing_yaw = yaw


## Zombie hráče chytila: znehybní ho na `duration` s a započítá chycení.
func grab(duration: float) -> void:
	grab_time_left = maxf(duration, 0.0)
	grab_count += 1


func is_grabbed() -> bool:
	return grab_time_left > 0.0 or _held


## Obrana 12.5 (pravidlo 96): chycení drží do `reset_to` (F4 / Shift+F4), ne `duration`.
func hold_grab() -> void:
	_held = true


func is_held() -> bool:
	return _held


## Hit-stop po zásahu (pravidlo 63): hráč na `duration` s ztuhne, zbytek světa běží dál.
func freeze(duration: float) -> void:
	_freeze_left = maxf(_freeze_left, duration)
	_set_anim_paused(_freeze_left > 0.0)


func is_frozen() -> bool:
	return _freeze_left > 0.0


func _set_anim_paused(on: bool) -> void:
	if _char_visual != null:
		_char_visual.anim_paused = on


## Reset pokusu (0.0.3c, F4): přesun na `pos`, plná stamina, konec chycení.
## Čítač chycení zůstává (počítá od startu scény).
func reset_to(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	stamina_state = Stamina.initial()
	sprint_input = SprintInput.initial()
	grab_time_left = 0.0
	_held = false
	_step_timer = 0.0
	_freeze_left = 0.0
	_set_anim_paused(false)
	if melee != null:
		melee.call("reset")


## Kořen vzhledu (otáčí se k myši). Melee na něj věší ruku s předmětem. Bez `@onready`,
## protože děti (Melee) ho chtějí už ve svém `_ready`, dřív než hráč.
func visual_root() -> Node3D:
	return $Visual as Node3D


func _move_speed() -> float:
	var speed := speed_for(current_mode)
	if melee == null:
		return speed
	# Připravený úder zpomalí jako švih (sekce 12.3, pravidlo 85).
	var swinging: bool = melee.call("is_swinging") or melee.call("is_ready_waiting")
	return melee_speed(speed, tune_sneak_speed, melee.call("is_picking_up"), swinging,
		melee.get("tune_swing_move_slow"), melee.call("is_aiming"), melee.get("tune_aim_move_slow"))


func speed_for(mode: Stamina.Mode) -> float:
	match mode:
		Stamina.Mode.SNEAK:
			return tune_sneak_speed
		Stamina.Mode.SPRINT:
			return tune_sprint_speed
		Stamina.Mode.RUN:
			return tune_run_speed
		Stamina.Mode.WALK:
			return tune_walk_speed
	return 0.0


## Plíží se hráč pro blízký smysl zombie (BUG-16 kolo 2)? Plížení, nebo stání s drženým plížením.
## Hluk ani rychlost to nemění (stání je dál tiché, režim zůstává IDLE).
static func sneak_stance(mode: Stamina.Mode, held: bool) -> bool:
	return mode == Stamina.Mode.SNEAK or (mode == Stamina.Mode.IDLE and held)


func is_sneaking() -> bool:
	return sneak_stance(current_mode, sneak_held)


## Převede vstup (osa X = doleva/doprava, osa Y = dopředu/dozadu, -1 = dopředu)
## na směr ve světě podle natočení kamery. Statická kvůli testům.
static func camera_relative(input: Vector2, yaw: float) -> Vector3:
	var dir := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, yaw)
	return dir.limit_length(1.0)


## Průsečík paprsku s vodorovnou rovinou ve výšce `height`. Vrací null, když paprsek
## míří nahoru nebo rovnoběžně s rovinou. Statická kvůli testům.
static func ground_point(ray_origin: Vector3, ray_dir: Vector3, height: float) -> Variant:
	if ray_dir.y > -0.0001:
		return null
	var t := (height - ray_origin.y) / ray_dir.y
	if t < 0.0:
		return null
	return ray_origin + ray_dir * t


## Yaw (kolem osy Y) k cíli; výška se ignoruje. Model hledí při yaw 0 do -Z. Statická kvůli testům.
static func yaw_towards(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(-d.x, -d.z)


## Zbývající doba chycení po `delta` sekundách (neklesne pod 0). Statická kvůli testům.
static func grab_step(time_left: float, delta: float) -> float:
	return maxf(time_left - delta, 0.0)


## Rychlost během boje (0.0.3d, pravidla 5 a 11 obrany): při sebrání nejvýš plížení,
## během cyklu úderu × `swing_slow`, při míření výšky rány × `aim_slow` (kolo 2B, pravidlo 46).
## Statická kvůli testům.
static func melee_speed(base: float, sneak_speed: float, picking_up: bool, swinging: bool, swing_slow: float,
		aiming: bool = false, aim_slow: float = 1.0) -> float:
	if picking_up:
		return minf(base, sneak_speed)
	if swinging:
		return base * swing_slow
	if aiming:
		return base * aim_slow
	return base
