extends Node3D
## Závěs na okně (0.0.9b, docs/design/proud_a_voda.md 31–38). Greybox tmavá látka v otvoru okna. Zakryté okno
## nepouští světlo ven a blokuje zrak oběma směry jako prkna (těleso ve vrstvě zdí, `sound_transparent`: hluk
## projde), ale nebrání pohybu ani vniknutí. Vlastník (`WindowPane` nebo `light_window`) smí mít metodu
## `curtain_changed(covered)` a `curtain_offered() -> bool`. Pravidla jsou v `CurtainLogic`; E řídí `Melee`.

const Logic := preload("res://scripts/building/curtain_logic.gd")
const WALL_LAYER: int = 2
const CLOTH_COLOR := Color(0.16, 0.13, 0.17)
const DEFAULT_PARAMS := {"cover_s": 1.5, "uncover_s": 0.2, "noise": 1.0}

var opening_id: String = ""
var covered: bool = false
var progress: float = 0.0
var width: float = 1.0
var height: float = 1.2
var center_y: float = 0.0

var _worker: Node3D = null
var _held: bool = false
var _uncover_left: float = 0.0
var _cloth: MeshInstance3D
var _blocker: StaticBody3D


func _enter_tree() -> void:
	add_to_group("window_curtain")


func _ready() -> void:
	_cloth = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(width, height, 0.06)
	_cloth.mesh = bm
	_cloth.position = Vector3(0.0, center_y, 0.0)
	var m := StandardMaterial3D.new()
	m.albedo_color = CLOTH_COLOR
	_cloth.material_override = m
	_cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_cloth)
	_blocker = StaticBody3D.new()
	_blocker.name = "CurtainSight"
	_blocker.add_to_group("sound_transparent")
	_blocker.collision_layer = 0
	_blocker.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, height, 0.06)
	cs.shape = box
	cs.position = Vector3(0.0, center_y, 0.0)
	_blocker.add_child(cs)
	add_child(_blocker)
	_sync()


func params() -> Dictionary:
	var d := get_tree().get_first_node_in_group("utility_director") if is_inside_tree() else null
	return d.call("curtain_params") if d != null else DEFAULT_PARAMS


## Nabízí se závěs (ne na zatlučeném okně, pravidlo 34)?
func usable() -> bool:
	var o := get_parent()
	return o == null or not o.has_method("curtain_offered") or bool(o.call("curtain_offered"))


func is_working(actor: Node3D) -> bool:
	return _worker != null and _worker == actor


func start_cover(actor: Node3D) -> bool:
	if covered or (_worker != null and is_instance_valid(_worker) and _worker != actor):
		return false
	_worker = actor
	_held = true
	progress = 0.0
	Events.noise_emitted.emit(global_position, float(params()["noise"]), actor)
	return true


func set_held(actor: Node3D, held: bool) -> void:
	if actor == _worker:
		_held = held


## Pohyb nebo jiná akce zakrývání zruší, okno zůstane odkryté.
func interrupt(actor: Node3D) -> void:
	if actor == _worker:
		_cancel()


## Stisk E na zakrytém okně: odhrnutí, hotovo za `uncover_s`.
func uncover(actor: Node3D) -> void:
	if not covered:
		return
	_uncover_left = float(params()["uncover_s"])
	Events.noise_emitted.emit(global_position, float(params()["noise"]), actor)
	if _uncover_left <= 0.0:
		_set_covered(false)


## Obnova z `BuildingDiff` (bez hluku a bez signálu).
func restore(p_covered: bool) -> void:
	covered = p_covered
	progress = 1.0 if covered else 0.0
	if is_inside_tree():
		_sync()
		_notify_owner()


func _cancel() -> void:
	_worker = null
	progress = 0.0
	_sync()


func _physics_process(delta: float) -> void:
	if _uncover_left > 0.0:
		_uncover_left = Logic.uncover_step(_uncover_left, delta)
		if _uncover_left <= 0.0:
			_set_covered(false)
		return
	if _worker == null:
		return
	if not is_instance_valid(_worker):
		_cancel()
		return
	var r := Logic.cover_step(progress, _held, false, delta, float(params()["cover_s"]))
	if bool(r["cancelled"]):
		_cancel()
		return
	progress = float(r["progress"])
	if bool(r["done"]):
		_worker = null
		_set_covered(true)
		return
	_sync()


func _set_covered(value: bool) -> void:
	covered = value
	progress = 1.0 if value else 0.0
	_sync()
	_notify_owner()
	Events.curtain_changed.emit(opening_id, covered)


func _notify_owner() -> void:
	var o := get_parent()
	if o != null and o.has_method("curtain_changed"):
		o.call("curtain_changed", covered)


## Látka se roztahuje podle postupu, těleso pro zrak stojí jen u zakrytého okna.
func _sync() -> void:
	if _cloth == null:
		return
	_cloth.visible = progress > 0.0 or covered
	_cloth.scale = Vector3(maxf(progress, 0.05) if not covered else 1.0, 1.0, 1.0)
	_blocker.collision_layer = WALL_LAYER if Logic.blocks_sight(covered) else 0
