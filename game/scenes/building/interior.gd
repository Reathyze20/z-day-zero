class_name Interior
extends Node3D
## Interiér jedné budovy (docs/design/interiery.md, 0.0.5a): z plánu (`building_plan.gd`) postaví patra
## (zdi s otvory, desky, rampy schodů, zábradlí, plnou hmotu, sklo oken), dveře (`Door`) se stavem ze seedu
## nebo z `BuildingDiff` a složenou navigaci (pravidlo 28): obdélník navigace na každou místnost a díl
## schodiště, pás ve vnitřních dveřích a odkaz ve vstupních dveřích (přepínají je dveře), šikmá rampa mezi
## patry. Vše greybox. Uzel leží v rámu plánu: lokální x = osa u, lokální z = osa v, y nahoru.
## Patro `f` je uzel `Floor<f>` ve výšce f × 3 m; jeho deska je podlaha patra, `Roof` je střecha.

const Plan := preload("res://scripts/building/building_plan.gd")
const Build := preload("res://scripts/building/building_build.gd")
const DoorLogic := preload("res://scripts/building/door_logic.gd")
const DoorScene := preload("res://scenes/building/door.tscn")
const View := preload("res://scripts/building/building_view.gd")
const PassageGraph := preload("res://scripts/zombie/passage_graph.gd")

const WORLD_LAYER: int = 1
const WALL_LAYER: int = 2
const ACOUSTIC_LAYER: int = 8
const EXTERIOR_LAYERS: int = WORLD_LAYER | WALL_LAYER | ACOUSTIC_LAYER
const INNER_LAYERS: int = WORLD_LAYER | WALL_LAYER
## Buňka navigace (stejná jako výchozí buňka mapy, jinak varování serveru).
const NAV_CELL: float = 0.25

const COLOR_EXTERIOR := Color(0.62, 0.60, 0.56)
const COLOR_INNER := Color(0.72, 0.70, 0.64)
const COLOR_SLAB := Color(0.50, 0.49, 0.47)
const COLOR_FLOOR := Color(0.44, 0.40, 0.35)
const COLOR_SOLID := Color(0.26, 0.27, 0.30)
const COLOR_ROOF := Color(0.46, 0.32, 0.28)
const COLOR_RAMP := Color(0.55, 0.50, 0.42)
const COLOR_RAIL := Color(0.35, 0.30, 0.25)
const COLOR_GLASS := Color(0.62, 0.76, 0.86, 0.3)

var plan: Dictionary = {}
var building_id: String = ""
var seed_value: int = 0
## Úložiště změn proti seedu (`building_diff.gd`), sdílené všemi interiéry; null = jen seed.
var diff: BuildingDiff = null
## Plné id dveří → `Door`.
var doors: Dictionary = {}
## Okna: id → WindowPane.
var windows: Dictionary = {}
## Průchody pro sluch zombie (zivy_svet, pravidlo 38), lokálně, předpočítané při stavbě.
var passages: Array[Dictionary] = []
var floor_nodes: Array[Node3D] = []
var roof: Node3D
## Barva fasády a střechy (ve městě barva budovy z dlaždice, pravidlo 43).
var exterior_color: Color = COLOR_EXTERIOR
var roof_color: Color = COLOR_ROOF
## Stavbu řídí správce po krocích (`build_step`, pravidlo 42); `_ready` pak nestaví.
var stepwise: bool = false
## Interiér je celý postavený (patra, střecha, navigace).
var built: bool = false
## Kroky stavby (`Build.build_steps`) a index dalšího.
var _steps: Array[Vector3i] = []
var _next_step: int = 0
## Průhled (pravidla 33–38): patro hráče, je hráč uvnitř, kryty místností, prořezané zdi.
var player_floor: int = 0
var player_inside: bool = false
var player_room: int = -1
## [patro][místnost] → MeshInstance3D krytu (vlastní materiál kvůli alfě).
var _covers: Array = []
## [patro] → {index zdi: Array[Node3D] kusů}.
var _wall_nodes: Array = []
var _cut: Dictionary = {}
var _event_floor: int = 0
var _views: Dictionary = {}
var _mats: Dictionary = {}


## Nastaví plán a semínko (před přidáním do stromu).
func setup(p_plan: Dictionary, p_seed: int, p_diff: BuildingDiff = null) -> void:
	plan = p_plan
	building_id = String(p_plan["id"])
	seed_value = p_seed
	diff = p_diff
	name = "Interior_%s" % building_id.validate_node_name()
	transform = frame_transform(p_plan["frame"])


