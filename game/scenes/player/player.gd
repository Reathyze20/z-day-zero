class_name Player
extends CharacterBody3D
## Hráč v greyboxu: chůze, sprint, plížení. Pohyb je relativní ke kameře,
## takže W jde vždy „nahoru“ na obrazovce.

@export var walk_speed: float = 3.5
@export var sprint_speed: float = 6.5
@export var sneak_speed: float = 1.6
@export var acceleration: float = 18.0
@export var turn_speed: float = 12.0
## Natočení kamery kolem osy Y (radiány). Nastavuje CameraRig.
var camera_yaw: float = deg_to_rad(45.0)

@onready var _visual: Node3D = $Visual

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _physics_process(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := camera_relative(input, camera_yaw)
	var target_speed := current_speed()

	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	horizontal = horizontal.move_toward(direction * target_speed, acceleration * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	if not is_on_floor():
		velocity.y -= _gravity * delta

	move_and_slide()

	if direction.length_squared() > 0.001:
		var target_yaw := atan2(-direction.x, -direction.z)
		_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw, turn_speed * delta)


func current_speed() -> float:
	if Input.is_action_pressed("sneak"):
		return sneak_speed
	if Input.is_action_pressed("sprint"):
		return sprint_speed
	return walk_speed


## Převede vstup (osa X = doleva/doprava, osa Y = dopředu/dozadu, -1 = dopředu)
## na směr ve světě podle natočení kamery. Statická kvůli testům.
static func camera_relative(input: Vector2, yaw: float) -> Vector3:
	var dir := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, yaw)
	return dir.limit_length(1.0)
