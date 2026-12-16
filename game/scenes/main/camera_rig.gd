class_name CameraRig
extends Node3D
## Izometrická kamera, která plynule sleduje cíl. Kolečko myši = zoom.
## Obrana kolo 2 (pravidlo 65): zásah sledovaného hráče kamerou otřese (posun `h_offset`
## a `v_offset` kamery, sledování rigu se nemění). Cizí zásahy (co-op) ji nechají být.

const Feel := preload("res://scripts/player/hit_feel_logic.gd")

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
## Otřes při zásahu: amplituda = min(max, per_joule × KE × H) m po dobu `tune_shake_time` s.
@export_range(0.0, 0.004, 0.0001) var tune_shake_per_joule: float = 0.0015
@export_range(0.0, 0.3, 0.01) var tune_shake_max: float = 0.12
@export_range(0.05, 0.4, 0.01) var tune_shake_time: float = 0.15

@onready var _camera: Camera3D = $Camera3D
var _target: Node3D
var _target_yaw: float = 45.0
var _shake_amp: float = 0.0
var _shake_elapsed: float = INF
var _shake_rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("tunable")
	_target_yaw = yaw_degrees
	_target = get_node_or_null(target_path) as Node3D
	if _target:
		global_position = _target.global_position
		_sync_target_yaw()
	_apply_transform()
	Events.zombie_hit.connect(_on_zombie_hit)


func _process(delta: float) -> void:
	_rotate_toward_target(delta)
	if _target:
		global_position = global_position.lerp(_target.global_position, 1.0 - exp(-tune_follow_speed * delta))
		_sync_target_yaw()
	_apply_transform()
	_apply_shake(delta)


## Otřes kamery o `amplitude` m (silnější přebije slabší doznívající).
func add_shake(amplitude: float) -> void:
	if amplitude <= 0.0:
		return
	var left := _shake_amp * Feel.shake_envelope(_shake_elapsed, tune_shake_time)
	if amplitude >= left:
		_shake_amp = amplitude
		_shake_elapsed = 0.0


func _on_zombie_hit(_zombie: Node3D, attacker: Node3D, hit: HitInfo) -> void:
	if attacker == null or attacker != _target:
		return
	add_shake(Feel.shake_amplitude(hit.energy_h(), tune_shake_per_joule, tune_shake_max))


func _apply_shake(delta: float) -> void:
	_shake_elapsed += delta
	var amp := _shake_amp * Feel.shake_envelope(_shake_elapsed, tune_shake_time)
	if amp <= 0.0:
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0
		return
	var dir := Vector2.from_angle(_shake_rng.randf() * TAU)
	_camera.h_offset = dir.x * amp
	_camera.v_offset = dir.y * amp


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