func _ready() -> void:
	add_to_group("interior")
	set_meta("building_id", building_id)
	if not plan.is_empty() and floor_nodes.is_empty() and not stepwise:
		build()


## Transformace rámu plánu: lokální (x, y, z) = (podél u, výška, podél v).
static func frame_transform(frame: Dictionary) -> Transform3D:
	var u: Vector2 = frame["u"]
	var v: Vector2 = frame["v"]
	var o: Vector2 = frame["origin"]
	return Transform3D(Basis(Vector3(u.x, 0.0, u.y), Vector3.UP, Vector3(v.x, 0.0, v.y)), Vector3(o.x, 0.0, o.y))


func floors() -> int:
	return int(plan["floors"])


## Postaví celý interiér najednou.
func build() -> void:
	while not build_step():
		pass


## Jeden malý krok stavby (pravidlo 42, 0.0.12 pravidlo 4): uzel patra, jedna zeď, podlahy patra, jedny
## dveře, kryty nebo navigace patra (`Build.build_steps`), poslední krok střecha a průchody.
## Vrátí true, když je interiér hotový (kulisa hned).
func build_step() -> bool:
	if built:
		return true
	if bool(plan["prop"]):
		built = true
		return true
	if _steps.is_empty():
		_steps = Build.build_steps(plan)
	var s := _steps[_next_step]
	_next_step += 1
	match s.x:
		Build.Step.FLOOR:
			var node := Node3D.new()
			node.name = "Floor%d" % s.y
			node.position = Vector3(0.0, float(s.y) * Plan.FLOOR_H, 0.0)
			add_child(node)
			floor_nodes.append(node)
			_wall_nodes.append({})
		Build.Step.WALL:
			_build_wall(s.y, s.z, floor_nodes[s.y])
		Build.Step.PARTS:
			_build_floor_parts(s.y, floor_nodes[s.y])
		Build.Step.DOOR:
			_add_door(s.y, s.z, floor_nodes[s.y])
		Build.Step.COVERS:
			_add_covers(s.y, floor_nodes[s.y])
		Build.Step.NAV:
			_build_nav(s.y)
		Build.Step.FINISH:
			_build_roof()
			built = true
	return built


func _build_roof() -> void:
	passages = PassageGraph.plan_passages(plan)
	roof = Node3D.new()
	roof.name = "Roof"
	roof.position = Vector3(0.0, float(floors()) * Plan.FLOOR_H, 0.0)
	add_child(roof)
	for r in Build.slab_rects(plan, floors()):
		_box(roof, Vector3(r.get_center().x, -Build.SLAB_T * 0.5, r.get_center().y),
			Vector3(r.size.x, Build.SLAB_T, r.size.y), roof_color, EXTERIOR_LAYERS)


## Jedna zeď patra s otvory (vstupní dveře jen v přízemí, výš je v jejich místě zeď) a sklem oken.
func _build_wall(f: int, wi: int, node: Node3D) -> void:
	var wh := Build.wall_height()
	var plan_doors: Array = plan["doors"]
	var wall_nodes: Dictionary = _wall_nodes[f]
	var w: Dictionary = plan["walls"][wi]
	var kind := int(w["kind"])
	var openings: Array = []
	for o: Dictionary in w["openings"]:
		if int(o["door"]) >= 0 and f > 0 and bool(plan_doors[int(o["door"])]["entry"]):
			continue
		openings.append(o)
	var a: Vector2 = w["a"]
	var b: Vector2 = w["b"]
	var dir := (b - a).normalized()
	var layers := EXTERIOR_LAYERS if kind == Plan.WallKind.EXTERIOR else INNER_LAYERS
	var color := exterior_color if kind == Plan.WallKind.EXTERIOR else COLOR_INNER
	for p: Dictionary in Build.wall_pieces(a.distance_to(b), openings, wh):
		var s0 := float(p["from"])
		var s1 := float(p["to"])
		var c := a + dir * (s0 + s1) * 0.5
		var h := float(p["top"]) - float(p["bottom"])
		var size := Vector3(s1 - s0, h, Build.WALL_T) if absf(dir.x) > 0.5 else Vector3(Build.WALL_T, h, s1 - s0)
		var piece := _box(node, Vector3(c.x, (float(p["bottom"]) + float(p["top"])) * 0.5, c.y), size, color,
			layers)
		if not wall_nodes.has(wi):
			wall_nodes[wi] = []
		(wall_nodes[wi] as Array).append(piece)
	if kind == Plan.WallKind.EXTERIOR:
		for o: Dictionary in openings:
			if int(o["window"]) >= 0:
				_glass(node, f, a, dir, o)


