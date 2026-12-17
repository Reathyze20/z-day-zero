class_name ViewField
extends Node
## Zorné pole hráče (docs/design/smysly.md, pravidla 6–15 a 23): které živé postavy (skupina `viewable`)
## hráč na obrazovce vidí. Ostatní plynule zprůhlední a skryje i se stínem (`GeometryInstance3D.transparency`
## a `visible` na modelu, žádný shader). Svět a mrtvá těla se neřeší. Vzniká v `Player._ready` (každý hráč
## má své, co-op), parametry čte z hráče (`tune_view_*`, `view_yaw`).
## Vyhodnocení jede `tune_view_update_rate` Hz rozloženě mezi postavy (paprsek zdi jen kandidátovi po
## úhlu a dosahu), plynulé mizení každý snímek (jen matematika, žádné dotazy).

const View := preload("res://scripts/player/view_logic.gd")

## Vrstva zdí, kterou zastaví zrak (zeď, auto, sloup, zavřené dveře); stejná jako u zraku zombie.
const WALL_MASK: int = 2
## Výška očí cíle (m) pro paprsek.
const TARGET_EYE: float = 1.0
## Jak dlouho po zásahu hráčem zůstane zasažená postava vidět (pravidlo 12), s.
const HIT_VISIBLE_TIME: float = 1.0
## Barvy F3: střed, periferie, blízký dotek.
const COLOR_CENTER := Color(0.2, 0.9, 0.3, 0.16)
const COLOR_PERIPHERAL := Color(0.9, 0.9, 0.2, 0.10)
const COLOR_SENSE := Color(1.0, 1.0, 1.0, 0.18)

var _player: Player
## id postavy → záznam {node, vis (View.visibility_*), sees, reason, zone, last_seen, hidden_geoms, geoms, fading}.
var _chars: Dictionary = {}
var _frame: int = 0
var _clock: float = 0.0
var _cone: MeshInstance3D = null
var _cone_mesh: ImmediateMesh = null
## id postavy → štítek důvodu skrytí (F3).
var _labels: Dictionary = {}


func _ready() -> void:
	_player = get_parent() as Player
	add_to_group("view_field")
	Events.zombie_hit.connect(_on_zombie_hit)


func _exit_tree() -> void:
	_restore_all()


func _physics_process(delta: float) -> void:
	if _player == null:
		return
	_clock += delta
	_frame += 1
	var nodes := get_tree().get_nodes_in_group("viewable")
	var params := view_params()
	var eye := _player.global_position + Vector3(0.0, View.EYE_HEIGHT, 0.0)
	var every := maxi(1, roundi(float(Engine.physics_ticks_per_second) / maxf(_player.tune_view_update_rate, 1.0)))
	var present: Dictionary = {}
	var ghost := _ghost_mode()
	for i in nodes.size():
		var node := nodes[i] as Node3D
		if node == null or not is_instance_valid(node):
			continue
		var id := node.get_instance_id()
		present[id] = true
		var rec: Dictionary = _chars.get(id, {})
		if rec.is_empty():
			rec = {"node": node, "vis": View.visibility_initial(), "sees": false,
				"reason": View.Reason.ANGLE, "last_seen": -INF, "geoms": [], "hidden": {},
				"forced_until": -INF, "dist": INF, "angle": 0.0, "tinted": false}
			_chars[id] = rec
		if (_frame + i) % every == 0:
			_evaluate(rec, node, eye, params)
		_apply(rec, node, delta, ghost)
	# Postavy, které z pole zmizely (zabité, odstraněné): vrátit vzhled.
	for id in _chars.keys():
		if not present.has(id):
			_forget(id)
	_update_cone(params, ghost)


## Čísla zorného pole z hráče.
func view_params() -> Dictionary:
	return View.view_params(_player.tune_view_half_angle, _player.tune_view_peripheral_angle,
		_player.tune_view_range, _player.tune_view_peripheral_range, _player.tune_view_sense_radius)


