class_name ViewField
extends Node
## Zorné pole hráče (docs/design/smysly.md, pravidla 6–15 a 23): které živé postavy (skupina `viewable`)
## hráč na obrazovce vidí. Ostatní plynule zprůhlední a skryje i se stínem (`GeometryInstance3D.transparency`
## a `visible` na modelu, žádný shader). Svět a mrtvá těla se neřeší. Vzniká v `Player._ready` (každý hráč
## má své, co-op), parametry čte z hráče (`tune_view_*`, `view_yaw`).
## Vyhodnocení jede `tune_view_update_rate` Hz rozloženě mezi postavy (zakrytí zdí jen kandidátovi po
## úhlu a dosahu), plynulé mizení každý snímek (jen matematika, žádné dotazy).
## Překážky (pravidla 37–41): půdorysy kolizních tvarů ve vrstvě zdí kolem hráče; z jejich hran je stín
## ve ztmavení i zakrytí postav (jeden zdroj pravdy, `view_occlusion.gd`).

const View := preload("res://scripts/player/view_logic.gd")
const Shade := preload("res://scripts/player/view_shade.gd")
const Memory := preload("res://scripts/player/view_memory.gd")
const Occ := preload("res://scripts/player/view_occlusion.gd")
const Probe := preload("res://scripts/debug/perf_probe.gd")
const Sil := preload("res://scripts/player/view_silhouette.gd")

## Vrstva zdí, kterou zastaví zrak (zeď, auto, sloup, zavřené dveře); stejná jako u zraku zombie.
const WALL_MASK: int = 2
## Překážky (pravidla 37 a 40): okraj dotazu tvaru za dosahem pohledu, posun a interval obnovy seznamu tvarů,
## strop tvarů v dotazu, posun hráče, od kterého se přepočte stín.
const OCC_QUERY_MARGIN: float = 2.0
const OCC_QUERY_MOVE: float = 1.0
const OCC_QUERY_INTERVAL: float = 0.25
const OCC_MAX_SHAPES: int = 128
const SHADOW_MOVE: float = 0.02
## Jak dlouho po zásahu hráčem zůstane zasažená postava vidět (pravidlo 12), s.
const HIT_VISIBLE_TIME: float = 1.0
## Barvy F3: střed, periferie, blízký dotek.
const COLOR_CENTER := Color(0.2, 0.9, 0.3, 0.16)
const COLOR_PERIPHERAL := Color(0.9, 0.9, 0.2, 0.10)
const COLOR_SENSE := Color(1.0, 1.0, 1.0, 0.18)
## Ztmavení mimo pohled (pravidla 28–30): výška nad zemí, úseky prstenců, poloměr dalekého prstence.
const SHADE_LIFT: float = 0.05
const SHADE_STEPS: int = 96
const SHADE_FAR: float = 45.0
## Obrys poslední polohy (pravidla 31–35): rozměry kapsle postavy, kulička, barva, měkký konec, strop.
const MEMORY_HEIGHT: float = 1.8
const MEMORY_RADIUS: float = 0.35
const MEMORY_DOT_RADIUS: float = 0.045
const MEMORY_COLOR := Color(0.22, 0.23, 0.26, 0.8)
const MEMORY_SOFT: float = 0.3
const MAX_OUTLINES: int = 16
const MAX_DOTS: int = 120

