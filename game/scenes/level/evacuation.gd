extends Node3D
## Evakuace (0.0.10, docs/design/start_a_finale.md, pravidla 13 a 25–31). Průchod v zátarasu vybere město
## (`plan["evac"]`, `EvacGate`), tady běží jednosměrný automat `FinaleLogic.evac_next` na ose šíření:
## ANNOUNCED (místo v rozhlase a na mapě) → OPEN (reflektor, zvuk motoru, bezpečný okruh, spouštěcí
## plocha ukončí běh výsledkem Evakuován) → DEPARTED (odjezd v celém výřezu, průchod zavře kvádr,
## rozhlas mlčí). Jen greybox, žádné vozidlo.

const Fl := preload("res://scripts/finale/finale_logic.gd")
const EvacGate := preload("res://scripts/finale/evac_gate.gd")
const SafeAreas := preload("res://scripts/level/safe_areas.gd")
const Synth := preload("res://scripts/audio/synth.gd")
const CityLayout := preload("res://scripts/city/city_layout.gd")
const CityMetrics := preload("res://scripts/city/city_metrics.gd")
const CityLevel := preload("res://scenes/level/city_level.gd")
const Brain := preload("res://scripts/neighbour/neighbour_brain.gd")

const GROUP: StringName = &"evacuation"
const SOUND_RATE: int = 22050
const IDLE_DB: float = -6.0
const IDLE_UNIT_SIZE: float = 12.0
const DEPART_DB: float = -8.0
## Stožár reflektoru stojí kus od kraje mezery na straně výřezu, hlavice nad průchodem.
const MAST_HEIGHT: float = 5.0
const MAST_OFFSET: float = 1.0
const BEAM_COLOR := Color(1.0, 0.95, 0.8)
const POOL_COLOR := Color(1.0, 0.95, 0.8, 0.3)

@export var level_path: NodePath
@export var director_path: NodePath
## Jak dlouho evakuace čeká od otevření do odjezdu (s na ose, pravidlo 26).
@export_range(60.0, 300.0, 10.0) var tune_evac_wait_s: float = 150.0
## Pojistka: evakuace se otevře nejpozději v tomto čase osy, i když fronta neskončila (pravidlo 26).
@export_range(960.0, 1200.0, 10.0) var tune_evac_open_latest_s: float = 1080.0
## Okruh kolem průchodu, který ve stavu OPEN platí jako domov: nikdo tu nevzniká, bloudění necílí (pravidlo 28).
@export_range(10.0, 40.0, 1.0) var tune_evac_clear_radius: float = 25.0

var state: int = Fl.EvacState.ANNOUNCED
## Průchod z plánu (`EvacGate.from_box` + `label`); prázdný = evakuace v tomto výřezu není.
var gate: Dictionary = {}
var open_at: float = -1.0
var dawn: bool = false
var front_done: bool = false
var _level: CityLevel = null
var _director: SpreadDirector = null
var _model_ref: Dictionary = {}
var _plan_ref: Dictionary = {}
var _props: Node3D = null
var _head_mat: StandardMaterial3D = null
var _pool: MeshInstance3D = null
var _idle: AudioStreamPlayer3D = null
var _depart: AudioStreamPlayer = null


func _ready() -> void:
	add_to_group("tunable")
	add_to_group(GROUP)
	_level = get_node_or_null(level_path) as CityLevel
	_director = get_node_or_null(director_path) as SpreadDirector
	Events.front_done.connect(_on_front_done)
	Events.day_phase_changed.connect(_on_day_phase)


func _physics_process(_delta: float) -> void:
	if not _sync() or gate.is_empty():
		return
	var t: float = SpreadModel.axis_time(_director.model, _director.tune_spread_speed)
	var next: int = Fl.evac_next(state, t, dawn, front_done, open_at, tune_evac_open_latest_s, tune_evac_wait_s)
	if next != state:
		_enter(next, t)
	if state == Fl.EvacState.OPEN:
		set_meta("radius", tune_evac_clear_radius)
		_check_trigger()


