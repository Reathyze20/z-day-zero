extends Node3D
## Civilisté startovní zóny a siréna (docs/design/start_a_finale.md, pravidla 6–11). Řídí je stav startovní
## zóny z `Events.zone_state_changed`, ne časový skript: Klid chodí po chodnících, Nervozita zrychlí a jde
## od zóny zdroje, Chaos spustí sirénu a civilisté běží ke dveřím nejbližší budovy a zmizí.
## Greybox kapsle bez zásahu do zombie: kolidují jen s prostředím, zombie je nevidí (jiná vrstva).

const Civ := preload("res://scripts/start/civilian_logic.gd")
const Synth := preload("res://scripts/audio/synth.gd")
const CitySpread := preload("res://scripts/city/city_spread.gd")
const CityMetrics := preload("res://scripts/city/city_metrics.gd")

## Okruh od startu hráče (m), ve kterém civilisté chodí (pravidlo 7).
const RING_MIN: float = 30.0
const RING_MAX: float = 60.0
const BODY_Y: float = 0.9
const SIREN_RATE: int = 22050
const SIREN_DB: float = -14.0
const COLOR: Color = Color(0.9, 0.62, 0.2)

@export var level_path: NodePath
@export var director_path: NodePath
@export_range(0, 4, 1) var tune_civilians_start: int = 2
@export_range(1.0, 1.8, 0.05) var tune_civilian_walk_speed: float = 1.3
@export_range(3.0, 6.0, 0.1) var tune_civilian_flee_speed: float = 4.5
@export_range(20.0, 120.0, 5.0) var tune_siren_s: float = 60.0

var phase: Civ.Phase = Civ.Phase.CALM
var _level: Node = null
var _director: Node = null
var _people: Array[Dictionary] = []
var _points: Array[Vector2] = []
var _doors: Array = []
var _home: Rect2 = Rect2()
var _source: Vector2 = Vector2.ZERO
var _key: Array = []
var _rng := RandomNumberGenerator.new()
var _siren: AudioStreamPlayer = null
var _siren_left: float = 0.0
static var _siren_stream: AudioStreamWAV = null


func _ready() -> void:
	add_to_group("tunable")
	_level = get_node_or_null(level_path)
	_director = get_node_or_null(director_path)
	Events.zone_state_changed.connect(_on_zone_state)


func _physics_process(delta: float) -> void:
	if _director == null or _level == null or not bool(_level.call("is_built")):
		return
	var key: Array = [int(_director.get("seed_value")), _director.get("start_zone"), (_level.get("plan") as Dictionary).get("center")]
	if key != _key and _director.get("start_zone") != &"":
		_key = key
		_respawn()
	_step_siren(delta)
	var camera := get_viewport().get_camera_3d()
	for p in _people.duplicate():
		_step_person(p, delta, camera)


func _on_zone_state(zone: StringName, state: int) -> void:
	if _director == null or zone != _director.get("start_zone"):
		return
	var before := phase
	phase = Civ.escalate(phase, state)
	if phase == before:
		return
	_source = _source_position()
	for p in _people:
		p["target"] = _target_for(p)
	if phase == Civ.Phase.CHAOS:
		_start_siren()


func _respawn() -> void:
	for p in _people:
		(p["node"] as Node).queue_free()
	_people.clear()
	phase = Civ.Phase.CALM
	_siren_left = 0.0
	if _siren != null:
		_siren.stop()
	var plan: Dictionary = _level.get("plan")
	var start: Vector3 = _level.call("player_start")
	_points = Civ.street_points(_level.call("spread_streets"), Vector2(start.x, start.z), RING_MIN, RING_MAX)
	_home = CitySpread.home_rect(plan).grow(2.0)
	_doors.clear()
	for sp: Dictionary in CitySpread.spawn_points(plan):
		if not _home.has_point(sp["pos"]):
			_doors.append({"pos": sp["pos"], "building": int(sp["building"])})
	_rng.seed = int(_director.get("seed_value")) + 17
	if _points.is_empty():
		return
	for i in tune_civilians_start:
		var at: Vector2 = _points[_rng.randi_range(0, _points.size() - 1)]
		var person := {"node": _make_body(at), "target": at, "unseen": 0.0}
		_people.append(person)
		person["target"] = _target_for(person)


