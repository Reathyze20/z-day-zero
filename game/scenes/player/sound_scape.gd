class_name SoundScape
extends Node
## Zvuková scéna hráče (docs/design/smysly.md, pravidla 16–22). Dítě hráče, skupina `sound_scape`.
## Vlastní: poslouchač ve výšce hlavy, pool 3D přehrávačů, útlum akustickou zdí (dolní propust + kratší dosah),
## priority a limit hlasů. NEVLASTNÍ výběr souboru: ten dělá autoload `SoundBank` (větev exp/zvuky),
## ptáme se ho `pick(událost, zástupný_zvuk)`; bez něj hrají zástupné zvuky ze `Synth`.
## Hlas zombie (řev výpadu, zachrčení) přehrává `zombie_voice.gd`; SoundScape rozhoduje, zda ho hráč slyší.

const View := preload("res://scripts/player/view_logic.gd")
const Brain := preload("res://scripts/zombie/zombie_brain.gd")
const Synth := preload("res://scripts/audio/synth.gd")

const ACOUSTIC_MASK: int = 8
const RATE: int = 22050
const MUFFLE_BUS: StringName = &"SoundScapeMuffled"
## Jak často (s) se vyhodnocuje slyšitelnost zdrojů.
const EVAL_INTERVAL: float = 0.1

## Zvuk celé hry (sběrnice Master): 0 = vypnuto, 1 = zapnuto. Režisér 2026-12-19: zástupné zvuky
## jsou zatím strašné, výchozí je ticho; kód zvuků zůstává a jde zapnout v F1.
@export_range(0, 1, 1) var tune_audio_on: int = 0:
	set(value):
		tune_audio_on = value
		AudioServer.set_bus_mute(0, value == 0)
@export_range(0.5, 2.5, 0.1) var tune_audio_listener_height: float = 1.5
@export_range(1.0, 10.0, 0.5) var tune_audio_unit_size: float = 4.0
@export_range(200.0, 8000.0, 100.0) var tune_audio_wall_cutoff_hz: float = 1200.0
@export_range(0.2, 1.0, 0.05) var tune_audio_wall_range_factor: float = 0.6
@export_range(2, 32, 1) var tune_audio_max_voices: int = 12
@export_range(4.0, 30.0, 1.0) var tune_hear_range_wander: float = 10.0
@export_range(4.0, 40.0, 1.0) var tune_hear_range_investigate: float = 14.0
@export_range(8.0, 60.0, 1.0) var tune_hear_range_chase: float = 26.0
@export_range(8.0, 80.0, 1.0) var tune_hear_range_burst: float = 32.0
@export_range(1.0, 3.0, 0.1) var tune_hear_noise_factor: float = 1.5

var _listener: AudioListener3D
var _pool: Array[AudioStreamPlayer3D] = []
## Metadata hlasů, souběžně s `_pool`: {priority, distance} nebo prázdné = volný.
var _voice_meta: Array[Dictionary] = []
## Stav slyšitelnosti po zdrojích: instance_id → {hearing, last_heard, step_t}.
var _sources: Dictionary = {}
var _eval_t: float = 0.0
var _clock: float = 0.0
var _step_stream: AudioStreamWAV = null
var _muffled_ready: bool = false


func _ready() -> void:
	add_to_group("sound_scape")
	add_to_group("tunable")
	AudioServer.set_bus_mute(0, tune_audio_on == 0)
	_listener = AudioListener3D.new()
	_listener.name = "Listener"
	add_child(_listener)
	_listener.make_current()
	_ensure_muffle_bus()
	Events.zombie_alerted.connect(_on_zombie_alerted)
	Events.zombie_burst_telegraphed.connect(_on_zombie_burst_telegraphed)


func _physics_process(delta: float) -> void:
	_clock += delta
	var player := get_parent() as Node3D
	if player == null:
		return
	# Poslouchač míří jako kamera (hráč je shora, ne z první osoby) a sedí ve výšce hlavy.
	_listener.global_position = player.global_position + Vector3(0.0, tune_audio_listener_height, 0.0)
	var cam_player := player as Player
	if cam_player != null:
		var cam_yaw: float = cam_player.camera_yaw
		_listener.global_rotation = Vector3(0.0, float(cam_yaw), 0.0)
	_eval_t += delta
	if _eval_t >= EVAL_INTERVAL:
		_eval_t = 0.0
		_evaluate(player)
	_tick_steps(player, delta)


