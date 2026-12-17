extends RefCounted
## Zakrytí výhledu hráče překážkami (docs/design/smysly.md, pravidla 37–41): čistá 2D geometrie v rovině země.
## Body jsou `Vector2(x, z)`. Směr `a` (rad) míří na `Vector2(-sin a, -cos a)` jako `view_yaw` a plocha
## ztmavení (`view_shade.gd`). Stín (poloměr výhledu ve směru) i zakrytí postavy (`blocked`) počítají ze
## stejných hran, takže říkají totéž (pravidlo 39). Bez scény, ať jde testovat.

## Směry těsně vedle rohu překážky (rad, ± od rohu): hrana stínu leží na rohu (pravidlo 38).
const CORNER_EPS: float = 0.0005


## Osm rohů boxu o velikosti `size` se středem v počátku (lokální souřadnice tvaru).
static func box_corners(size: Vector3) -> PackedVector3Array:
	var h := size * 0.5
	var out := PackedVector3Array()
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				out.append(Vector3(h.x * sx, h.y * sy, h.z * sz))
	return out


## Půdorys tvaru: konvexní obal průmětu bodů `points` (lokální) po transformaci `xf` do roviny země,
## bez zopakovaného prvního bodu.
static func footprint(points: PackedVector3Array, xf: Transform3D) -> PackedVector2Array:
	var flat := PackedVector2Array()
	flat.resize(points.size())
	for i in points.size():
		var p := xf * points[i]
		flat[i] = Vector2(p.x, p.z)
	var hull := Geometry2D.convex_hull(flat)
	if hull.size() > 1 and hull[0].is_equal_approx(hull[hull.size() - 1]):
		hull.resize(hull.size() - 1)
	return hull


## Sahá tvar (body `points` po `xf`) svisle přes výšku `eye_y`? Jen takový zakryje výhled.
static func spans_height(points: PackedVector3Array, xf: Transform3D, eye_y: float) -> bool:
	var lo := INF
	var hi := -INF
	for p in points:
		var y := (xf * p).y
		lo = minf(lo, y)
		hi = maxf(hi, y)
	return lo <= eye_y and eye_y <= hi


## Hrany půdorysů `polygons` (pole `PackedVector2Array`, konvexní) přivrácené k oku `origin` a bližší než
## `radius`, relativně k oku, po dvojicích [a0, b0, a1, b1, …]. Tvar, ve kterém oko stojí, se nepočítá.
## Pro paprsek z oka je nejbližší zásah konvexního tvaru vždy na přivrácené hraně, odvrácené jen zdržují.
static func front_edges(origin: Vector2, polygons: Array, radius: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for poly: PackedVector2Array in polygons:
		var n := poly.size()
		if n < 2 or Geometry2D.is_point_in_polygon(origin, poly):
			continue
		var area := 0.0
		for i in n:
			area += poly[i].cross(poly[(i + 1) % n])
		var side := signf(area)
		for i in n:
			var a := poly[i] - origin
			var b := poly[(i + 1) % n] - origin
			# Oko je na vnější straně hrany (vnitřek je u kladné plochy vlevo od hrany).
			if (b - a).cross(-a) * side >= 0.0:
				continue
			if Geometry2D.get_closest_point_to_segment(Vector2.ZERO, a, b).length() > radius:
				continue
			out.append(a)
			out.append(b)
	return out


## Směr (rad, 0 až 2π) bodu `v` od oka; 0 = -Z, roste k -X (jako `view_yaw`).
static func angle_of(v: Vector2) -> float:
	return wrapf(atan2(-v.x, -v.y), 0.0, TAU)


## Jednotkový vektor ve směru `angle`.
static func dir_of(angle: float) -> Vector2:
	return Vector2(-sin(angle), -cos(angle))


## Seřazené směry plochy ztmavení: `steps` rovnoměrných a ± `CORNER_EPS` u každého konce hrany (pravidlo 38).
static func sample_angles(steps: int, edges: PackedVector2Array) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for i in steps:
		out.append(TAU * float(i) / float(steps))
	var n := edges.size()
	for k in n:
		var p := edges[k]
		var a := angle_of(p)
		# Konec hrany, na který navazuje sousední hrana (front_edges je řadí po obvodu), je roh bez skoku:
		# stačí jeden směr přesně na něm. Volný konec (obrys tvaru) dostane dva směry těsně vedle.
		var other := k + 1 if k % 2 == 1 else k - 1
		var shared := other >= 0 and other < n and edges[other] == p
		if shared:
			if k % 2 == 1:
				out.append(a)
			continue
		out.append(wrapf(a - CORNER_EPS, 0.0, TAU))
		out.append(wrapf(a + CORNER_EPS, 0.0, TAU))
	out.sort()
	return out


## Vzdálenost od oka po hranu a–b (relativně k oku) podél jednotkového směru `dir`, INF bez zásahu.
static func ray_hit(dir: Vector2, a: Vector2, b: Vector2) -> float:
	var e := b - a
	var den := dir.cross(e)
	if absf(den) < 0.000001:
		return INF
	var t := a.cross(e) / den
	var s := a.cross(dir) / den
	if t < 0.0 or s < -0.00001 or s > 1.00001:
		return INF
	return t


## Poloměr výhledu v každém ze seřazených směrů `angles`: vzdálenost k nejbližší hraně `edges`, nejvýš `far`.
## Hrana se zkouší jen ve směrech, které úhlově pokrývá (binární hledání), takže práce roste s počtem
## směrů za hranami, ne se součinem směrů a hran.
static func profile(angles: PackedFloat64Array, edges: PackedVector2Array, far: float) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(angles.size())
	out.fill(far)
	if edges.is_empty():
		return out
	# Směry jednou předem (sin/cos), hrana pak jen čte.
	var dirs := PackedVector2Array()
	dirs.resize(angles.size())
	for i in angles.size():
		dirs[i] = Vector2(-sin(angles[i]), -cos(angles[i]))
	for k in range(0, edges.size() - 1, 2):
		var a := edges[k]
		var b := edges[k + 1]
		var aa := angle_of(a)
		var span := angle_difference(aa, angle_of(b))
		var start := aa if span >= 0.0 else aa + span
		start = wrapf(start, 0.0, TAU)
		var stop := start + absf(span)
		# Rozsahy indexů směrů pokrytých hranou; přes směr 0 (= 2π) se rozdělí na dva.
		var ranges: Array[Vector2i] = [Vector2i(angles.bsearch(start, true), angles.bsearch(minf(stop, TAU), false))]
		if stop > TAU:
			ranges.append(Vector2i(0, angles.bsearch(stop - TAU, false)))
		for r in ranges:
			for i in range(r.x, r.y):
				var t := ray_hit(dirs[i], a, b)
				if t < out[i]:
					out[i] = t
	return out


## Je bod `target` (relativně k oku) zakrytý některou hranou `edges` (relativně k oku)? Pravidlo 39.
static func blocked(target: Vector2, edges: PackedVector2Array) -> bool:
	for k in range(0, edges.size() - 1, 2):
		var a := edges[k]
		var b := edges[k + 1]
		# Konce hrany na různých stranách přímky oko–cíl a oko s cílem na různých stranách hrany.
		if target.cross(a) * target.cross(b) > 0.0:
			continue
		var e := b - a
		if e.cross(-a) * e.cross(target - a) < 0.0:
			return true
	return false
