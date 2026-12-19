extends RefCounted
## Sloučená greybox síť města (0.0.4b, pravidlo 14): extruze půdorysů, ploché pásy a kvádry
## do jednoho seznamu trojúhelníků s barvou ve vrcholech (vertex color místo materiálů).
## Jedna dávka = jedna dlaždice 100 × 100 m = jeden draw call. Stejné trojúhelníky slouží
## jako kolize (`ConcavePolygonShape3D`) i zdroj navmesh (`NavigationMeshSourceGeometryData3D`).
## Souřadnice: Vector2(x, y) půdorysu = Godot (x, z).

var verts := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
## Značka trojúhelníků v UV2.x (Pilot ve městě, pravidlo 5): id budovy + 1, 0 = nic. Shader dlaždice podle ní
## schová budovu, které vznikl interiér.
var uv2 := PackedVector2Array()
var tag: float = 0.0


func is_empty() -> bool:
	return verts.is_empty()


func triangle_count() -> int:
	return verts.size() / 3


## Trojúhelník s normálou `n`; pořadí vrcholů se otočí tak, aby byl přední stranou k `n`
## (Godot bere jako přední stranu trojúhelník s vrcholy po směru hodinových ručiček).
func add_tri(a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	verts.append_array([a, b, c])
	normals.append_array([n, n, n])
	colors.append_array([col, col, col])
	var t := Vector2(tag, 0.0)
	uv2.append_array([t, t, t])


## Obdélník a-b-c-d (po obvodu) s normálou `n`.
func add_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	add_tri(a, b, c, n, col)
	add_tri(a, c, d, n, col)


## Hranol z půdorysu `ring` (bez opakovaného posledního bodu) od `y0` do `y1`: stěny a plochá
## střecha. Vrátí false, když se střecha nedá triangulovat (stěny se přidají i tak).
func add_prism(ring: PackedVector2Array, y0: float, y1: float, wall_col: Color, roof_col: Color) -> bool:
	var n := ring.size()
	if n < 3:
		return false
	var ccw := signed_area(ring) > 0.0
	for i in n:
		var p := ring[i]
		var q := ring[(i + 1) % n]
		var edge := q - p
		if edge.length_squared() < 1e-6:
			continue
		# Vnější normála: pro kladnou plochu (x doprava, y dolů = jih) leží vpravo od hrany.
		var out2 := Vector2(edge.y, -edge.x).normalized()
		if not ccw:
			out2 = -out2
		var nrm := Vector3(out2.x, 0.0, out2.y)
		add_quad(Vector3(p.x, y0, p.y), Vector3(q.x, y0, q.y), Vector3(q.x, y1, q.y), Vector3(p.x, y1, p.y), nrm, wall_col)
	return add_flat(ring, y1, roof_col)


## Vodorovný mnohoúhelník ve výšce `y` s normálou nahoru (střecha, chodník, plocha).
func add_flat(ring: PackedVector2Array, y: float, col: Color) -> bool:
	var idx := Geometry2D.triangulate_polygon(ring)
	if idx.is_empty():
		return false
	for t in range(0, idx.size(), 3):
		var a := ring[idx[t]]
		var b := ring[idx[t + 1]]
		var c := ring[idx[t + 2]]
		add_tri(Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(c.x, y, c.y), Vector3.UP, col)
	return true


## Kvádr se středem podstavy `base` (y = spodek), rozměry `size` a otočením `yaw` kolem osy y
## (rad, 0 = délka `size.x` podél osy x).
func add_box(base: Vector3, size: Vector3, yaw: float, col: Color) -> void:
	var ring := box_ring(Vector2(base.x, base.z), Vector2(size.x, size.z), yaw)
	add_prism(ring, base.y, base.y + size.y, col, col)


## Obdélník (střed, rozměr, otočení) jako mnohoúhelník půdorysu.
static func box_ring(center: Vector2, size: Vector2, yaw: float) -> PackedVector2Array:
	var ax := Vector2(cos(yaw), sin(yaw)) * size.x * 0.5
	var ay := Vector2(-sin(yaw), cos(yaw)) * size.y * 0.5
	return PackedVector2Array([center - ax - ay, center + ax - ay, center + ax + ay, center - ax + ay])


## Pás šířky `width` podél lomené čáry `pts` ve výšce `y` (ulice, chodník). Spoje úseků se
## překrývají (greybox, z shora to nevadí).
func add_strip(pts: PackedVector2Array, width: float, y: float, col: Color) -> void:
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var d := b - a
		if d.length_squared() < 1e-6:
			continue
		var side := Vector2(-d.y, d.x).normalized() * width * 0.5
		# Konce úseku protáhnout o půl šířky, ať v zatáčce nezůstane díra.
		var ext := d.normalized() * width * 0.5
		var a2 := a - ext if i > 0 else a
		var b2 := b + ext if i < pts.size() - 2 else b
		add_quad(Vector3(a2.x - side.x, y, a2.y - side.y), Vector3(b2.x - side.x, y, b2.y - side.y),
			Vector3(b2.x + side.x, y, b2.y + side.y), Vector3(a2.x + side.x, y, a2.y + side.y), Vector3.UP, col)


## Dvojnásobek znaménkové plochy / 2 (kladná = po směru x→y, tj. v Godotu x→z).
static func signed_area(ring: PackedVector2Array) -> float:
	var s := 0.0
	for i in ring.size():
		var p := ring[i]
		var q := ring[(i + 1) % ring.size()]
		s += p.x * q.y - q.x * p.y
	return s * 0.5


func to_mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	var mesh := ArrayMesh.new()
	if not verts.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Připojí trojúhelníky jiné sítě (pole vrcholů, normál, barev a značek UV2).
func append_arrays(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, u: PackedVector2Array) -> void:
	verts.append_array(v)
	normals.append_array(n)
	colors.append_array(c)
	uv2.append_array(u)


## Materiál pro všechny dávky: barva z vrcholů, matný.
static func vertex_color_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	return mat
