extends Node3D
## Pocit zásahu: třísky a syntetický zvuk (0.0.3d Obrana kolo 2, docs/design/obrana.md,
## pravidla 66 a 67). Poslouchá `Events.zombie_hit` a `Events.item_broken`, takže funguje
## pro všechny hráče (co-op). Hit-stop, záblesk a otřes řeší Melee, Zombie a CameraRig.
## Herní hluk (`Events.noise_emitted`) je oddělený, tady jde jen o to, co slyší člověk.

const Feel := preload("res://scripts/player/hit_feel_logic.gd")
const Synth := preload("res://scripts/audio/synth.gd")
const PickupItem := preload("res://scenes/items/pickup_item.gd")

const RATE: int = 22050
const POOL: int = 4
const ENERGY_BINS: int = 5
const SHARP_BINS: int = 3
const CHIP_SIZE: float = 0.04
const CHIP_LIFE: float = 0.4
const BREAK_CHIPS: int = 12
## Tmavě červená půlka třísek (greybox, ne finální krev).
const BLOOD_COLOR: Color = Color(0.4, 0.04, 0.04)
## Rozbití zní jako zásah, jen s dvojnásobným šumem.
const BREAK_NOISE_SCALE: float = 2.0

## Třísky: počet = min(max, round(per_joule × KE × H)).
@export_range(0.0, 0.2, 0.01) var tune_chips_per_joule: float = 0.08
@export_range(0, 30, 1) var tune_chips_max: int = 12
## Hlasitost zvuku zásahu podle KE × H / 110 (0–1) mezi min a max.
@export_range(-40.0, -10.0, 0.5) var tune_hit_volume_min_db: float = -24.0
@export_range(-12.0, 0.0, 0.5) var tune_hit_volume_max_db: float = -3.0

var _players: Array[AudioStreamPlayer3D] = []
var _next_player: int = 0
var _chips: Array[CPUParticles3D] = []
var _next_chips: int = 0
var _streams: Dictionary = {}
## KE × H posledního zásahu: rozbití přijde hned po něm a zní stejně silně.
var _last_energy_h: float = 0.0


func _ready() -> void:
	add_to_group("tunable")
	for i in POOL:
		var player := AudioStreamPlayer3D.new()
		player.name = "Sound%d" % i
		player.max_distance = 40.0
		add_child(player)
		_players.append(player)
		var chips := _make_chips()
		chips.name = "Chips%d" % i
		add_child(chips)
		_chips.append(chips)
	Events.zombie_hit.connect(_on_zombie_hit)
	Events.item_broken.connect(_on_item_broken)


func _on_zombie_hit(_zombie: Node3D, _attacker: Node3D, hit: HitInfo) -> void:
	var eh := hit.energy_h()
	_last_energy_h = eh
	var count := Feel.chip_count(eh, tune_chips_per_joule, tune_chips_max)
	if count > 0:
		_emit_chips(hit.point, hit.dir, count, _material_color(hit.material), true)
	_play(hit.point, hit.material, eh, hit.sharpness, 1.0)


func _on_item_broken(item: Node3D, at: Vector3) -> void:
	var data: ItemData = item.get("data")
	if data == null:
		return
	var material := int(data.material)
	_emit_chips(at, Vector3.ZERO, BREAK_CHIPS, _material_color(material), false)
	_play(at, material, _last_energy_h, data.sharpness, BREAK_NOISE_SCALE)


static func _material_color(material: int) -> Color:
	return PickupItem.MATERIAL_COLORS.get(material, BLOOD_COLOR)


func _make_chips() -> CPUParticles3D:
	var chips := CPUParticles3D.new()
	chips.emitting = false
	chips.one_shot = true
	chips.explosiveness = 1.0
	chips.lifetime = CHIP_LIFE
	chips.local_coords = false
	chips.direction = Vector3.UP
	chips.spread = 55.0
	chips.initial_velocity_min = 1.5
	chips.initial_velocity_max = 3.5
	chips.gravity = Vector3(0.0, -9.8, 0.0)
	chips.angular_velocity_min = -360.0
	chips.angular_velocity_max = 360.0
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * CHIP_SIZE
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mesh.material = mat
	chips.mesh = mesh
	chips.color_initial_ramp = Gradient.new()
	return chips


## Jedna dávka třísek z bodu `at`; `with_blood` = půlka v barvě předmětu, půlka tmavě červená.
func _emit_chips(at: Vector3, dir: Vector3, count: int, color: Color, with_blood: bool) -> void:
	var chips := _chips[_next_chips]
	_next_chips = (_next_chips + 1) % _chips.size()
	var ramp := chips.color_initial_ramp
	ramp.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	if with_blood:
		ramp.offsets = PackedFloat32Array([0.0, 0.5])
		ramp.colors = PackedColorArray([color, BLOOD_COLOR])
	else:
		ramp.offsets = PackedFloat32Array([0.0])
		ramp.colors = PackedColorArray([color])
	var flat := Vector3(dir.x, 0.0, dir.z)
	# Třísky letí nahoru a trochu ve směru rány.
	chips.direction = (Vector3.UP + flat.normalized() * 0.6).normalized() if flat.length() > 0.001 else Vector3.UP
	chips.amount = maxi(count, 1)
	chips.global_position = at
	chips.restart()


## Zvuk zásahu z místa `at` (pravidlo 67).
func _play(at: Vector3, material: int, energy_h: float, sharpness: float, noise_scale: float) -> void:
	if _players.is_empty():
		return
	var player := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	player.stream = _stream(material, Feel.bin(Feel.energy_frac(energy_h), ENERGY_BINS),
		Feel.bin(sharpness, SHARP_BINS), noise_scale)
	player.volume_db = Feel.volume_db(energy_h, tune_hit_volume_min_db, tune_hit_volume_max_db)
	player.global_position = at
	player.play()


## Cache zvuků: materiál × 5 košů energie × 3 koše ostrosti (× zásah / rozbití).
func _stream(material: int, energy_bin: int, sharp_bin: int, noise_scale: float) -> AudioStreamWAV:
	var key := "%d_%d_%d_%s" % [material, energy_bin, sharp_bin, noise_scale]
	if not _streams.has(key):
		var energy := (float(energy_bin) + 0.5) / float(ENERGY_BINS)
		var sharp := (float(sharp_bin) + 0.5) / float(SHARP_BINS)
		_streams[key] = Synth.to_wav(Synth.hit_samples(material, energy, sharp, RATE, noise_scale), RATE)
	return _streams[key]
