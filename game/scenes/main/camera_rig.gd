class_name CameraRig
extends Node3D
## Izometrická kamera, která plynule sleduje cíl. Kolečko myši = zoom.
## Obrana kolo 2 (pravidlo 65): zásah sledovaného hráče kamerou otřese (posun `h_offset`
## a `v_offset` kamery, sledování rigu se nemění). Cizí zásahy (co-op) ji nechají být.

const Feel := preload("res://scripts/player/hit_feel_logic.gd")
const Buf := preload("res://scripts/player/input_buffer.gd")

@export var target_path: NodePath
@export_range(0.0, 360.0) var yaw_degrees: float = 45.0
@export_range(10.0, 80.0) var tune_pitch_degrees: float = 55.0
## Vzdálenost kamery od hráče (m, pravidlo 75); kolečko ji mění v mezích `min_distance` a `max_distance`.
@export_range(10.0, 22.0, 0.5) var tune_camera_distance: float = 14.0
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
## Vlastní místo bufferu pro Q/R (pravidlo 66): nejvýš 1 otočka ve frontě, `_queued_dir` její směr.
var _rotate_slot: Dictionary = Buf.empty_slot()
var _queued_dir: int = 0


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
	_step_rotate_queue(delta)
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
	if event.is_action_pressed("camera_rotate_left"):
		press_rotate(-1)
	elif event.is_action_pressed("camera_rotate_right"):
		press_rotate(1)
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			tune_camera_distance = maxf(min_distance, tune_camera_distance - tune_zoom_step)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			tune_camera_distance = minf(max_distance, tune_camera_distance + tune_zoom_step)


## Cílové natočení po jednom kroku otáčení. direction: +1 = R (po směru
## hodinových ručiček), -1 = Q. Výsledek je v rozsahu 0–360°. Statická kvůli testům.
static func next_yaw(current_degrees: float, direction: int) -> float:
	return wrapf(current_degrees + 90.0 * direction, 0.0, 360.0)


## Stisk Q (−1) nebo R (+1) podle pravidel 66 a 67: během rotace a hit-stopu sledovaného hráče se
## odloží (provede se po dokončení), když zámek skončí do bufferu hráče, jinak gesto „nejde“.
func press_rotate(direction: int) -> void:
	var state := Buf.State.FREE
	if _is_rotating():
		state = Buf.State.CAMERA
	elif _target_frozen_left() > 0.0:
		state = Buf.State.HITSTOP
	var lock := maxf(_rotate_left(), _target_frozen_left())
	match Buf.decide(state, Buf.Action.CAMERA, lock, _buffer_time()):
		Buf.Result.EXECUTE:
			_target_yaw = next_yaw(yaw_degrees, direction)
		Buf.Result.DEFER:
			_rotate_slot = Buf.store(_rotate_slot, Buf.Action.CAMERA, _buffer_time())
			_queued_dir = direction
			_resolved(Buf.Outcome.DEFERRED)
		Buf.Result.DROP:
			_deny()


## Odložená otočka se provede první snímek bez rotace a hit-stopu; propadlá dá gesto „nejde“.
func _step_rotate_queue(delta: float) -> void:
	if Buf.holds(_rotate_slot, Buf.Action.CAMERA) and not _is_rotating() and _target_frozen_left() <= 0.0:
		_rotate_slot = Buf.clear(_rotate_slot)
		_target_yaw = next_yaw(yaw_degrees, _queued_dir)
		_resolved(Buf.Outcome.BUFFERED)
		return
	_rotate_slot = Buf.tick(_rotate_slot, delta)
	if int(_rotate_slot["expired"]) >= 0:
		_deny()


## Zbývající čas rozdělané otočky (s).
func _rotate_left() -> float:
	var diff := absf(wrapf(_target_yaw - yaw_degrees, -180.0, 180.0))
	return diff / 90.0 * tune_rotate_duration


func _target_frozen_left() -> float:
	if _target != null and _target.has_method("freeze_left"):
		return float(_target.call("freeze_left"))
	return 0.0


## Buffer vstupu sledovaného hráče (`Player.tune_input_buffer`), bez hráče výchozí 0,15 s.
func _buffer_time() -> float:
	if _target != null and "tune_input_buffer" in _target:
		return float(_target.get("tune_input_buffer"))
	return 0.15


func _resolved(outcome: int) -> void:
	if _target != null:
		Events.press_resolved.emit(_target, Buf.Action.CAMERA, outcome)


func _deny() -> void:
	if _target == null:
		return
	if _target.has_method("deny"):
		_target.call("deny", Buf.Action.CAMERA)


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
	_camera.position = Vector3(0.0, sin(pitch) * tune_camera_distance, cos(pitch) * tune_camera_distance)
	_camera.rotation = Vector3(-pitch, 0.0, 0.0)