var _player: Player
var _day_night: DayNight = null
## id postavy → záznam {node, vis (View.visibility_*), sees, reason, zone, last_seen, hidden_geoms, geoms, fading}.
var _chars: Dictionary = {}
var _frame: int = 0
var _clock: float = 0.0
var _cone: MeshInstance3D = null
var _cone_mesh: ImmediateMesh = null
## id postavy → štítek důvodu skrytí (F3).
var _labels: Dictionary = {}
var _shade: MeshInstance3D = null
var _shade_mesh: ArrayMesh = null
var _shade_mat: StandardMaterial3D = null
## Poslední vykreslený tvar ztmavení (yaw + čísla pohledu + soft), ať se mesh nestaví zbytečně.
var _shade_key: Array = []
var _shade_clock: float = -INF
## id postavy → obrys poslední polohy {pos (Transform3D), points, order, t, count, born}.
var _memory: Dictionary = {}
var _memory_seq: int = 0
var _dots: MultiMeshInstance3D = null
var _dots_mm: MultiMesh = null
## Překážky: kde a kdy proběhl dotaz tvaru, nalezené tvary [{key, owner, shape}], mezipaměť půdorysů
## (klíč → {xf, eye_y, poly}), platné půdorysy a jejich verze.
var _occ_query_at := Vector3(INF, INF, INF)
var _occ_query_clock: float = -INF
var _occ_hits: Array = []
var _occ_cache: Dictionary = {}
var _occ_polys: Array = []
var _occ_version: int = 0
## Hrany přivrácené k oku (relativně k `_occ_origin`), ze kterých je stín i zakrytí postav, a kdy vznikly.
var _occ_origin := Vector2(INF, INF)
var _occ_eye := Vector3.ZERO
var _occ_edges := PackedVector2Array()
var _occ_edges_key: Array = []
var _occ_clock: float = -INF
var _occ_sphere: SphereShape3D = null
## Sdílený materiál siluety režimu 1 (zivy_svet.md, pravidla 29–31).
var _sil_mat: StandardMaterial3D = null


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
	var t_all := Probe.now()
	var nodes := get_tree().get_nodes_in_group("viewable")
	var params := view_params()
	var base := base_view_params()
	var eye := _player.global_position + Vector3(0.0, View.EYE_HEIGHT, 0.0)
	var t_occ := Probe.now()
	_update_occluders(eye, base)
	Probe.add(&"v_occluders", t_occ)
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
				"forced_until": -INF, "dist": INF, "angle": 0.0, "tinted": false, "sil": {}, "covered": false}
			_chars[id] = rec
		if (_frame + i) % every == 0:
			_evaluate(rec, node, eye, params, base)
		_apply(rec, node, delta, ghost)
	# Postavy, které z pole zmizely (zabité, odstraněné): vrátit vzhled.
	for id in _chars.keys():
		if not present.has(id):
			_forget(id)
	_update_cone(params, ghost)
	var t_shade := Probe.now()
	_update_shade(params)
	Probe.add(&"v_shade", t_shade)
	_update_memory(delta)
	Probe.add(&"v_all", t_all)


## Čísla zorného pole z hráče s nočním násobičem dosahu (den_noc.md pravidlo 14; ve dne je násobič 1).
func view_params() -> Dictionary:
	var f := _player.view_factor
	return View.view_params(_player.tune_view_half_angle, _player.tune_view_peripheral_angle,
		_player.tune_view_range * f, _player.tune_view_peripheral_range * f, _player.tune_view_sense_radius)


## Denní čísla zorného pole bez nočního násobiče: pro postavy v osvětlené oblasti (pravidlo 15), dosah dotazu
## překážek a důvod TMA.
func base_view_params() -> Dictionary:
	return View.view_params(_player.tune_view_half_angle, _player.tune_view_peripheral_angle,
		_player.tune_view_range, _player.tune_view_peripheral_range, _player.tune_view_sense_radius)


func _is_lit(pos: Vector3) -> bool:
	if _player.view_factor >= 1.0:
		return false
	if _day_night == null or not is_instance_valid(_day_night):
		_day_night = get_tree().get_first_node_in_group("day_night") as DayNight
		if _day_night == null:
			return false
	return _day_night.is_lit(pos)


func _evaluate(rec: Dictionary, node: Node3D, eye: Vector3, params: Dictionary, base: Dictionary) -> void:
	var target := node.global_position
	# Světlo ruší jen dosah (pravidla 15 a 16): osvětlená postava se posuzuje s denním, zeď a úhel platí dál.
	var zone_day := View.view_zone(eye, _player.view_yaw, target, base)
	var lit := _is_lit(target)
	var zone := zone_day if lit or _player.view_factor >= 1.0 else View.view_zone(eye, _player.view_yaw, target, params)
	var wall := View.needs_wall_ray(zone) and occluded(target)
	var reason := View.view_reason(zone, wall)
	if reason == View.Reason.RANGE or reason == View.Reason.ANGLE:
		reason = View.night_zone(reason, zone_day)
	rec["reason"] = reason
	rec["sees"] = View.is_seen(reason)
	rec["covered"] = _player.tune_view_mode == 1 and not rec["sees"] and Sil.covered(get_tree(), target)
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
	# Režim 1 (pravidla 29–31): mimo pole tmavá silueta místo skrytí, bez štítku a záblesku.
	if Sil.look(_player.tune_view_mode, alpha, bool(rec["covered"]), ghost) == Sil.Look.SILHOUETTE:
		_sil_mat = Sil.material(_sil_mat, _player.tune_view_silhouette_luma, _player.tune_view_silhouette_alpha)
		_unhide(hidden)
		Sil.dress(geoms, rec["sil"], _sil_mat)
		rec["tinted"] = true
		_show_label(rec, node, false)
		return
	Sil.undress(rec["sil"])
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
	_unhide(hidden)
	var transparency := 1.0 - alpha
	if ghost and alpha < 1.0:
		transparency = 1.0 - maxf(alpha, _player.tune_view_ghost_alpha)
	rec["tinted"] = alpha < 1.0
	for g: GeometryInstance3D in geoms:
		if is_instance_valid(g):
			g.transparency = transparency
	_show_label(rec, node, ghost and alpha < 1.0)


