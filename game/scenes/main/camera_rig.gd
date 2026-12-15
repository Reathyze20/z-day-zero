class_name CameraRig
extends Node3D
## Izometrická kamera, která plynule sleduje cíl. Kolečko myši = zoom.

@export var target_path: NodePath
@export_range(0.0, 360.0) var yaw_degrees: float = 45.0
@export_range(10.0, 80.0) var pitch_degrees: float = 55.0
@export var distance: float = 18.0
@export var min_distance: float = 8.0
@export var max_distance: float = 40.0
@export var follow_speed: float = 6.0
@export var zoom_step: float = 2.0

@onready var _camera: Camera3D = $Camera3D
var _target: Node3D


func _ready() -> void:
	_target = get_node_or_null(target_path) as Node3D
	if _target:
		global_position = _target.global_position
		if "camera_yaw" in _target:
			_target.camera_yaw = deg_to_rad(yaw_degrees)
	_apply_transform()


func _process(delta: float) -> void:
	if _target:
		global_position = global_position.lerp(_target.global_position, 1.0 - exp(-follow_speed * delta))
	_apply_transform()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(min_distance, distance - zoom_step)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = minf(max_distance, distance + zoom_step)


func _apply_transform() -> void:
	rotation = Vector3(0.0, deg_to_rad(yaw_degrees), 0.0)
	var pitch := deg_to_rad(pitch_degrees)
	_camera.position = Vector3(0.0, sin(pitch) * distance, cos(pitch) * distance)
	_camera.rotation = Vector3(-pitch, 0.0, 0.0)
