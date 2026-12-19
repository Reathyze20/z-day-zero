extends Node3D
## Zvuky těla hráče (docs/design/telo_a_utek.md, pravidla 65, 77, 78), zástupné zvuky ze `synth.gd`.
## Jen pro hráče: `Events.noise_emitted` nevysílá, zombie nic navíc neslyší. Každý hráč má svůj (co-op),
## vytváří ho `Player` v `_ready` a reaguje jen na události svého hráče.
## Každý druh zvuku má vlastní `AudioStreamPlayer3D`, ať se hlasitosti nepřebíjejí.

const Synth := preload("res://scripts/audio/synth.gd")
const Footsteps := preload("res://scripts/player/footsteps.gd")
const Stamina := preload("res://scripts/player/stamina.gd")

const RATE: int = 22050
## Gesto „nejde“ (65): hlasitost (dB). Slábnutí se vzdáleností (m) a dosah (m) pro všechny zvuky těla.
const DENY_VOLUME_DB: float = -10.0
const UNIT_SIZE: float = 4.0
const RANGE_M: float = 25.0

## Vzorky se spočítají jednou pro všechny hráče.
static var _deny_stream: AudioStreamWAV = null
static var _step_stream: AudioStreamWAV = null
static var _land_stream: AudioStreamWAV = null

var _player: Node3D
var _deny: AudioStreamPlayer3D
var _step: AudioStreamPlayer3D
var _land: AudioStreamPlayer3D


func _ready() -> void:
	_player = get_parent() as Node3D
	_deny = _make_player("Deny")
	_step = _make_player("Step")
	_land = _make_player("Land")
	Events.action_denied.connect(_on_action_denied)
	Events.player_stepped.connect(_on_player_stepped)
	Events.player_landed.connect(_on_player_landed)


func _make_player(node_name: String) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = node_name
	p.unit_size = UNIT_SIZE
	p.max_distance = RANGE_M
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.max_polyphony = 2
	add_child(p)
	return p


## Gesto „nejde“ (pravidlo 65): tupý ťuk.
func play_deny() -> void:
	if _deny_stream == null:
		_deny_stream = Synth.to_wav(Synth.deny_samples(RATE), RATE)
	_deny.stream = _deny_stream
	_deny.volume_db = DENY_VOLUME_DB
	if is_inside_tree():
		_deny.play()


func _on_action_denied(player: Node3D, _kind: int) -> void:
	if player == _player:
		play_deny()


## Krok (pravidlo 77): ve stejné chvíli jako hluk kroku, hlasitost podle režimu.
func play_step(mode: int) -> void:
	if _step_stream == null:
		_step_stream = Synth.to_wav(Synth.step_samples(RATE), RATE)
	_step.stream = _step_stream
	_step.volume_db = Footsteps.volume_db(mode as Stamina.Mode, _tune("tune_step_volume_db", -12.0))
	if is_inside_tree():
		_step.play()


## Dopad po přeskoku (pravidlo 78).
func play_land(tired: bool) -> void:
	if _land_stream == null:
		_land_stream = Synth.to_wav(Synth.land_samples(RATE), RATE)
	_land.stream = _land_stream
	_land.volume_db = Footsteps.landing_volume_db(_tune("tune_land_volume_db", -8.0), tired)
	if is_inside_tree():
		_land.play()


func _tune(prop: String, fallback: float) -> float:
	if _player != null and prop in _player:
		return float(_player.get(prop))
	return fallback


func _on_player_stepped(player: Node3D, mode: int) -> void:
	if player == _player:
		play_step(mode)


func _on_player_landed(player: Node3D, tired: bool) -> void:
	if player == _player:
		play_land(tired)