func _unhide(hidden: Dictionary) -> void:
	for id in hidden.keys():
		var h := hidden[id] as GeometryInstance3D
		if is_instance_valid(h):
			h.visible = true
	hidden.clear()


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
	var zombie := node as Zombie
	return zombie != null and zombie.view_forced()


func _on_zombie_hit(zombie: Node3D, attacker: Node3D, _hit: HitInfo) -> void:
	if attacker != _player:
		return
	var rec: Dictionary = _chars.get(zombie.get_instance_id(), {})
	if not rec.is_empty():
		rec["forced_until"] = _clock + HIT_VISIBLE_TIME


# --- Čitelnost skrytých postav (pravidla 28–36) ---------------------------------

## Ztmavení všeho mimo pohled: jedna průsvitná plocha těsně nad zemí kolem hráče (pravidla 28–30).
func _update_shade(params: Dictionary) -> void:
	var alpha := _player.tune_view_shade_alpha
	if alpha <= 0.0:
		if _shade != null:
			_shade.visible = false
		return
	if _shade == null:
		_shade_mesh = ArrayMesh.new()
		_shade = MeshInstance3D.new()
		_shade.mesh = _shade_mesh
		_shade.top_level = true
		_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shade_mat = StandardMaterial3D.new()
		_shade_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shade_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shade_mat.vertex_color_use_as_albedo = true
		_shade_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_shade.material_override = _shade_mat
		add_child(_shade)
	_shade.visible = true
	_shade_mat.albedo_color = Color(_player.tune_view_shade_color, alpha)
	var soft := _player.tune_view_shade_soft
	var shadow_soft := _player.tune_view_shadow_soft
	var key: Array = [snappedf(_player.view_yaw, 0.0005), params["half"], params["peripheral"], params["range"],
		params["peripheral_range"], params["sense"], soft, shadow_soft, _occ_edges_key]
	if key == _shade_key or _clock - _shade_clock < 1.0 / clampf(_player.tune_view_shadow_rate, 1.0, 240.0) - 0.0001:
		return
	_shade_key = key
	_shade_clock = _clock
	# Plocha leží tam, odkud byl stín spočítán (pravidlo 40), mezi přepočty se s hráčem neposouvá.
	_shade.global_transform = Transform3D(Basis.IDENTITY, Vector3(_occ_eye.x, _player.global_position.y + SHADE_LIFT,
		_occ_eye.z))
	var angles := Occ.sample_angles(SHADE_STEPS, _occ_edges)
	var reach := Occ.profile(angles, _occ_edges, SHADE_FAR)
	var arrays := Shade.build_rings(_player.view_yaw, params, soft, angles, reach, shadow_soft, SHADE_FAR)
	var surface: Array = []
	surface.resize(Mesh.ARRAY_MAX)
	surface[Mesh.ARRAY_VERTEX] = arrays["vertices"]
	surface[Mesh.ARRAY_COLOR] = arrays["colors"]
	surface[Mesh.ARRAY_INDEX] = arrays["indices"]
	_shade_mesh.clear_surfaces()
	_shade_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)