## Nový běh šíření nebo nový výřez (jiný model nebo plán) vrátí evakuaci na začátek. Volá se ze všech vstupů,
## aby příznaky z rychlého přetočení (F6) po restartu ředitele nezmizely. Vrací false, dokud není co hrát.
func _sync() -> bool:
	if _director == null or _level == null or not _level.is_built() or _director.model.is_empty():
		return false
	if is_same(_director.model, _model_ref) and is_same(_level.plan, _plan_ref):
		return true
	_model_ref = _director.model
	_plan_ref = _level.plan
	_reset()
	gate = _level.plan.get("evac", {})
	if gate.is_empty():
		push_warning("Evakuace: výřez %s nemá průchod v zátarasu" % _level.code)
		return true
	_director.set_place("evakuace", String(gate["label"]), gate["pos"])
	_build_props()
	return true


func _reset() -> void:
	state = Fl.EvacState.ANNOUNCED
	open_at = -1.0
	dawn = false
	front_done = false
	gate = {}
	remove_from_group(SafeAreas.AREA_GROUP)
	if _props != null:
		_props.queue_free()
		_props = null
	_idle = null
	_pool = null
	_head_mat = null
	if _depart != null:
		_depart.stop()


func _on_front_done() -> void:
	if _sync():
		front_done = true


## Pravidlo 13: `evakuace` znovu na začátku soumraku; svítání je podmínka otevření (pravidlo 26).
func _on_day_phase(phase: int) -> void:
	if not _sync():
		return
	if phase == DayClock.Phase.DAWN:
		dawn = true
	elif phase == DayClock.Phase.DUSK and state == Fl.EvacState.ANNOUNCED and not gate.is_empty():
		_director.announce("evakuace", gate["pos"])


## Rychlá cesta (F6, kouřový test): otevře evakuaci hned, jako by začalo svítání a fronta skončila.
func force_open() -> void:
	if not _sync() or gate.is_empty() or state != Fl.EvacState.ANNOUNCED:
		return
	dawn = true
	front_done = true
	_enter(Fl.EvacState.OPEN, SpreadModel.axis_time(_director.model, _director.tune_spread_speed))


## Bod kousek před průchodem uvnitř výřezu (svět), kam F6 postaví hráče.
func approach_point(distance: float) -> Vector3:
	if gate.is_empty():
		return Vector3.INF
	var p: Vector2 = (gate["pos"] as Vector2) + (gate["inward"] as Vector2) * distance
	return Vector3(p.x, CityLevel.SPAWN_Y, p.y)


func _enter(next: int, t: float) -> void:
	state = next
	if next == Fl.EvacState.OPEN:
		open_at = t
		_open()
	elif next == Fl.EvacState.DEPARTED:
		_depart_now()


## Pravidla 27 a 28: reflektor, zvuk z jeho směru, hlášení a bezpečný okruh.
func _open() -> void:
	print("[evakuace] OPEN v %.0f s: %s" % [open_at, gate["label"]])
	_set_beam(true)
	var samples := Synth.evac_idle_samples(SOUND_RATE)
	var stream := Synth.to_wav(samples, SOUND_RATE)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = samples.size()
	_idle.stream = stream
	_idle.play()
	var c: Vector2 = gate["pos"]
	set_meta("center", c)
	set_meta("radius", tune_evac_clear_radius)
	add_to_group(SafeAreas.AREA_GROUP)
	_director.announce("evakuace_probiha", c)


