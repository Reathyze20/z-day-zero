class_name AlarmCar
extends Node3D
## Auto s alarmem (greybox, 0.0.11 Živý svět, docs/design/zivy_svet.md D, pravidla 23, 24, 27).
## Spouštěč je jediný: zombie spadne nebo je sražena do `tune_alarm_trigger_radius` od karoserie
## (pád o zeď nebo zakopnutí `zombie_fell`, sražení ranou `zombie_tripped`, pád z překážky
## `zombie_climbed`). Alarm houká `tune_alarm_time`: zvuk `tmp_car_alarm`, blikající oranžová plocha
## a každých `tune_alarm_pulse` hluk WORLD (zdroj null, takže jde přes podráždění a CHASE nespustí).
## Pak je baterie vybitá do konce běhu. Do scénáře stačí vložit instanci s pozicí a natočením
## (délka auta po místní ose x). `own_body` = false pro auto, které už ve světě stojí (jen blikání a zvuk).

const AlarmLogic := preload("res://scripts/world/alarm_logic.gd")
const Synth := preload("res://scripts/audio/synth.gd")

const WORLD_LAYER: int = 1
const SOUND_RATE: int = 22050
const SOUND_DB: float = -4.0
const SOUND_UNIT_SIZE: float = 12.0
const BLINK_HZ: float = 2.5
const BODY_COLOR := Color(0.30, 0.36, 0.45)
const BLINK_COLOR := Color(1.0, 0.55, 0.05)

## Alarm: poloměr spouštěče od karoserie (m), doba houkání (s), poloměr hluku (m), rozestup pulsů (s).
@export_range(0.5, 3.0, 0.1) var tune_alarm_trigger_radius: float = 1.5
@export_range(10.0, 60.0, 1.0) var tune_alarm_time: float = 25.0
@export_range(10.0, 35.0, 0.5) var tune_alarm_noise: float = 20.0
@export_range(1.0, 5.0, 0.1) var tune_alarm_pulse: float = 2.0
## Rozměry auta (délka x, výška y, šířka z), m.
@export var size: Vector3 = Vector3(4.2, 1.5, 1.8)
## Vlastní kvádr a kolize; u auta z města vypnuto (stojí tam už jeho kvádr).
@export var own_body: bool = true

var logic: AlarmLogic = AlarmLogic.new()

var _blink: MeshInstance3D
var _sound: AudioStreamPlayer3D


func _ready() -> void:
	add_to_group("tunable")
	_build()
	Events.zombie_fell.connect(_on_zombie_fell)
	Events.zombie_tripped.connect(_on_zombie_tripped)
	Events.zombie_climbed.connect(_on_zombie_climbed)


func _physics_process(delta: float) -> void:
	if logic.phase != AlarmLogic.Phase.RINGING:
		return
	var pulses := logic.tick(delta, tune_alarm_time, tune_alarm_pulse)
	for i in pulses:
		# Zdroj null = svět (pravidlo 87 Těla a útěku): zombie ho nepočítá jako hráče ani zombii.
		Events.noise_emitted.emit(global_position + Vector3.UP, tune_alarm_noise, null)
	_blink.visible = logic.phase == AlarmLogic.Phase.RINGING and fmod(logic.elapsed * BLINK_HZ, 1.0) < 0.5
	if logic.phase != AlarmLogic.Phase.RINGING:
		_sound.stop()


## Spustí alarm, když pád nebo sražení `zombie` nastalo do `tune_alarm_trigger_radius` od karoserie.
func try_trigger(zombie: Node3D) -> void:
	if zombie == null or logic.phase != AlarmLogic.Phase.IDLE:
		return
	var local := to_local(zombie.global_position)
	if not AlarmLogic.triggers(AlarmLogic.distance_to_box(Vector2(local.x, local.z),
			Vector2(size.x, size.z) * 0.5), tune_alarm_trigger_radius):
		return
	if logic.start():
		_sound.play()
		Events.alarm_started.emit(global_position)


func _on_zombie_fell(zombie: Node3D, _cause: StringName, _info: Dictionary) -> void:
	try_trigger(zombie)


func _on_zombie_tripped(zombie: Node3D, _zone: int) -> void:
	try_trigger(zombie)


func _on_zombie_climbed(zombie: Node3D, fell: bool) -> void:
	if fell:
		try_trigger(zombie)


func _build() -> void:
	if own_body:
		var body := StaticBody3D.new()
		body.name = "Body"
		body.collision_layer = WORLD_LAYER
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		shape.position = Vector3(0.0, size.y * 0.5, 0.0)
		body.add_child(shape)
		var mesh := MeshInstance3D.new()
		var box_mesh := BoxMesh.new()
		box_mesh.size = size
		mesh.mesh = box_mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = BODY_COLOR
		mesh.material_override = mat
		mesh.position = shape.position
		body.add_child(mesh)
		add_child(body)
	_blink = MeshInstance3D.new()
	_blink.name = "Blink"
	var plate := BoxMesh.new()
	plate.size = Vector3(size.x * 0.7, 0.06, size.z * 0.6)
	_blink.mesh = plate
	var blink_mat := StandardMaterial3D.new()
	blink_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blink_mat.albedo_color = BLINK_COLOR
	_blink.material_override = blink_mat
	_blink.position = Vector3(0.0, size.y + 0.04, 0.0)
	_blink.visible = false
	add_child(_blink)
	_sound = AudioStreamPlayer3D.new()
	_sound.name = "AlarmSound"
	var samples := Synth.car_alarm_samples(SOUND_RATE)
	var stream := Synth.to_wav(samples, SOUND_RATE)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = samples.size()
	_sound.stream = stream
	_sound.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	_sound.unit_size = SOUND_UNIT_SIZE
	_sound.volume_db = SOUND_DB
	_sound.position = Vector3(0.0, size.y, 0.0)
	add_child(_sound)