## Postava právě zmizela z pohledu: na jejím posledním viditelném místě vznikne obrys z kuliček (pravidla 31–32).
func _start_memory(rec: Dictionary, node: Node3D) -> void:
	if _player.tune_view_memory_time <= 0.0 or not rec.has("last_xform"):
		return
	if node.get("dead") == true or node.is_queued_for_deletion():
		return
	_memory_seq += 1
	var seed_value := node.get_instance_id() * 31 + _memory_seq
	var count := clampi(_player.tune_view_memory_dots, 1, MAX_DOTS)
	var xf: Transform3D = rec["last_xform"]
	_memory[node.get_instance_id()] = {"xf": Transform3D(xf.basis.orthonormalized(), xf.origin),
		"points": Memory.sample_points(seed_value, count, MEMORY_HEIGHT, MEMORY_RADIUS),
		"order": Memory.fade_order(seed_value, count), "t": 0.0, "count": count, "born": _memory_seq}
	while _memory.size() > MAX_OUTLINES:
		var oldest := -1
		for id in _memory.keys():
			if oldest < 0 or int(_memory[id]["born"]) < int(_memory[oldest]["born"]):
				oldest = id
		_memory.erase(oldest)


## Stav a vykreslení všech obrysů jedním MultiMeshem (pravidla 33–35).
func _update_memory(delta: float) -> void:
	var total := _player.tune_view_memory_time
	if _memory.is_empty() and (_dots == null or _dots_mm.visible_instance_count == 0):
		return
	if _dots == null:
		_dots_mm = MultiMesh.new()
		_dots_mm.transform_format = MultiMesh.TRANSFORM_3D
		_dots_mm.use_colors = true
		var sphere := SphereMesh.new()
		sphere.radius = MEMORY_DOT_RADIUS
		sphere.height = MEMORY_DOT_RADIUS * 2.0
		sphere.radial_segments = 4
		sphere.rings = 2
		_dots_mm.mesh = sphere
		_dots_mm.instance_count = MAX_OUTLINES * MAX_DOTS
		_dots_mm.visible_instance_count = 0
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.vertex_color_use_as_albedo = true
		_dots = MultiMeshInstance3D.new()
		_dots.multimesh = _dots_mm
		_dots.material_override = mat
		_dots.top_level = true
		_dots.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_dots)
	var n := 0
	for id in _memory.keys():
		var m: Dictionary = _memory[id]
		m["t"] = float(m["t"]) + delta
		var t: float = m["t"]
		if Memory.is_expired(t, total):
			_memory.erase(id)
			continue
		var xf: Transform3D = m["xf"]
		var points: PackedVector3Array = m["points"]
		var order: PackedInt32Array = m["order"]
		var count: int = m["count"]
		for i in count:
			var a := Memory.dot_alpha(order[i], count, t, total, MEMORY_SOFT)
			if a <= 0.0:
				continue
			_dots_mm.set_instance_transform(n, Transform3D(Basis.IDENTITY, xf * points[i]))
			_dots_mm.set_instance_color(n, Color(MEMORY_COLOR, MEMORY_COLOR.a * a))
			n += 1
	_dots_mm.visible_instance_count = n


func _forget(id: int) -> void:
	var rec: Dictionary = _chars[id]
	_restore(rec)
	_chars.erase(id)
	if _labels.has(id):
		(_labels[id] as Node).queue_free()
		_labels.erase(id)


func _restore(rec: Dictionary) -> void:
	# Uzly mohly být mezitím uvolněné (např. soused první proměny při nové stavbě), proto nejdřív Variant a až pak přetypování.
	for gid in (rec["hidden"] as Dictionary).keys():
		var hidden: Variant = rec["hidden"][gid]
		if is_instance_valid(hidden):
			(hidden as GeometryInstance3D).visible = true
	(rec["hidden"] as Dictionary).clear()
	Sil.undress(rec["sil"])
	for geom: Variant in rec["geoms"]:
		if is_instance_valid(geom):
			(geom as GeometryInstance3D).transparency = 0.0


func _restore_all() -> void:
	for id in _chars.keys():
		_restore(_chars[id])
	_chars.clear()


# --- Překážky (pravidla 37–41) --------------------------------------------------

