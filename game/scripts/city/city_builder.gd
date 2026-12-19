extends RefCounted
## Stavba výřezu města z plánu (`CityPlan.make`, 0.0.4b, docs/design/mesto.md, pravidla 13–30).
## Greybox: budovy a nepřelezitelné kvádry ve sloučené síti na dlaždici 100 × 100 m (jeden draw call
## a jedna `ConcavePolygonShape3D` ve vrstvě světa; vrstvu zdí, kterou čte zrak a stín Smyslů, nese
## na dlaždici `ViewBody_*` s konvexními hranoly půdorysů, smysly.md §13), přelezitelné ploty a branky jako uzly
## `Vaultable` (jen vrstva světa, do navmeshe se nepečou), okolní město jako MultiMesh bez kolize,
## neviditelná kolize po obvodu výřezu, navmesh jen výřezu a POI ve skupině `wander_poi`.

const CityMetrics := preload("res://scripts/city/city_metrics.gd")
const CityMesh := preload("res://scripts/city/city_mesh.gd")
const CityPlan := preload("res://scripts/city/city_plan.gd")
const VaultableScript := preload("res://scenes/level/vaultable.gd")

const TILE_SHADER := preload("res://scripts/city/city_tile.gdshader")

const TILE: float = 100.0
## Nejvíc současně skrytých budov (velikost pole v shaderu; `tune_interior_max` + domov).
const MAX_HIDDEN: int = 32
const COLOR_GROUND := Color(0.36, 0.42, 0.30)
const COLOR_ROAD := Color(0.30, 0.30, 0.32)
const COLOR_FOOTWAY := Color(0.52, 0.50, 0.47)
const COLOR_DOOR := Color(0.16, 0.13, 0.11)
const COLOR_RING := Color(0.55, 0.55, 0.56)
const AREA_COLORS: Dictionary = {
	"parking": Color(0.38, 0.38, 0.40), "square": Color(0.58, 0.55, 0.50),
	"grass": Color(0.33, 0.45, 0.28), "park": Color(0.30, 0.43, 0.26),
}
## Výšky ploch nad zemí (bez z-fightingu): plochy < vozovka < chodník (pravidlo 17).
const AREA_Y: float = 0.005
## Dveře: odsazení od stěny, ať nesplývají (m).
const DOOR_OFFSET: float = 0.03
## Neviditelná zeď po obvodu: výška a tloušťka (m).
const BORDER_HEIGHT: float = 4.0
const BORDER_THICKNESS: float = 1.0
const NAV_AGENT_HEIGHT: float = 1.75
const NAV_CELL_HEIGHT: float = 0.25


