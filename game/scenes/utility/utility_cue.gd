class_name UtilityCue
extends Node3D
## Zvuky proudu a vody (0.0.9b, pravidla 9, 10, 12, 13). Poslouchá `Events.utility_cue` a přehraje krátký zvuk
## syntetizovaný v kódu (`Synth`, žádné soubory ani AI). Zvuky jsou provizorní (`tmp_*` ve smyslu specifikace).
## Slyší je jen hráč, nejsou hlukem pro zombie.

const Synth := preload("res://scripts/audio/synth.gd")
const RATE: int = 22050
const RANGE_M: float = 18.0
const VOLUME_DB: float = -10.0
## Parametry `Synth.thump_samples`: délka (s), tón (Hz), dolní propust, podíl šumu, seed.
const KINDS: Dictionary = {
	&"blink": [0.05, 1600.0, 0.5, 0.5, 31],
	&"sputter": [0.45, 300.0, 0.15, 0.9, 32],
	&"drip": [0.09, 900.0, 0.4, 0.15, 33],
	&"power_off": [0.18, 140.0, 0.1, 0.4, 34],
	&"curtain": [0.3, 500.0, 0.35, 0.95, 35],
	&"dark_bump": [0.22, 95.0, 0.12, 0.55, 36],
	&"dark_rattle": [0.3, 420.0, 0.5, 0.7, 37],
}

var _streams: Dictionary = {}


func _ready() -> void:
	Events.utility_cue.connect(_on_cue)
	Events.curtain_changed.connect(_on_curtain)
	Events.dark_bumped.connect(_on_dark_bumped)


## Šustění závěsu u hráče (jen pro hráče, hluk pro zombie se nemění).
func _on_curtain(_opening_id: String, _covered: bool) -> void:
	var player := Actors.first_player(get_tree())  # dočasně místní hráč (co-op), viz Actors.first_player
	if player != null:
		_on_cue(&"curtain", player.global_position)


## Náraz ve tmě: dutý klapot a o chvilku později drnčení věci.
func _on_dark_bumped(_player: Node3D, prop: Node3D, _angle: float) -> void:
	if prop == null or not is_instance_valid(prop):
		return
	var pos: Vector3 = prop.global_position
	_on_cue(&"dark_bump", pos)
	get_tree().create_timer(0.08).timeout.connect(_on_cue.bind(&"dark_rattle", pos))


func _on_cue(kind: StringName, pos: Vector3) -> void:
	if not KINDS.has(kind) or not is_inside_tree():
		return
	if not _streams.has(kind):
		var a: Array = KINDS[kind]
		_streams[kind] = Synth.to_wav(Synth.thump_samples(float(a[0]), float(a[1]), float(a[2]), float(a[3]), int(a[4]), RATE), RATE)
	var p := AudioStreamPlayer3D.new()
	p.stream = _streams[kind]
	p.volume_db = VOLUME_DB
	p.max_distance = RANGE_M
	p.unit_size = 4.0
	add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()


## Smyčka hučení sítě (lednice, trafo): 100 Hz s harmonickou, celé periody, ať smyčka nepraská.
static func hum_stream() -> AudioStreamWAV:
	var n: int = RATE / 2
	var samples := PackedFloat32Array()
	samples.resize(n)
	for i in n:
		var t: float = float(i) / float(RATE)
		samples[i] = 0.5 * sin(TAU * 100.0 * t) + 0.25 * sin(TAU * 200.0 * t)
	var wav := Synth.to_wav(samples, RATE)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	return wav