## Obnoví seznam tvarů ve vrstvě zdí kolem hráče, jejich půdorysy a hrany přivrácené k oku. Hrany (a s nimi
## stín) se přepočtou nejvýš `tune_view_shadow_rate` krát za sekundu a jen při posunu, změně půdorysů nebo dosahu.
func _update_occluders(eye: Vector3, params: Dictionary) -> void:
	var radius := maxf(float(params["range"]), float(params["peripheral_range"]))
	var interval := 1.0 / clampf(_player.tune_view_shadow_rate, 1.0, 240.0)
	if _clock - _occ_clock < interval - 0.0001:
		return
	if eye.distance_to(_occ_query_at) > OCC_QUERY_MOVE or _clock - _occ_query_clock >= OCC_QUERY_INTERVAL:
		_query_occluders(eye, radius)
	var origin := Vector2(eye.x, eye.z)
	var key: Array = [_occ_version, radius]
	if origin.distance_to(_occ_origin) <= SHADOW_MOVE and key == _occ_edges_key.slice(0, 2):
		return
	_occ_clock = _clock
	_occ_origin = origin
	_occ_eye = eye
	_occ_edges = Occ.front_edges(origin, _occ_polys, radius)
	_occ_edges_key = [_occ_version, radius, origin]


## Dotaz tvaru (koule dosah + 2 m) do vrstvy zdí a obnova půdorysů z mezipaměti (přepočet jen při změně
## transformace tvaru nebo výšky očí).
func _query_occluders(eye: Vector3, radius: float) -> void:
	_occ_query_at = eye
	_occ_query_clock = _clock
	if _occ_sphere == null:
		_occ_sphere = SphereShape3D.new()
	_occ_sphere.radius = radius + OCC_QUERY_MARGIN
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _occ_sphere
	query.transform = Transform3D(Basis.IDENTITY, eye)
	query.collision_mask = WALL_MASK
	var hits := _player.get_world_3d().direct_space_state.intersect_shape(query, OCC_MAX_SHAPES)
	var changed := false
	var polys: Array = []
	var fresh: Dictionary = {}
	for hit: Dictionary in hits:
		var body := hit["collider"] as CollisionObject3D
		if body == null:
			continue
		var owner_id := body.shape_find_owner(int(hit["shape"]))
		var owner := body.shape_owner_get_owner(owner_id) as Node3D
		var shape := body.shape_owner_get_shape(owner_id, 0)
		if owner == null or shape == null:
			continue
		var cache_key := "%d:%d" % [body.get_instance_id(), owner_id]
		var xf := owner.global_transform
		var entry: Dictionary = _occ_cache.get(cache_key, {})
		if entry.is_empty() or entry["xf"] != xf or absf(float(entry["eye_y"]) - eye.y) > 0.05 or entry["shape"] != shape:
			var points := _shape_points(shape)
			var poly := PackedVector2Array()
			if points.size() >= 3 and Occ.spans_height(points, xf, eye.y):
				poly = Occ.footprint(points, xf)
			entry = {"xf": xf, "eye_y": eye.y, "shape": shape, "poly": poly}
			changed = true
		fresh[cache_key] = entry
		if (entry["poly"] as PackedVector2Array).size() >= 3:
			polys.append(entry["poly"])
	if fresh.size() != _occ_cache.size():
		changed = true
	else:
		for k in fresh.keys():
			if not _occ_cache.has(k):
				changed = true
				break
	_occ_cache = fresh
	if changed:
		_occ_polys = polys
		_occ_version += 1


## Rohy tvaru v jeho souřadnicích: Box a konvexní hranol (budovy města) přesně, ostatní z ladicího meshe tvaru.
func _shape_points(shape: Shape3D) -> PackedVector3Array:
	if shape is BoxShape3D:
		return Occ.box_corners((shape as BoxShape3D).size)
	if shape is ConvexPolygonShape3D:
		return (shape as ConvexPolygonShape3D).points
	var mesh := shape.get_debug_mesh()
	if mesh == null or mesh.get_surface_count() == 0:
		return PackedVector3Array()
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


## Je místo `world_pos` za překážkou z oka hráče (stejné hrany jako stín, pravidlo 39)?
func occluded(world_pos: Vector3) -> bool:
	return Occ.blocked(Vector2(world_pos.x, world_pos.z) - _occ_origin, _occ_edges)


## Vidí hráč toto místo (zorné pole + překážky)? Háček pro kryt místností v interiérech (pravidlo 41).
func sees_point(world_pos: Vector3) -> bool:
	if _player == null:
		return false
	var eye := _player.global_position + Vector3(0.0, View.EYE_HEIGHT, 0.0)
	var zone := View.view_zone(eye, _player.view_yaw, world_pos, view_params())
	return View.is_seen(View.view_reason(zone, View.needs_wall_ray(zone) and occluded(world_pos)))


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
	var overlay := get_tree().get_first_node_in_group("debug_overlay") as DebugOverlay
	return overlay != null and overlay.is_enabled()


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