func _evaluate(rec: Dictionary, node: Node3D, eye: Vector3, params: Dictionary) -> void:
	var target := node.global_position
	var zone := View.view_zone(eye, _player.view_yaw, target, params)
	var wall := false
	if View.needs_wall_ray(zone):
		var query := PhysicsRayQueryParameters3D.create(eye, target + Vector3(0.0, TARGET_EYE, 0.0), WALL_MASK)
		wall = not _player.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
	var reason := View.view_reason(zone, wall)
	rec["reason"] = reason
	rec["sees"] = View.is_seen(reason)
	var to := Vector2(target.x - eye.x, target.z - eye.z)
	rec["dist"] = to.length()
	var forward := Vector2(-sin(_player.view_yaw), -cos(_player.view_yaw))
	rec["angle"] = rad_to_deg(absf(forward.angle_to(to))) if to.length() > 0.001 else 0.0


## Plynulá viditelnost jedné postavy a její promítnutí do modelu.
func _apply(rec: Dictionary, node: Node3D, delta: float, ghost: bool) -> void:
	var forced := _forced(rec, node)
	var before: bool = rec["vis"]["shown"]
	var vis := View.visibility_step(rec["vis"], bool(rec["sees"]), forced, delta, _player.tune_view_fade_time,
		_player.tune_view_hold_time)
	rec["vis"] = vis
	var shown: bool = vis["shown"]
	if shown:
		rec["last_seen"] = _clock
	if shown != before:
		Events.view_changed.emit(_player, node, shown, float(rec["dist"]), float(rec["angle"]))
	var alpha := float(vis["alpha"])
	var geoms: Array = rec["geoms"]
	if shown != before or geoms.is_empty():
		geoms = _geometries(rec, node)
	var hidden: Dictionary = rec["hidden"]
	if alpha <= 0.0 and not ghost:
		# Úplně skrytá: vypnout i stín (visible = false), zapamatovat, co bylo viditelné.
		for g: GeometryInstance3D in geoms:
			if is_instance_valid(g) and g.visible and not hidden.has(g.get_instance_id()):
				hidden[g.get_instance_id()] = g
				g.visible = false
		_show_label(rec, node, false)
		return
	if alpha >= 1.0 and hidden.is_empty() and not bool(rec["tinted"]):
		return
	# Zase vidět (nebo duch ve F3): vrátit viditelnost částem, které skryl ViewField.
	for id in hidden.keys():
		var h := hidden[id] as GeometryInstance3D
		if is_instance_valid(h):
			h.visible = true
	hidden.clear()
	var transparency := 1.0 - alpha
	if ghost and alpha < 1.0:
		transparency = 1.0 - maxf(alpha, _player.tune_view_ghost_alpha)
	rec["tinted"] = alpha < 1.0
	for g: GeometryInstance3D in geoms:
		if is_instance_valid(g):
			g.transparency = transparency
	_show_label(rec, node, ghost and alpha < 1.0)


## Geometrie pod `Visual` postavy (model i kapsle), znovu načtená při každé změně viditelnosti.
func _geometries(rec: Dictionary, node: Node3D) -> Array:
	var visual := node.get_node_or_null("Visual")
	var out: Array = []
	if visual != null:
		for g in visual.find_children("*", "GeometryInstance3D", true, false):
			out.append(g)
	rec["geoms"] = out
	return out


## Výjimky pravidla 12: postava ve stavu útoku, drží hráče, nebo ji hráč právě zasáhl.
func _forced(rec: Dictionary, node: Node3D) -> bool:
	if float(rec["forced_until"]) > _clock:
		return true
	return node.has_method("view_forced") and bool(node.call("view_forced"))


func _on_zombie_hit(zombie: Node3D, attacker: Node3D, _hit: HitInfo) -> void:
	if attacker != _player:
		return
	var rec: Dictionary = _chars.get(zombie.get_instance_id(), {})
	if not rec.is_empty():
		rec["forced_until"] = _clock + HIT_VISIBLE_TIME


func _forget(id: int) -> void:
	var rec: Dictionary = _chars[id]
	_restore(rec)
	_chars.erase(id)
	if _labels.has(id):
		(_labels[id] as Node).queue_free()
		_labels.erase(id)