## Pravidla 30 a 31: odjezd slyšet v celém výřezu, průchod zavře kvádr, rozhlas mlčí do konce běhu.
func _depart_now() -> void:
	print("[evakuace] DEPARTED v %.0f s osy" % SpreadModel.axis_time(_director.model, _director.tune_spread_speed))
	_set_beam(false)
	_idle.stop()
	remove_from_group(SafeAreas.AREA_GROUP)
	if _depart == null:
		_depart = AudioStreamPlayer.new()
		_depart.name = "DepartSound"
		_depart.volume_db = DEPART_DB
		add_child(_depart)
		_depart.stream = Synth.to_wav(Synth.evac_depart_samples(SOUND_RATE), SOUND_RATE)
	_depart.play()
	_close_gap()
	_director.mute()


## Pravidlo 29: hráč vešel do mezery (za osu zátarasu) ve stavu OPEN.
func _check_trigger() -> void:
	if _level.outcome != Brain.Outcome.RUNNING:
		return
	for node in Actors.players(get_tree()):
		var pl := node as Node3D
		if pl != null and EvacGate.in_trigger(gate, Vector2(pl.global_position.x, pl.global_position.z)):
			_level.finish_evacuated()
			return


# --- Greybox: stožár s reflektorem, kaluž světla, zavírací kvádr -----------------

func _build_props() -> void:
	_props = Node3D.new()
	_props.name = "EvacProps"
	add_child(_props)
	var c: Vector2 = gate["pos"]
	var along: Vector2 = gate["along"]
	var inward: Vector2 = gate["inward"]
	var foot: Vector2 = c + along * (float(gate["gap"]) * 0.5 + MAST_OFFSET) + inward * MAST_OFFSET
	var mast := MeshInstance3D.new()
	var pole := BoxMesh.new()
	pole.size = Vector3(0.2, MAST_HEIGHT, 0.2)
	mast.mesh = pole
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.3, 0.3, 0.32)
	mast.material_override = grey
	mast.position = Vector3(foot.x, MAST_HEIGHT * 0.5, foot.y)
	_props.add_child(mast)
	var head := MeshInstance3D.new()
	var lamp := BoxMesh.new()
	lamp.size = Vector3(0.7, 0.4, 0.7)
	head.mesh = lamp
	_head_mat = StandardMaterial3D.new()
	head.material_override = _head_mat
	head.position = Vector3(foot.x, MAST_HEIGHT, foot.y)
	_props.add_child(head)
	_pool = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = float(gate["gap"])
	disc.bottom_radius = float(gate["gap"])
	disc.height = 0.02
	_pool.mesh = disc
	var pool_mat := StandardMaterial3D.new()
	pool_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pool_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pool_mat.albedo_color = POOL_COLOR
	_pool.material_override = pool_mat
	_pool.position = Vector3(c.x, 0.03, c.y)
	_props.add_child(_pool)
	_idle = AudioStreamPlayer3D.new()
	_idle.name = "IdleSound"
	_idle.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	_idle.unit_size = IDLE_UNIT_SIZE
	_idle.volume_db = IDLE_DB
	_idle.position = head.position
	_props.add_child(_idle)
	_set_beam(false)


func _set_beam(on: bool) -> void:
	_head_mat.emission_enabled = on
	_head_mat.albedo_color = BEAM_COLOR if on else Color(0.2, 0.2, 0.22)
	_head_mat.emission = BEAM_COLOR
	_head_mat.emission_energy_multiplier = 4.0
	_pool.visible = on


func _close_gap() -> void:
	var cls: Dictionary = CityLayout.barrier_class("barricade")
	var size := Vector3(float(gate["gap"]), float(cls["height"]), float(gate["thickness"]))
	var body := StaticBody3D.new()
	body.name = "EvacClosed"
	body.collision_layer = CityMetrics.WORLD_LAYER
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = cls["color"]
	mesh.material_override = mat
	body.add_child(mesh)
	var c: Vector2 = gate["pos"]
	var along: Vector2 = gate["along"]
	body.position = Vector3(c.x, size.y * 0.5, c.y)
	body.rotation.y = atan2(-along.y, along.x)
	_props.add_child(body)