## Podlaha patra (v přízemí jen vzhled, výš deska s dírou schodiště), plná hmota, rampa a zábradlí.
func _build_floor_parts(f: int, node: Node3D) -> void:
	if f == 0:
		for r: Dictionary in plan["rooms"]:
			var rr: Rect2 = r["rect"]
			_box(node, Vector3(rr.get_center().x, 0.01, rr.get_center().y), Vector3(rr.size.x, 0.02, rr.size.y),
				COLOR_FLOOR, 0)
	else:
		for r in Build.slab_rects(plan, f):
			_box(node, Vector3(r.get_center().x, -Build.SLAB_T * 0.5, r.get_center().y),
				Vector3(r.size.x, Build.SLAB_T, r.size.y), COLOR_SLAB, EXTERIOR_LAYERS)
	for s: Rect2 in plan["solid"]:
		_box(node, Vector3(s.get_center().x, Plan.FLOOR_H * 0.5, s.get_center().y),
			Vector3(s.size.x, Plan.FLOOR_H, s.size.y), COLOR_SOLID, EXTERIOR_LAYERS)
	var ramp := Build.ramp_box(plan, f)
	if not ramp.is_empty():
		var c: Vector3 = ramp["center"]
		_box(node, Vector3(c.x, c.y - float(f) * Plan.FLOOR_H, c.z), ramp["size"], COLOR_RAMP, WORLD_LAYER,
			ramp["basis"])
	for rail: Array in Build.rails(plan, f):
		var a: Vector2 = rail[0]
		var b: Vector2 = rail[1]
		var c := (a + b) * 0.5
		var size := Vector3(a.distance_to(b), Build.RAIL_H, Build.RAIL_T) if absf(b.x - a.x) > absf(b.y - a.y) \
			else Vector3(Build.RAIL_T, Build.RAIL_H, a.distance_to(b))
		_box(node, Vector3(c.x, Build.RAIL_H * 0.5, c.y), size, COLOR_RAIL, WORLD_LAYER)


## Kryty místností patra ve výšce stropu (pravidlo 37), zpočátku skryté.
func _add_covers(_f: int, node: Node3D) -> void:
	var row: Array = []
	for r: Dictionary in plan["rooms"]:
		var rr: Rect2 = r["rect"]
		var mesh := PlaneMesh.new()
		mesh.size = rr.size
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.16, 0.18, 0.22, 0.0)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(rr.get_center().x, Build.wall_height() - 0.05, rr.get_center().y)
		mi.visible = false
		node.add_child(mi)
		row.append(mi)
	_covers.append(row)


## Sklo okna: jen vrstva 1 (pravidlo 24), zrak a hluk projdou. Uzel `window_pane.gd` (bouchání, 26–27).
func _glass(node: Node3D, f: int, a: Vector2, dir: Vector2, o: Dictionary) -> void:
	var wi := int(o["window"])
	var s0 := float(o["from"])
	var s1 := float(o["to"])
	var c := a + dir * (s0 + s1) * 0.5
	var h := float(o["top"]) - float(o["bottom"])
	var n: Vector2 = plan["windows"][wi]["normal"]
	var z := Vector3(n.x, 0.0, n.y)
	var pane := WindowPane.new()
	pane.name = "Window%d" % wi
	pane.window_id = Plan.window_id(plan, f, wi)
	pane.sill_offset = -h * 0.5
	pane.width = s1 - s0
	pane.height = h
	pane.transform = Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z),
		Vector3(c.x, (float(o["bottom"]) + float(o["top"])) * 0.5, c.y))
	pane.collision_layer = WORLD_LAYER
	pane.collision_mask = 0
	var size := Vector3(s1 - s0, h, 0.04)
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(COLOR_GLASS)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pane.add_child(mi)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	pane.add_child(shape)
	node.add_child(pane)
	windows[pane.window_id] = pane
	_restore_barricade(pane.barricade, pane.window_id)
	if diff != null:
		pane.curtain.restore(diff.curtain(pane.window_id))
	pane.barricade_refresh()