func _make_body(at: Vector2) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.name = "Civilian"
	body.collision_layer = 0
	body.collision_mask = CityMetrics.WORLD_LAYER | CityMetrics.WALL_LAYER
	body.position = Vector3(at.x, BODY_Y, at.y)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.8
	shape.shape = capsule
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.3
	cm.height = 1.8
	var mat := StandardMaterial3D.new()
	mat.albedo_color = COLOR
	cm.material = mat
	mesh.mesh = cm
	body.add_child(mesh)
	add_child(body)
	return body


func _pos2(p: Dictionary) -> Vector2:
	var n := p["node"] as Node3D
	return Vector2(n.position.x, n.position.z)


## Cíl podle fáze: klid = nahodilý bod chodníku, nervozita = bod daleko od zdroje, chaos = nejbližší dveře.
func _target_for(p: Dictionary) -> Vector2:
	var pos := _pos2(p)
	match phase:
		Civ.Phase.CALM:
			return Civ.pick_waypoint(_points, pos, _rng.randf())
		Civ.Phase.NERVOUS:
			return Civ.away_waypoint(_points, pos, _source)
	var door := Civ.nearest_door(_doors, pos, -1)
	return door if door != Vector2.INF else pos + Civ.away_dir(pos, _source) * 40.0


func _step_person(p: Dictionary, delta: float, camera: Camera3D) -> void:
	var body := p["node"] as CharacterBody3D
	var pos := _pos2(p)
	var target: Vector2 = p["target"]
	var reach: float = Civ.DOOR_REACH if phase == Civ.Phase.CHAOS else 1.0
	if pos.distance_to(target) <= reach:
		if phase == Civ.Phase.CHAOS:
			_remove(p)
			return
		p["target"] = _target_for(p)
		target = p["target"]
	var dir := (target - pos).normalized()
	var speed := Civ.speed_for(phase, tune_civilian_walk_speed, tune_civilian_flee_speed)
	body.velocity = Vector3(dir.x, 0.0, dir.y) * speed
	body.move_and_slide()
	body.position.y = BODY_Y
	if dir.length_squared() > 0.0:
		body.rotation.y = atan2(dir.x, dir.y)
	if phase == Civ.Phase.CHAOS:
		var seen := camera != null and camera.is_position_in_frustum(body.global_position)
		p["unseen"] = 0.0 if seen else float(p["unseen"]) + delta
		if Civ.should_vanish(float(p["unseen"])):
			_remove(p)


func _remove(p: Dictionary) -> void:
	(p["node"] as Node).queue_free()
	_people.erase(p)


## Střed zóny zdroje vypuknutí (směr, odkud civilisté utíkají).
func _source_position() -> Vector2:
	var model: Dictionary = _director.get("model")
	var graph: Dictionary = _director.get("graph")
	var zones: Dictionary = graph.get("zones", {})
	var id: StringName = model.get("source", &"")
	if zones.has(id):
		return zones[id]["center"]
	return Vector2.ZERO


## Siréna: jednorázově na `tune_siren_s`, ambientní bez směru; není to hluk pro zombie (pravidlo 11).
func _start_siren() -> void:
	if _siren == null:
		_siren = AudioStreamPlayer.new()
		_siren.name = "Siren"
		_siren.volume_db = SIREN_DB
		add_child(_siren)
	if _siren_stream == null:
		var samples := Synth.siren_samples(SIREN_RATE)
		_siren_stream = Synth.to_wav(samples, SIREN_RATE)
		_siren_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		_siren_stream.loop_end = samples.size()
	_siren.stream = _siren_stream
	_siren_left = tune_siren_s
	if is_inside_tree():
		_siren.play()


func _step_siren(delta: float) -> void:
	if _siren_left <= 0.0:
		return
	_siren_left -= delta
	if _siren_left <= 0.0 and _siren != null:
		_siren.stop()