## Postaví plán pod `parent`. Vrátí {region: NavigationRegion3D, tiles, triangles, bake_ms, material,
## buildings}. `buildings` = id budovy → {shapes: [CollisionShape3D] ve vrstvě světa i zdí, tile: MeshInstance3D}
## (Pilot ve městě, pravidlo 5: interiér budovu skryje přes `set_hidden_ids` a vypne přes `set_building_solid`).
static func build(parent: Node3D, plan: Dictionary) -> Dictionary:
	var slice: Rect2 = plan["slice"]
	var mat := tile_material()
	var nav_src := NavigationMeshSourceGeometryData3D.new()
	_build_ground(parent, plan, mat)
	var solid := {}
	var deco := {}
	## dlaždice → id budovy (−1 = překážky) → trojúhelníky kolize.
	var faces := {}
	## dlaždice → [[ring, výška, id budovy (−1 = překážka)], …] pro konvexní hranoly ve vrstvě zdí.
	var views := {}
	for b: Dictionary in plan["buildings"]:
		var ring: PackedVector2Array = b["ring"]
		var key := _tile(_ring_center(ring))
		var col: Color = b["color"]
		var id := int(b["id"])
		var part := CityMesh.new()
		part.tag = float(id + 1)
		part.add_prism(ring, 0.0, float(b["height"]), col, col.darkened(0.15))
		(solid.get_or_add(key, CityMesh.new()) as CityMesh).append_arrays(part.verts, part.normals, part.colors, part.uv2)
		(faces.get_or_add(key, {}) as Dictionary)[id] = part.verts
		(views.get_or_add(key, []) as Array).append([ring, float(b["height"]), id])
		var dm := deco.get_or_add(key, CityMesh.new()) as CityMesh
		dm.tag = float(id + 1)
		for door: Array in b["doors"]:
			_add_door(dm, door[0], door[1])
		dm.tag = 0.0
	for box: Dictionary in plan["boxes"]:
		var ring := CityPlan.box_ring(box)
		var key := _tile(box["pos"])
		if box["vaultable"]:
			(deco.get_or_add(key, CityMesh.new()) as CityMesh).add_prism(ring, 0.0, float(box["height"]), box["color"], box["color"])
			_add_vaultable(parent, box)
		else:
			var part := CityMesh.new()
			part.add_prism(ring, 0.0, float(box["height"]), box["color"], box["color"])
			(solid.get_or_add(key, CityMesh.new()) as CityMesh).append_arrays(part.verts, part.normals, part.colors, part.uv2)
			var tf := faces.get_or_add(key, {}) as Dictionary
			tf[-1] = (tf.get(-1, PackedVector3Array()) as PackedVector3Array) + part.verts
			if box["blocks_view"]:
				(views.get_or_add(key, []) as Array).append([ring, float(box["height"]), -1])
	var tris := 0
	var buildings := {}
	var keys := solid.keys() + deco.keys().filter(func(k: Vector2i) -> bool: return not solid.has(k))
	keys.sort()
	for key: Vector2i in keys:
		var visual := CityMesh.new()
		for part: CityMesh in [solid.get(key), deco.get(key)]:
			if part != null:
				visual.append_arrays(part.verts, part.normals, part.colors, part.uv2)
		var mi := MeshInstance3D.new()
		mi.name = "Tile_%d_%d" % [key.x, key.y]
		mi.mesh = visual.to_mesh()
		mi.material_override = mat
		parent.add_child(mi)
		tris += visual.triangle_count()
		if solid.has(key):
			var body := StaticBody3D.new()
			body.name = "TileBody_%d_%d" % [key.x, key.y]
			body.collision_layer = CityMetrics.WORLD_LAYER
			var tile_faces: Dictionary = faces[key]
			for id: int in tile_faces:
				var shape := CollisionShape3D.new()
				var concave := ConcavePolygonShape3D.new()
				concave.set_faces(tile_faces[id])
				shape.shape = concave
				body.add_child(shape)
				if id >= 0:
					_building_entry(buildings, id, mi)["shapes"].append(shape)
			parent.add_child(body)
			nav_src.add_faces((solid[key] as CityMesh).verts, Transform3D.IDENTITY)
		if views.has(key):
			var view_shapes := _build_view_body(parent, key, views[key])
			for id: int in view_shapes:
				_building_entry(buildings, id, mi)["shapes"].append_array(view_shapes[id])
	_build_ring(parent, plan)
	_build_border(parent, slice)
	var t0 := Time.get_ticks_msec()
	var region := _bake(parent, slice, nav_src)
	var bake_ms := Time.get_ticks_msec() - t0
	_add_pois(parent, plan)
	return {"region": region, "tiles": keys.size(), "triangles": tris, "bake_ms": bake_ms, "material": mat,
		"buildings": buildings}


static func _building_entry(buildings: Dictionary, id: int, tile: MeshInstance3D) -> Dictionary:
	return buildings.get_or_add(id, {"shapes": [], "tile": tile}) as Dictionary


## Materiál dlaždic: barva z vrcholů, matný, se skrýváním budov podle id v UV2 (`city_tile.gdshader`).
static func tile_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = TILE_SHADER
	return mat


## Skryje v dlaždicích budovy s id `ids` (ostatní ukáže). Nejvýš `MAX_HIDDEN`.
static func set_hidden_ids(mat: ShaderMaterial, ids: Array) -> void:
	var arr := PackedFloat32Array()
	arr.resize(MAX_HIDDEN)
	var n := mini(ids.size(), MAX_HIDDEN)
	for i in n:
		arr[i] = float(int(ids[i]) + 1)
	mat.set_shader_parameter("hidden_ids", arr)
	mat.set_shader_parameter("hidden_count", n)


## Zapne (`on`) nebo vypne kolizi budovy v dlaždici (vrstva světa i zdí).
static func set_building_solid(entry: Dictionary, on: bool) -> void:
	for cs: CollisionShape3D in entry["shapes"]:
		cs.disabled = not on