func _add_door(f: int, di: int, node: Node3D) -> void:
	var d: Dictionary = plan["doors"][di]
	var did := Plan.door_id(plan, f, di)
	var a: Vector2 = d["a"]
	var b: Vector2 = d["b"]
	var n: Vector2 = d["normal"]
	var door := DoorScene.instantiate() as Door
	door.name = "Door%d" % di
	door.building_id = building_id
	door.door_id = did
	door.is_entry = bool(d["entry"])
	door.width = a.distance_to(b)
	door.height = Plan.DOOR_H
	var c := (a + b) * 0.5
	# Lokální +Z dveří = normála, +X = Y × Z (pravotočivě).
	var z := Vector3(n.x, 0.0, n.y)
	door.transform = Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), Vector3(c.x, 0.0, c.y))
	var st := initial_door(did, int(d["kind"]))
	door.state = int(st["state"])
	door.pried = bool(st["pried"])
	door.pry_progress = float(st["progress"])
	door.set_meta("floor", f)
	door.set_meta("door_index", di)
	if door.is_entry:
		var link := NavigationLink3D.new()
		link.name = "EntryLink%d" % di
		var pts := Build.entry_link(d)
		link.start_position = Vector3(pts[0].x, 0.0, pts[0].y)
		link.end_position = Vector3(pts[1].x, 0.0, pts[1].y)
		link.bidirectional = true
		node.add_child(link)
		door.nav_nodes.append(link)
		# Háček 0.0.9a: vstupní dveře jako značka spawnu.
		var marker := Marker3D.new()
		marker.name = "Spawn%d" % di
		marker.position = Vector3(pts[1].x, 0.0, pts[1].y)
		marker.set_meta("building_id", building_id)
		marker.set_meta("interior", true)
		marker.add_to_group("zombie_spawn")
		node.add_child(marker)
	else:
		var region := _nav_region(node, "DoorNav%d" % di, Build.quad(Build.door_strip(d), 0.0))
		door.nav_nodes.append(region)
	node.add_child(door)
	_restore_barricade(door.barricade, did)
	door.barricade_refresh()
	doors[did] = door
	door.tree_exiting.connect(func() -> void: doors.erase(did))


## Barikáda otvoru z rozdílu proti seedu (Domov, pravidlo 4); bez záznamu zůstane výchozí (bez prken).
func _restore_barricade(b: OpeningBarricade, opening_id: String) -> void:
	if b != null and diff != null and diff.has_opening(opening_id):
		var o: Dictionary = diff.opening(opening_id)
		b.restore(float(o["damage"]), int(o["boards"]), bool(o["glass"]))


## Počáteční stav dveří: rozdíl proti seedu, jinak seed (pravidla 15, 46).
func initial_door(did: String, kind: int) -> Dictionary:
	if diff != null and diff.has_door(did):
		return diff.door(did)
	return {"state": Plan.door_state(seed_value, building_id, did, kind, String(plan["type"])), "pried": false,
		"progress": 0.0}


## Navigace patra `f`: obdélník na místnost a díl schodiště, šikmá rampa k dalšímu patru (pravidlo 28).
## Každý díl je vlastní region; sousední regiony se spojí hranou (okraj spojení mapy).
func _build_nav(f: int) -> void:
	var node := floor_nodes[f]
	var rects := Build.nav_rects(plan, f)
	for i in rects.size():
		_nav_region(node, "Nav%d" % i, Build.quad(rects[i], 0.0))
	var ramp := Build.ramp_quad(plan, f)
	if ramp.size() == 4:
		var local := PackedVector3Array()
		for p in ramp:
			local.append(p - Vector3(0.0, float(f) * Plan.FLOOR_H, 0.0))
		_nav_region(node, "RampNav", local)


func _view_tune() -> Dictionary:
	var rules := get_tree().get_first_node_in_group("interiors_rules") as InteriorsRules
	if rules != null:
		return rules.view_tune()
	return InteriorsRules.default_view_tune()


## Průhled každý snímek (pravidla 33–38) pro místního hráče (první ve skupině `player`).
func _process(delta: float) -> void:
	if not built or floor_nodes.is_empty():
		return
	var player := Actors.first_player(get_tree())  # dočasně místní hráč (co-op), viz Actors.first_player
	if player == null:
		return
	var t := _view_tune()
	var l := to_local(player.global_position)
	var p2 := Vector2(l.x, l.z)
	var inside := View.is_inside(plan, p2) and l.y > -1.0 and l.y < float(floors()) * Plan.FLOOR_H
	player_floor = View.floor_index(l.y, player_floor, floors(), float(t["switch_height"])) if inside else 0
	var room := View.room_at(plan, p2) if inside else -1
	if room != player_room or inside != player_inside or player_floor != _event_floor:
		_event_floor = player_floor
		player_room = room
		player_inside = inside
		Events.player_room_changed.emit(player, building_id, player_floor if inside else -1,
			Plan.room_id(plan, player_floor, room) if room >= 0 else "")
	var parts := View.visible_parts(floors(), player_floor, inside)
	for f in floors():
		floor_nodes[f].visible = parts[f]
	roof.visible = parts[floors()]
	_update_covers(t, delta)
	_update_cut(player)