func _params() -> Dictionary:
	return View.hear_params(tune_hear_range_wander, tune_hear_range_investigate, tune_hear_range_chase,
		tune_hear_range_burst, tune_hear_noise_factor)


## Kolik m je zombie slyšet podle stavu (pravidlo 18).
func range_of(zombie: Node3D) -> float:
	return View.hear_range(int((zombie as Zombie).state), _params())


func _ear(player: Node3D) -> Vector3:
	return player.global_position + Vector3(0.0, tune_audio_listener_height, 0.0)


## Je mezi hráčem a zdrojem akustická zeď (budova, silná zeď)?
func behind_wall(from: Vector3, to: Vector3) -> bool:
	var player := get_parent() as Node3D
	if player == null or not player.is_inside_tree():
		return false
	var query := PhysicsRayQueryParameters3D.create(from, to + Vector3(0.0, 1.0, 0.0), ACOUSTIC_MASK)
	return not player.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _hearing_of(player: Node3D, zombie: Node3D, range_m: float) -> int:
	var d := Vector2(zombie.global_position.x - player.global_position.x,
		zombie.global_position.z - player.global_position.z).length()
	var wall := d <= range_m and behind_wall(_ear(player), zombie.global_position)
	var guaranteed := tune_hear_range_chase * 0.5 if int((zombie as Zombie).state) == Brain.State.CHASE else 0.0
	return View.hearing(d, range_m, wall, tune_audio_wall_range_factor, guaranteed)


## Slyší hráč právě teď řev ohlášení výpadu této zombie (pravidla 25, 27)? Řev má vlastní dosah.
func burst_audible(zombie: Node3D) -> bool:
	var player := get_parent() as Node3D
	if player == null or zombie == null:
		return true
	return _hearing_of(player, zombie, tune_hear_range_burst) != View.Hearing.NONE


## Před kolika s hráč zdroj naposledy slyšel (INF = nikdy), pro záznam `grab`.
func heard_ago(zombie: Node3D) -> float:
	var rec: Dictionary = _sources.get(zombie.get_instance_id(), {})
	if rec.is_empty() or float(rec["last_heard"]) < 0.0:
		return INF
	return _clock - float(rec["last_heard"])


func _evaluate(player: Node3D) -> void:
	var alive: Dictionary = {}
	for node in Actors.zombies(get_tree()):
		var z := node as Node3D
		if z == null or not z.is_visible_in_tree():
			continue
		var id := z.get_instance_id()
		alive[id] = true
		var rec: Dictionary = _sources.get(id, {"hearing": View.Hearing.NONE, "last_heard": -1.0, "step_t": 0.0})
		var h := _hearing_of(player, z, range_of(z))
		if h != View.Hearing.NONE:
			rec["last_heard"] = _clock
		if h != int(rec["hearing"]):
			var d := Vector2(z.global_position.x - player.global_position.x,
				z.global_position.z - player.global_position.z).length()
			Events.sound_heard_changed.emit(player, z, &"step", h != View.Hearing.NONE, d, h == View.Hearing.MUFFLED)
			rec["hearing"] = h
		_sources[id] = rec
	for id in _sources.keys():
		if not alive.has(id):
			_sources.erase(id)


func _tick_steps(player: Node3D, delta: float) -> void:
	for node in Actors.zombies(get_tree()):
		var z := node as CharacterBody3D
		if z == null:
			continue
		var rec: Dictionary = _sources.get(z.get_instance_id(), {})
		if rec.is_empty() or int(rec["hearing"]) == View.Hearing.NONE:
			continue
		var speed := Vector2(z.velocity.x, z.velocity.z).length()
		if speed < 0.4:
			continue
		# Kadence kroků roste s rychlostí (zhruba délka kroku 0,9 m).
		rec["step_t"] = float(rec["step_t"]) - delta
		if float(rec["step_t"]) > 0.0:
			continue
		rec["step_t"] = 0.9 / speed
		var d := Vector2(z.global_position.x - player.global_position.x,
			z.global_position.z - player.global_position.z).length()
		var muffled := int(rec["hearing"]) == View.Hearing.MUFFLED
		if play_at(&"zombie_step", z.global_position, View.step_priority(int((z as Zombie).state)), d, muffled):
			Events.zombie_sound_heard.emit(player, z, &"step", d, range_of(z), muffled)


