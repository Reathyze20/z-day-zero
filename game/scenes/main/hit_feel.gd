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
## Nápis „slabé“ (pravidlo 94): výška nad zombií a šedá barva (greybox).
const WEAK_LABEL_HEIGHT: float = 2.1
const WEAK_LABEL_COLOR: Color = Color(0.7, 0.7, 0.7)

## Třísky: počet = min(max, round(per_joule × KE × H)).
@export_range(0.0, 0.2, 0.01) var tune_chips_per_joule: float = 0.08
@export_range(0, 30, 1) var tune_chips_max: int = 12
## Hlasitost zvuku zásahu podle KE × H / 110 (0–1) mezi min a max.
@export_range(-40.0, -10.0, 0.5) var tune_hit_volume_min_db: float = -24.0
@export_range(-12.0, 0.0, 0.5) var tune_hit_volume_max_db: float = -3.0
## Nápis „slabé“ nad zombií u zásahu, který ubere méně HP (obrana 12, pravidlo 94). 0 = vypnuto.
## Kolo 2B (pravidlo 101): 5 → 3 spolu s `tune_damage_scale` × 0,6 (stejné předměty „slabé“).
@export_range(0.0, 15.0, 0.5) var tune_weak_hit_damage: float = 3.0
@export_range(0.0, 1.5, 0.05) var tune_weak_label_time: float = 0.6

var _players: Array[AudioStreamPlayer3D] = []
var _next_player: int = 0
var _chips: Array[CPUParticles3D] = []
var _next_chips: int = 0
var _streams: Dictionary = {}
## KE × H posledního zásahu: rozbití přijde hned po něm a zní stejně silně.
var _last_energy_h: float = 0.0
## Nápisy „slabé“: Label3D → {"zombie": Node3D, "left": float}. Jeden na zombii, další zásah ho obnoví.
var _weak_labels: Array[Label3D] = []
var _weak_state: Array[Dictionary] = []
var _next_weak: int = 0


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
		var label := _make_weak_label()
		label.name = "WeakLabel%d" % i
		add_child(label)
		_weak_labels.append(label)
		_weak_state.append({"zombie": null, "left": 0.0})
	Events.zombie_hit.connect(_on_zombie_hit)
	Events.item_broken.connect(_on_item_broken)


func _on_zombie_hit(zombie: Node3D, _attacker: Node3D, hit: HitInfo) -> void:
	if Feel.weak_label(hit.damage, hit.killed, tune_weak_hit_damage, tune_weak_label_time):
		_show_weak(zombie)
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


func _process(delta: float) -> void:
	for i in _weak_labels.size():
		var state := _weak_state[i]
		if float(state["left"]) <= 0.0:
			continue
		state["left"] = float(state["left"]) - delta
		var zombie := state["zombie"] as Node3D
		var label := _weak_labels[i]
		if float(state["left"]) <= 0.0 or not is_instance_valid(zombie) or not zombie.is_inside_tree():
			state["left"] = 0.0
			label.visible = false
			continue
		label.global_position = zombie.global_position + Vector3(0.0, WEAK_LABEL_HEIGHT, 0.0)


## Šedý nápis „slabé“ nad zombií na `tune_weak_label_time` s; nápis téže zombie se jen obnoví.
func _show_weak(zombie: Node3D) -> void:
	if _weak_labels.is_empty():
		return
	var slot := -1
	for i in _weak_state.size():
		if _weak_state[i]["zombie"] == zombie and float(_weak_state[i]["left"]) > 0.0:
			slot = i
	if slot < 0:
		slot = _next_weak
		_next_weak = (_next_weak + 1) % _weak_labels.size()
	_weak_state[slot] = {"zombie": zombie, "left": tune_weak_label_time}
	var label := _weak_labels[slot]
	label.global_position = zombie.global_position + Vector3(0.0, WEAK_LABEL_HEIGHT, 0.0)
	label.visible = true


func _make_weak_label() -> Label3D:
	var label := Label3D.new()
	label.text = "slabé"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 40
	label.outline_size = 10
	label.pixel_size = 0.004
	label.modulate = WEAK_LABEL_COLOR
	label.visible = false
	return label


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
