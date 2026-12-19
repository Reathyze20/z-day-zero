class_name Flashlight
extends Node3D
## Baterka hráče (den_noc.md pravidla 23–26), dítě `Player`. Svítí z opasku (nezabírá ruku), jeden `SpotLight3D` bez
## stínů míří podle `view_yaw`. Akce `light_toggle` ji zapíná a vypíná. V noci láká zombie (`Events.light_emitted`).

const Clock := preload("res://scripts/daynight/day_clock.gd")

## Kužel baterky (celý úhel, °), dosah (m) a výdrž baterie (s).
@export_range(30.0, 80.0, 1.0) var tune_flashlight_angle: float = 50.0
@export_range(6.0, 20.0, 0.5) var tune_flashlight_range: float = 12.0
@export_range(60.0, 400.0, 5.0) var tune_flashlight_battery_s: float = 150.0
## Poloměr lákání (m) a noc (0–1), od které světlo láká.
@export_range(6.0, 30.0, 0.5) var tune_light_lure_radius: float = 14.0
@export_range(0.0, 1.0, 0.05) var tune_light_night_min: float = 0.3

const LURE_INTERVAL: float = 0.5
const LIGHT_HEIGHT: float = 1.0
const WALL_MASK: int = 2

var has_item: bool = false
var on: bool = false
var charge: float = 1.0

var _player: Player = null
var _light: SpotLight3D = null
var _lure_left: float = 0.0
var _clock: float = 0.0
var _seed: int = 0


func _enter_tree() -> void:
	add_to_group("tunable")
	add_to_group("flashlight")


func _ready() -> void:
	_player = get_parent() as Player
	_seed = get_instance_id()
	_light = SpotLight3D.new()
	_light.name = "Spot"
	_light.shadow_enabled = false
	_light.light_color = Color(1.0, 0.95, 0.82)
	_light.position = Vector3(0.0, LIGHT_HEIGHT, 0.0)
	_light.visible = false
	add_child(_light)
	_apply_params()


func give() -> void:
	has_item = true
	charge = 1.0


func set_on(value: bool) -> void:
	if not has_item or (value and charge <= 0.0) or value == on:
		return
	on = value
	if _player != null:
		Events.flashlight_toggled.emit(_player, on, charge)
	_lure_left = 0.0


func _apply_params() -> void:
	_light.spot_angle = tune_flashlight_angle * 0.5
	_light.spot_range = tune_flashlight_range
	_light.spot_attenuation = 0.6


func _physics_process(delta: float) -> void:
	_clock += delta
	if _player == null:
		return
	if has_item and Input.is_action_just_pressed("light_toggle"):
		set_on(not on)
	if on:
		charge = Clock.battery_step(charge, delta, tune_flashlight_battery_s, true)
		if charge <= 0.0:
			on = false
			Events.flashlight_toggled.emit(_player, false, 0.0)
	_apply_params()
	var shining := is_shining()
	_light.visible = shining
	if shining:
		_light.rotation = Vector3(-0.3, _player.view_yaw, 0.0)
		# Ve dne světlo nic nedělá a skoro není vidět, v noci plná síla.
		_light.light_energy = lerpf(0.4, 8.0, Clock.night(Events.daylight))
		_lure_left -= delta
		if _lure_left <= 0.0 and Clock.light_lures(Events.daylight, tune_light_night_min, true):
			_lure_left = LURE_INTERVAL
			Events.light_emitted.emit(_player.global_position, tune_light_lure_radius, self)


## Svítí právě (zapnutá, s baterií a mimo bliknutí)?
func is_shining() -> bool:
	return on and not Clock.flicker_off(charge, _clock, _seed)


## Je bod ve světle téhle baterky (kužel, dosah, volný výhled)? Pravidla 15 a 24.
func lights(target: Vector3) -> bool:
	if not is_shining() or _player == null:
		return false
	var origin := _player.global_position
	if not Clock.in_flashlight(origin, _player.view_yaw, target, tune_flashlight_angle, tune_flashlight_range, false):
		return false
	if Vector2(target.x - origin.x, target.z - origin.z).length() <= 0.5:
		return true
	var query := PhysicsRayQueryParameters3D.create(origin + Vector3(0.0, LIGHT_HEIGHT, 0.0),
		Vector3(target.x, origin.y + LIGHT_HEIGHT, target.z), WALL_MASK)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()
