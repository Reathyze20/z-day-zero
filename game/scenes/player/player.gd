class_name Player
extends CharacterBody3D
## Hráč v greyboxu: chůze, sprint, plížení se staminou a hlukem po krocích.
## Pohyb je relativní ke kameře, takže W jde vždy „nahoru“ na obrazovce.

const Stamina := preload("res://scripts/player/stamina.gd")
const Footsteps := preload("res://scripts/player/footsteps.gd")

@export var tune_walk_speed: float = 3.5
@export var tune_sprint_speed: float = 6.5
@export var tune_sneak_speed: float = 1.6
@export var tune_acceleration: float = 18.0
@export var tune_turn_speed: float = 12.0
## Natočení kamery kolem osy Y (radiány). Nastavuje CameraRig.
var camera_yaw: float = deg_to_rad(45.0)
## Stav staminy (viz Stamina). Čte ho debug overlay.
var stamina_state: Dictionary = Stamina.initial()
## Režim pohybu v posledním kroku (Stamina.Mode). Čte ho debug overlay.
var current_mode: Stamina.Mode = Stamina.Mode.IDLE

@onready var _visual: Node3D = $Visual

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _step_timer: float = 0.0


func _ready() -> void:
	add_to_group("player")
	add_to_group("tunable")


func _physics_process(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := camera_relative(input, camera_yaw)

	var requested := requested_mode(
		direction.length_squared() > 0.001,
		Input.is_action_pressed("sneak"),
		Input.is_action_pressed("sprint"),
	)
	current_mode = Stamina.effective_mode(stamina_state, requested)
	stamina_state = Stamina.step(stamina_state, requested, delta)

	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	horizontal = horizontal.move_toward(direction * speed_for(current_mode), tune_acceleration * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	if not is_on_floor():
		velocity.y -= _gravity * delta

	move_and_slide()

	var footstep := Footsteps.step(_step_timer, current_mode, delta)
	_step_timer = footstep["timer"]
	if footstep["stepped"]:
		Events.noise_emitted.emit(global_position, Footsteps.radius(current_mode))

	if direction.length_squared() > 0.001:
		var target_yaw := atan2(-direction.x, -direction.z)
		_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw, tune_turn_speed * delta)


func speed_for(mode: Stamina.Mode) -> float:
	match mode:
		Stamina.Mode.SNEAK:
			return tune_sneak_speed
		Stamina.Mode.SPRINT:
			return tune_sprint_speed
		Stamina.Mode.WALK:
			return tune_walk_speed
	return 0.0


## Jaký režim chce hráč podle vstupu: bez pohybu je to ticho (IDLE),
## plížení má přednost před sprintem. Statická kvůli testům.
static func requested_mode(moving: bool, sneak: bool, sprint: bool) -> Stamina.Mode:
	if not moving:
		return Stamina.Mode.IDLE
	if sneak:
		return Stamina.Mode.SNEAK
	if sprint:
		return Stamina.Mode.SPRINT
	return Stamina.Mode.WALK


## Převede vstup (osa X = doleva/doprava, osa Y = dopředu/dozadu, -1 = dopředu)
## na směr ve světě podle natočení kamery. Statická kvůli testům.
static func camera_relative(input: Vector2, yaw: float) -> Vector3:
	var dir := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, yaw)
	return dir.limit_length(1.0)