func _update_covers(t: Dictionary, delta: float) -> void:
	var open := {}
	if player_inside:
		for di in Plan.doors_on_floor(plan, player_floor):
			var d := doors.get(Plan.door_id(plan, player_floor, di)) as Door
			if d != null and not d.is_closed():
				open[di] = true
	_views = View.visible_rooms(plan, player_room, open, bool(t["peek"]))
	var fade := float(t["fade"])
	var color: Color = t["cover_color"]
	for f in _covers.size():
		var row: Array = _covers[f]
		for i in row.size():
			var mi: MeshInstance3D = row[i]
			var target := 0.0
			if player_inside and f == player_floor:
				target = View.cover_alpha(int(_views[i]), float(t["cover_alpha"]), float(t["peek_alpha"]))
			var mat := mi.material_override as StandardMaterial3D
			var a := mat.albedo_color.a
			a = target if fade <= 0.0 else move_toward(a, target, delta / fade)
			mat.albedo_color = Color(color, a)
			mi.visible = a > 0.001


## Pravidlo 36: zdi patra hráče mezi kamerou a hráčem zmizí (řez (a): okamžitě, bez ditheru).
func _update_cut(player: Node3D) -> void:
	var want := {}
	var cam := get_viewport().get_camera_3d()
	if player_inside and cam != null and player_floor < _wall_nodes.size():
		var c := to_local(cam.global_position)
		var p := to_local(player.global_position)
		for wi in View.walls_between(plan, Vector2(c.x, c.z), Vector2(p.x, p.z)):
			want[wi] = true
	for wi: int in _cut.keys():
		if not want.has(wi) or int(_cut[wi]) != player_floor:
			_set_wall_visible(int(_cut[wi]), wi, true)
			_cut.erase(wi)
	for wi: int in want:
		if not _cut.has(wi):
			_set_wall_visible(player_floor, wi, false)
			_cut[wi] = player_floor


func _set_wall_visible(f: int, wi: int, on: bool) -> void:
	var nodes: Dictionary = _wall_nodes[f]
	for piece: Node3D in nodes.get(wi, []):
		var mi := piece.get_child(0) as MeshInstance3D
		if mi != null:
			mi.visible = on


## Je průchod `id` zavřený nebo zatlučený (dveře, okno se sklem nebo prkny)? Schodiště nikdy.
func passage_closed(id: String) -> bool:
	var d: Door = doors.get(id)
	if d != null:
		return d.blocks()
	var w: WindowPane = windows.get(id)
	return w != null and w.blocks()


## Zakrývá střecha nebo kryt místnosti bod `world_pos` (pro obrys, pravidlo 39)?
func covers(world_pos: Vector3) -> bool:
	if not built or floor_nodes.is_empty():
		return false
	var l := to_local(world_pos)
	if not View.is_inside(plan, Vector2(l.x, l.z)) or l.y < -1.0 or l.y > float(floors()) * Plan.FLOOR_H:
		return false
	if not player_inside:
		return true
	var f := clampi(int(floor((l.y + 0.5) / Plan.FLOOR_H)), 0, floors() - 1)
	if f != player_floor:
		return true
	var r := View.room_at(plan, Vector2(l.x, l.z))
	return r < 0 or int(_views.get(r, View.View.HIDDEN)) != View.View.FULL


func _nav_region(parent: Node3D, node_name: String, verts: PackedVector3Array) -> NavigationRegion3D:
	var nm := NavigationMesh.new()
	nm.cell_size = NAV_CELL
	nm.cell_height = NAV_CELL
	nm.agent_radius = Build.AGENT_R
	nm.vertices = verts
	nm.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	var region := NavigationRegion3D.new()
	region.name = node_name
	region.navigation_mesh = nm
	parent.add_child(region)
	return region


func _box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, layers: int,
		basis: Basis = Basis.IDENTITY) -> Node3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(color)
	if layers == 0:
		mi.transform = Transform3D(basis, pos)
		parent.add_child(mi)
		return mi
	var body := StaticBody3D.new()
	body.transform = Transform3D(basis, pos)
	body.collision_layer = layers
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(mi)
	body.add_child(shape)
	parent.add_child(body)
	return body


func _mat(color: Color) -> StandardMaterial3D:
	if _mats.has(color):
		return _mats[color]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mats[color] = mat
	return mat
