class_name DogSpot
extends Node3D
## Pes za plotem (greybox kapsle, 0.0.11 Živý svět, docs/design/zivy_svet.md D, pravidla 25 až 27).
## Nehýbe se, neútočí a nedá se zabít. Spustí ho jediná věc: živá postava v pohybu, hráč i zombie,
## do `tune_dog_trigger_radius`; plížící se hráč ne. Série štěkání trvá `tune_dog_bark_time`, štěká se
## každých 1,5 s (zvuk `tmp_dog_bark` a hluk WORLD o poloměru `tune_dog_noise`), další série za
## `tune_dog_cooldown`, po `tune_dog_max_series` sériích pes zaleze a mlčí. Hluk jde přes podráždění
## a CHASE nespustí. Postavy hledá přes `Actors` jednou za `CHECK_INTERVAL`. Do scénáře stačí vložit
## instanci s pozicí.

const DogLogic := preload("res://scripts/world/dog_logic.gd")
const Synth := preload("res://scripts/audio/synth.gd")

const SOUND_RATE: int = 22050
const SOUND_DB: float = -3.0
const SOUND_UNIT_SIZE: float = 8.0
## Jak často se hledají postavy v dosahu (s) a od jaké rychlosti je postava „v pohybu“ (m/s).
const CHECK_INTERVAL: float = 0.1
const MOVING_SPEED: float = 0.5
const BODY_COLOR := Color(0.45, 0.30, 0.18)
const HIDDEN_COLOR := Color(0.25, 0.20, 0.16)

## Pes: poloměr spouštěče (m), délka série (s), poloměr hluku (m), cooldown mezi sériemi (s), nejvíc sérií.
@export_range(3.0, 15.0, 0.5) var tune_dog_trigger_radius: float = 8.0
@export_range(2.0, 10.0, 0.5) var tune_dog_bark_time: float = 5.0
@export_range(6.0, 25.0, 0.5) var tune_dog_noise: float = 14.0
@export_range(5.0, 60.0, 1.0) var tune_dog_cooldown: float = 20.0
@export_range(1, 10, 1) var tune_dog_max_series: int = 3

var logic: DogLogic = DogLogic.new()

var _check_left: float = 0.0
var _mesh: MeshInstance3D
var _mat: StandardMaterial3D
var _sound: AudioStreamPlayer3D


func _ready() -> void:
	add_to_group("tunable")
	_build()


func _physics_process(delta: float) -> void:
	var barks := logic.tick(delta, tune_dog_bark_time, tune_dog_cooldown, tune_dog_max_series)
	for i in barks:
		_sound.play()
		Events.noise_emitted.emit(global_position + Vector3.UP, tune_dog_noise, null)
	_mat.albedo_color = HIDDEN_COLOR if logic.phase == DogLogic.Phase.HIDDEN else BODY_COLOR
	_mesh.visible = logic.phase != DogLogic.Phase.HIDDEN
	if logic.phase != DogLogic.Phase.IDLE:
		return
	_check_left -= delta
	if _check_left > 0.0:
		return
	_check_left = CHECK_INTERVAL
	if _someone_moving_near():
		var series := logic.try_start(tune_dog_max_series)
		if series > 0:
			Events.dog_barked.emit(global_position, series)


## Je do `tune_dog_trigger_radius` živá postava v pohybu (hráč mimo plížení, nebo zombie)?
func _someone_moving_near() -> bool:
	var tree := get_tree()
	for node in Actors.players(tree):
		var pl := node as Player
		if pl != null and not pl.is_dead() and DogLogic.triggers(Actors.flat_distance(pl.global_position,
				global_position), tune_dog_trigger_radius, _speed(pl) > MOVING_SPEED, pl.is_sneaking()):
			return true
	for node in Actors.zombies(tree):
		var z := node as Zombie
		if z != null and z.active and not z.dead and DogLogic.triggers(Actors.flat_distance(z.global_position,
				global_position), tune_dog_trigger_radius, _speed(z) > MOVING_SPEED, false):
			return true
	return false


static func _speed(body: CharacterBody3D) -> float:
	return Vector2(body.velocity.x, body.velocity.z).length()


func _build() -> void:
	_mesh = MeshInstance3D.new()
	_mesh.name = "Dog"
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.25
	capsule.height = 0.9
	_mesh.mesh = capsule
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = BODY_COLOR
	_mesh.material_override = _mat
	_mesh.position = Vector3(0.0, 0.45, 0.0)
	_mesh.rotation.z = PI * 0.5
	add_child(_mesh)
	_sound = AudioStreamPlayer3D.new()
	_sound.name = "BarkSound"
	_sound.stream = Synth.to_wav(Synth.dog_bark_samples(SOUND_RATE), SOUND_RATE)
	_sound.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	_sound.unit_size = SOUND_UNIT_SIZE
	_sound.volume_db = SOUND_DB
	_sound.position = Vector3(0.0, 0.6, 0.0)
	add_child(_sound)