func _restore(rec: Dictionary) -> void:
	for gid in (rec["hidden"] as Dictionary).keys():
		var g := rec["hidden"][gid] as GeometryInstance3D
		if is_instance_valid(g):
			g.visible = true
	(rec["hidden"] as Dictionary).clear()
	for g: GeometryInstance3D in rec["geoms"]:
		if is_instance_valid(g):
			g.transparency = 0.0


func _restore_all() -> void:
	for id in _chars.keys():
		_restore(_chars[id])
	_chars.clear()


# --- Dotazy pro záznam pokusů a zvuk -------------------------------------------

## Vidí hráč právě tuto postavu (po hysterezi a výjimkách)?
func is_shown(node: Node) -> bool:
	if node == null:
		return false
	var rec: Dictionary = _chars.get(node.get_instance_id(), {})
	return not rec.is_empty() and bool(rec["vis"]["shown"])


## Důvod, proč postava je nebo není vidět (`View.Reason`), nebo ANGLE, když ji pole nezná.
func reason_of(node: Node) -> int:
	var rec: Dictionary = _chars.get(node.get_instance_id(), {}) if node != null else {}
	return int(rec["reason"]) if not rec.is_empty() else View.Reason.ANGLE


## Sekundy od posledního zahlédnutí postavy; INF, když ji hráč ještě neviděl.
func seen_ago(node: Node) -> float:
	var rec: Dictionary = _chars.get(node.get_instance_id(), {}) if node != null else {}
	if rec.is_empty() or is_inf(float(rec["last_seen"])):
		return INF
	return _clock - float(rec["last_seen"])


# --- F3 ---------------------------------------------------------------------

func _ghost_mode() -> bool:
	var overlay := get_tree().get_first_node_in_group("debug_overlay")
	return overlay != null and bool(overlay.call("is_enabled"))


func _show_label(rec: Dictionary, node: Node3D, on: bool) -> void:
	var id := node.get_instance_id()
	var label := _labels.get(id) as Label3D
	if not on:
		if label != null:
			label.visible = false
		return
	if label == null:
		label = Label3D.new()
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.pixel_size = 0.01
		label.modulate = Color(1.0, 0.8, 0.3)
		label.top_level = true
		add_child(label)
		_labels[id] = label
	label.visible = true
	label.text = View.reason_name(int(rec["reason"]))
	label.global_position = node.global_position + Vector3(0.0, 2.3, 0.0)


## Výseč středu a periferie a kruh blízkého dotyku kolem `view_yaw` (pravidlo 23), jen když je F3 zapnuté.
func _update_cone(params: Dictionary, on: bool) -> void:
	if not on:
		if _cone != null:
			_cone.visible = false
		return
	if _cone == null:
		_cone_mesh = ImmediateMesh.new()
		_cone = MeshInstance3D.new()
		_cone.mesh = _cone_mesh
		_cone.top_level = true
		_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.vertex_color_use_as_albedo = true
		mat.no_depth_test = true
		_cone.material_override = mat
		add_child(_cone)
	_cone.visible = true
	_cone.global_transform = Transform3D.IDENTITY
	_cone_mesh.clear_surfaces()
	var origin := _player.global_position + Vector3(0.0, 0.08, 0.0)
	_fan(origin, _player.view_yaw, float(params["peripheral"]), float(params["peripheral_range"]), COLOR_PERIPHERAL)
	_fan(origin + Vector3(0.0, 0.01, 0.0), _player.view_yaw, float(params["half"]), float(params["range"]), COLOR_CENTER)
	if float(params["sense"]) > 0.0:
		_fan(origin + Vector3(0.0, 0.02, 0.0), 0.0, 180.0, float(params["sense"]), COLOR_SENSE)


func _fan(origin: Vector3, yaw: float, half_deg: float, radius: float, color: Color) -> void:
	var pts := View.sector_points(origin, yaw, half_deg, radius, 24)
	_cone_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1, pts.size() - 1):
		for v in [pts[0], pts[i], pts[i + 1]]:
			_cone_mesh.surface_set_color(color)
			_cone_mesh.surface_add_vertex(v)
	_cone_mesh.surface_end()