## Konvexní kusy půdorysu `ring` (stín a zrak počítají jen s konvexními půdorysy, `view_occlusion.gd`).
## Konvexní půdorys zůstane celý; když rozklad selže, padne na trojúhelníky, nakonec na konvexní obal.
static func view_parts(ring: PackedVector2Array) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if ring.size() < 3:
		return out
	var hull := Geometry2D.convex_hull(ring)
	if hull.size() - 1 == ring.size():
		out.append(ring)
		return out
	var parts := Geometry2D.decompose_polygon_in_convex(ring)
	if not parts.is_empty():
		for part: PackedVector2Array in parts:
			if part.size() >= 3:
				out.append(part)
		return out
	var tri := Geometry2D.triangulate_polygon(ring)
	if not tri.is_empty():
		for t in range(0, tri.size(), 3):
			out.append(PackedVector2Array([ring[tri[t]], ring[tri[t + 1]], ring[tri[t + 2]]]))
		return out
	hull.resize(hull.size() - 1)
	out.append(hull)
	return out


## Vrstva zdí dlaždice (jen zrak a stín Smyslů, ne pohyb): konvexní hranol na každý kus půdorysu budovy
## a překážky, která blokuje výhled. Sloučená `ConcavePolygonShape3D` by měla půdorys celé dlaždice.
static func _build_view_body(parent: Node3D, key: Vector2i, items: Array) -> Dictionary:
	var by_id := {}
	var body := StaticBody3D.new()
	body.name = "ViewBody_%d_%d" % [key.x, key.y]
	body.collision_layer = CityMetrics.WALL_LAYER
	body.collision_mask = 0
	for item: Array in items:
		var h := float(item[1])
		for part: PackedVector2Array in view_parts(item[0]):
			var pts := PackedVector3Array()
			for p in part:
				pts.append(Vector3(p.x, 0.0, p.y))
				pts.append(Vector3(p.x, h, p.y))
			var convex := ConvexPolygonShape3D.new()
			convex.points = pts
			var shape := CollisionShape3D.new()
			shape.shape = convex
			body.add_child(shape)
			if int(item[2]) >= 0:
				(by_id.get_or_add(int(item[2]), []) as Array).append(shape)
	parent.add_child(body)
	return by_id


static func _tile(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / TILE), floori(p.y / TILE))


static func _ring_center(ring: PackedVector2Array) -> Vector2:
	var s := Vector2.ZERO
	for p in ring:
		s += p
	return s / maxf(ring.size(), 1)