## Zachrčení zombie (signál pozornosti): slyšet do jejího `tune_alert_sound_range`, zeď dosah zkrátí (pravidlo 42).
func _on_zombie_alerted(zombie: Node3D, _source: StringName, _at: Vector3) -> void:
	var zed := zombie as Zombie
	if zed == null or zed.tune_alert_sound_range <= 0.0:
		return
	_emit_voice(zombie, &"growl", zed.tune_alert_sound_range)


## Řev ohlášení výpadu: slyšet do `tune_hear_range_burst` (pravidla 25 a 42).
func _on_zombie_burst_telegraphed(zombie: Node3D) -> void:
	_emit_voice(zombie, &"roar", tune_hear_range_burst)


func _emit_voice(zombie: Node3D, kind: StringName, range_m: float) -> void:
	var player := get_parent() as Node3D
	if player == null or zombie == null or not is_instance_valid(zombie) or not player.is_inside_tree():
		return
	var h := _hearing_of(player, zombie, range_m)
	if h == View.Hearing.NONE:
		return
	var d := Vector2(zombie.global_position.x - player.global_position.x,
		zombie.global_position.z - player.global_position.z).length()
	Events.zombie_sound_heard.emit(player, zombie, kind, d, range_m, h == View.Hearing.MUFFLED)


## Přehraje zvuk události na pozici s prioritou; limit hlasů a priority řeší `View.voice_to_steal`.
## Stream: z `SoundBank` (po sloučení exp/zvuky), jinak zástupný ze `Synth`.
func play_at(event: StringName, pos: Vector3, priority: int, distance: float, muffled: bool) -> bool:
	_grow_pool()
	var active: Array = []
	var idx_of: Array[int] = []
	for i in _pool.size():
		if _pool[i].playing:
			active.append(_voice_meta[i])
			idx_of.append(i)
		else:
			_voice_meta[i] = {}
	var choice := View.voice_to_steal(active, priority, distance, tune_audio_max_voices)
	var slot := -1
	if choice == View.VOICE_DROP:
		return false
	elif choice == View.VOICE_FREE:
		for i in _pool.size():
			if not _pool[i].playing:
				slot = i
				break
	elif choice == View.VOICE_EXTRA:
		slot = _add_player()
	else:
		slot = idx_of[choice]
	if slot < 0:
		slot = _add_player()
	var p := _pool[slot]
	p.stream = _stream_for(event)
	p.global_position = pos + Vector3(0.0, 1.0, 0.0)
	p.bus = MUFFLE_BUS if muffled and _muffled_ready else &"Master"
	p.unit_size = tune_audio_unit_size
	p.max_distance = maxf(tune_hear_range_burst, 1.0)
	_voice_meta[slot] = {"priority": priority, "distance": distance}
	if p.is_inside_tree():
		p.play()
	return true


func _stream_for(event: StringName) -> AudioStream:
	if _step_stream == null:
		_step_stream = Synth.to_wav(Synth.step_samples(RATE), RATE)
	var bank := get_node_or_null("/root/SoundBank")
	if bank != null and bank.has_method("pick"):  # arch-ok: autoload SoundBank ještě neexistuje (větev exp/zvuky), volání jde přes textový název
		var picked: Variant = bank.call("pick", event, _step_stream)  # arch-ok: viz výše
		if picked is AudioStream:
			return picked
	return _step_stream


func _grow_pool() -> void:
	while _pool.size() < mini(tune_audio_max_voices, 4) and _pool.size() < tune_audio_max_voices:
		_add_player()


func _add_player() -> int:
	var p := AudioStreamPlayer3D.new()
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.unit_size = tune_audio_unit_size
	add_child(p)
	_pool.append(p)
	_voice_meta.append({})
	return _pool.size() - 1


## Sběrnice se zdí: dolní propust. Vytvoří se jednou za běh (sdílená mezi hráči).
func _ensure_muffle_bus() -> void:
	var idx := AudioServer.get_bus_index(MUFFLE_BUS)
	if idx < 0:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, MUFFLE_BUS)
		AudioServer.set_bus_send(idx, &"Master")
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = tune_audio_wall_cutoff_hz
		AudioServer.add_bus_effect(idx, lp)
	_muffled_ready = true
