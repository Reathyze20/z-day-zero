class_name CameraRig
extends Node3D
## Izometrická kamera, která plynule sleduje cíl. Kolečko myši = zoom.

@export var target_path: NodePath
@export_range(0.0, 360.0) var yaw_degrees: float = 45.0
@export_range(10.0, 80.0) var tune_pitch_degrees: float = 55.0
@export var distance: float = 18.0
@export var min_distance: float = 8.0
@export var max_distance: float = 40.0
@export_range(0.5, 20.0, 0.1) var tune_follow_speed: float = 6.0
@export var tune_zoom_step: float = 2.0
## Doba otočení o 90° (s).
@export_range(0.05, 1.0, 0.01) var tune_rotate_duration: float = 0.25

@onready var _camera: Camera3D = $Camera3D
var _target: Node3D
var _target_yaw: float = 45.0


func _ready() -> void:
	add_to_group("tunable")
	_target_yaw = yaw_degrees
	_target = get_node_or_null(target_path) as Node3D
	if _target:
		global_position = _target.global_position
		_sync_target_yaw()
	_apply_transform()


func _process(delta: float) -> void:
	_rotate_toward_target(delta)
	if _target:
		global_position = global_position.lerp(_target.global_position, 1.0 - exp(-tune_follow_speed * delta))
		_sync_target_yaw()
	_apply_transform()


func _unhandled_input(event: InputEvent) -> void:
	# Další krok se přijme až po dokončení předchozího (nejde spamovat).
	if not _is_rotating():
		if event.is_action_pressed("camera_rotate_left"):
			_target_yaw = next_yaw(yaw_degrees, -1)
		elif event.is_action_pressed("camera_rotate_right"):
			_target_yaw = next_yaw(yaw_degrees, 1)
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(min_distance, distance - tune_zoom_step)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = minf(max_distance, distance + tune_zoom_step)


## Cílové natočení po jednom kroku otáčení. direction: +1 = R (po směru
## hodinových ručiček), -1 = Q. Výsledek je v rozsahu 0–360°. Statická kvůli testům.
static func next_yaw(current_degrees: float, direction: int) -> float:
	return wrapf(current_degrees + 90.0 * direction, 0.0, 360.0)


func _is_rotating() -> bool:
	return absf(wrapf(_target_yaw - yaw_degrees, -180.0, 180.0)) > 0.01


## Plynule dotáčí kameru k cílovému natočení (90° za `tune_rotate_duration`).
func _rotate_toward_target(delta: float) -> void:
	var diff := wrapf(_target_yaw - yaw_degrees, -180.0, 180.0)
	var max_step := 90.0 / tune_rotate_duration * delta
	if absf(diff) <= max_step:
		yaw_degrees = _target_yaw
	else:
		yaw_degrees = wrapf(yaw_degrees + signf(diff) * max_step, 0.0, 360.0)


## Hráč podle aktuálního (animovaného) natočení kamery určuje, kam je „dopředu“.
func _sync_target_yaw() -> void:
	if _target and "camera_yaw" in _target:
		_target.camera_yaw = deg_to_rad(yaw_degrees)


func _apply_transform() -> void:
	rotation = Vector3(0.0, deg_to_rad(yaw_degrees), 0.0)
	var pitch := deg_to_rad(tune_pitch_degrees)
	_camera.position = Vector3(0.0, sin(pitch) * distance, cos(pitch) * distance)
	_camera.rotation = Vector3(-pitch, 0.0, 0.0)