## Země, ulice a plochy (jen vzhled, pravidlo 17) a kolize země pod výřezem.
static func _build_ground(parent: Node3D, plan: Dictionary, mat: Material) -> void:
	var slice: Rect2 = plan["slice"]
	var outer := slice.grow(CityMetrics.RING)
	var m := CityMesh.new()
	m.add_flat(_rect_ring(outer), 0.0, COLOR_GROUND)
	for a: Dictionary in plan["areas"]:
		m.add_flat(a["ring"], AREA_Y, AREA_COLORS.get(a["kind"], COLOR_GROUND))
	for s: Dictionary in plan["streets"]:
		var footway: bool = s["cls"] == "footway"
		m.add_strip(s["pts"], s["w"], CityMetrics.SIDEWALK_RAISE if footway else CityMetrics.ROAD_HEIGHT,
			COLOR_FOOTWAY if footway else COLOR_ROAD)
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	mi.mesh = m.to_mesh()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var body := StaticBody3D.new()
	body.name = "GroundBody"
	body.collision_layer = CityMetrics.WORLD_LAYER
	var grown := slice.grow(BORDER_THICKNESS * 2.0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(grown.size.x, 1.0, grown.size.y)
	shape.shape = box
	shape.position = Vector3(grown.get_center().x, -0.5, grown.get_center().y)
	body.add_child(shape)
	parent.add_child(body)


static func _rect_ring(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


## Dveře (pravidlo 16): tmavý obdélník `DOOR_W × DOOR_H` na stěně; `normal` míří ven z budovy.
static func _add_door(m: CityMesh, pos: Vector2, normal: Vector2) -> void:
	var p := pos + normal * DOOR_OFFSET
	var along := Vector2(-normal.y, normal.x) * CityMetrics.DOOR_W * 0.5
	var a := p - along
	var b := p + along
	var n := Vector3(normal.x, 0.0, normal.y)
	m.add_quad(Vector3(a.x, 0.0, a.y), Vector3(b.x, 0.0, b.y), Vector3(b.x, CityMetrics.DOOR_H, b.y),
		Vector3(a.x, CityMetrics.DOOR_H, a.y), n, COLOR_DOOR)


## Přelezitelný plot nebo branka: natočený `Vaultable` jen s kolizí (vzhled je v síti dlaždice).
static func _add_vaultable(parent: Node3D, box: Dictionary) -> void:
	var size := Vector3(float(box["length"]), float(box["height"]), float(box["thickness"]))
	var body: StaticBody3D = VaultableScript.new()
	body.set("size", size)
	body.name = "Vault_%d" % parent.get_child_count()
	body.collision_layer = CityMetrics.WORLD_LAYER
	var pos: Vector2 = box["pos"]
	body.position = Vector3(pos.x, size.y * 0.5, pos.y)
	body.rotation.y = float(box["yaw"])
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	shape.shape = bs
	body.add_child(shape)
	parent.add_child(body)


## Okolní město za hranicí (pravidlo 27): kvádry v jednom MultiMesh, bez kolize a navmeshe.
static func _build_ring(parent: Node3D, plan: Dictionary) -> void:
	var items: Array = plan["ring_buildings"]
	if items.is_empty():
		return
	var cube := BoxMesh.new()
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = COLOR_RING
	rmat.roughness = 1.0
	cube.material = rmat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cube
	mm.instance_count = items.size()
	for i in items.size():
		var r: Dictionary = items[i]
		var size: Vector2 = r["size"]
		var h := float(r["height"])
		var basis := Basis(Vector3.UP, float(r["yaw"])) * Basis.from_scale(Vector3(size.x, h, size.y))
		var pos: Vector2 = r["pos"]
		mm.set_instance_transform(i, Transform3D(basis, Vector3(pos.x, h * 0.5, pos.y)))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "RingCity"
	mmi.multimesh = mm
	parent.add_child(mmi)


## Neviditelná zeď po obvodu výřezu (pravidlo 26), jen vrstva světa: zastaví hráče i zombie, výhled ne.
static func _build_border(parent: Node3D, slice: Rect2) -> void:
	var body := StaticBody3D.new()
	body.name = "Border"
	body.collision_layer = CityMetrics.WORLD_LAYER
	var t := BORDER_THICKNESS
	var c := slice.get_center()
	var w := slice.size.x + 2.0 * t
	var d := slice.size.y + 2.0 * t
	var walls := [
		[Vector3(c.x, 0, slice.position.y - t * 0.5), Vector3(w, BORDER_HEIGHT, t)],
		[Vector3(c.x, 0, slice.end.y + t * 0.5), Vector3(w, BORDER_HEIGHT, t)],
		[Vector3(slice.position.x - t * 0.5, 0, c.y), Vector3(t, BORDER_HEIGHT, d)],
		[Vector3(slice.end.x + t * 0.5, 0, c.y), Vector3(t, BORDER_HEIGHT, d)],
	]
	for wall: Array in walls:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = wall[1]
		shape.shape = box
		shape.position = (wall[0] as Vector3) + Vector3(0.0, BORDER_HEIGHT * 0.5, 0.0)
		body.add_child(shape)
	parent.add_child(body)


## Navmesh jen výřezu (pravidla 21, 22): podlaha výřezu + budovy a nepřelezitelné kvádry.
static func _bake(parent: Node3D, slice: Rect2, src: NavigationMeshSourceGeometryData3D) -> NavigationRegion3D:
	var floor_mesh := CityMesh.new()
	floor_mesh.add_flat(_rect_ring(slice), 0.0, Color.WHITE)
	src.add_faces(floor_mesh.verts, Transform3D.IDENTITY)
	var nav := NavigationMesh.new()
	nav.cell_size = CityMetrics.NAV_CELL
	nav.cell_height = NAV_CELL_HEIGHT
	nav.agent_radius = CityMetrics.NAV_AGENT_RADIUS
	nav.agent_height = NAV_AGENT_HEIGHT
	NavigationServer3D.bake_from_source_geometry_data(nav, src)
	var region := NavigationRegion3D.new()
	region.name = "NavigationRegion"
	region.navigation_mesh = nav
	parent.add_child(region)
	return region


## POI (pravidlo 30): `Marker3D` ve skupině `wander_poi` s meta `poi_type` a `zone_id`.
static func _add_pois(parent: Node3D, plan: Dictionary) -> void:
	var pois: Array = plan["pois"]
	for i in pois.size():
		var poi: Dictionary = pois[i]
		var marker := Marker3D.new()
		marker.name = "Poi%d" % i
		var p: Vector2 = poi["pos"]
		marker.position = Vector3(p.x, 0.0, p.y)
		marker.set_meta("poi_type", String(poi["type"]))
		marker.set_meta("zone_id", StringName(poi["zone_id"]))
		marker.add_to_group("wander_poi")
		parent.add_child(marker)
