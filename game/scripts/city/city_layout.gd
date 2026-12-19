extends RefCounted
## Rozvržení města (0.0.4b, docs/design/mesto.md, pravidla 18–23): třídy bariér, rozmístění aut
## a uzavření skulin užších než `PASS_1`. Čistá logika ve 2D (x východ, y jih), staví z ní `CityBuilder`.

const CityMetrics := preload("res://scripts/city/city_metrics.gd")

## Greybox barvy tříd. Každá třída má vlastní (pravidlo 19); přelezitelné hnědé jako kryt v aréně.
const COLOR_FENCE := Color(0.48, 0.38, 0.26)
const COLOR_GATE := Color(0.36, 0.27, 0.17)
const COLOR_HEDGE := Color(0.26, 0.40, 0.20)
const COLOR_WALL := Color(0.62, 0.58, 0.52)
const COLOR_BARRICADE := Color(0.85, 0.45, 0.12)
const COLOR_CAR := Color(0.40, 0.46, 0.55)


## Třída bariéry podle typu z OSM (pravidlo 18), ne podle tagu výšky. Neznámý typ = zeď.
static func barrier_class(kind: String) -> Dictionary:
	match kind:
		"fence":
			return _class(&"fence", CityMetrics.FENCE_HEIGHT, CityMetrics.FENCE_THICKNESS, COLOR_FENCE)
		"gate":
			return _class(&"gate", CityMetrics.GATE_HEIGHT, CityMetrics.GATE_THICKNESS, COLOR_GATE)
		"hedge":
			return _class(&"hedge", CityMetrics.HEDGE_HEIGHT, CityMetrics.HEDGE_THICKNESS, COLOR_HEDGE)
		"barricade":
			return _class(&"barricade", CityMetrics.BARRICADE_HEIGHT, CityMetrics.BARRICADE_THICKNESS, COLOR_BARRICADE)
	return _class(&"wall", CityMetrics.WALL_HEIGHT, CityMetrics.WALL_THICKNESS, COLOR_WALL)


static func _class(kind: StringName, height: float, thickness: float, color: Color) -> Dictionary:
	var vaultable := kind == &"fence" or kind == &"gate"
	return {
		"kind": kind, "height": height, "thickness": thickness, "color": color,
		"vaultable": vaultable, "blocks_view": height > CityMetrics.VIEW_BLOCK_HEIGHT,
	}


## Okraj úseku ulice bez aut (křižovatky, vjezdy).
const CAR_END_MARGIN: float = 5.0
## Odstup auta od kraje vozovky.
const CAR_CURB: float = 0.2


## Auta podélně u kraje vozovky (pravidlo 20) podél lomené čáry ulice. Obě strany jen tam, kde
## mezi řadami zbude `PASS_2`, jinak jedna (jižní / pravá) nebo žádná. Mezery mezi auty v řadě
## `gap_min`–`gap_max`; prázdné místo (hustota < 1) je vždy delší. Vrací [{pos, yaw, dir}], `yaw`
## je otočení kolem Godot osy Y (délka auta podél lokální X).
static func street_cars(pts: PackedVector2Array, width: float, density: float, gap_min: float,
		gap_max: float, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var cw := CityMetrics.CAR_WIDTH
	var sides: Array[float] = []
	if width >= 2.0 * cw + CityMetrics.PASS_2 - 0.001:
		sides = [-1.0, 1.0]
	elif width >= cw + CityMetrics.PASS_2 - 0.001:
		sides = [1.0]
	if sides.is_empty() or density <= 0.0:
		return out
	var offset := width * 0.5 - cw * 0.5 - CAR_CURB
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var length := a.distance_to(b)
		if length < 2.0 * CAR_END_MARGIN + CityMetrics.CAR_LENGTH:
			continue
		var d := (b - a) / length
		var nrm := Vector2(-d.y, d.x)
		for side in sides:
			var s := CAR_END_MARGIN
			while s + CityMetrics.CAR_LENGTH <= length - CAR_END_MARGIN:
				var place := rng.randf() < density
				var gap := rng.randf_range(gap_min, gap_max)
				if place:
					var mid := a + d * (s + CityMetrics.CAR_LENGTH * 0.5) + nrm * offset * side
					out.append({"pos": mid, "yaw": atan2(-d.y, d.x), "dir": d})
				s += CityMetrics.CAR_LENGTH + gap
	return out


## Ulička mezi dvojřadami aut na parkovišti a odstup od okraje plochy.
const PARKING_AISLE: float = 6.0
const PARKING_MARGIN: float = 0.3


## Auta v dvojřadách na parkovišti (pravidlo 20), řady podél nejdelší hrany plochy, auta kolmo
## k řadě, mezi sousedy `gap_min`–`gap_max`. Bere se jen auto celé uvnitř plochy.
static func parking_cars(ring: PackedVector2Array, density: float, gap_min: float, gap_max: float,
		rng: RandomNumberGenerator) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if ring.size() < 3 or density <= 0.0:
		return out
	var best := 0
	for i in ring.size():
		if ring[i].distance_squared_to(ring[(i + 1) % ring.size()]) > ring[best].distance_squared_to(ring[(best + 1) % ring.size()]):
			best = i
	var u := (ring[(best + 1) % ring.size()] - ring[best]).normalized()
	var v := Vector2(-u.y, u.x)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in ring:
		var l := Vector2(p.dot(u), p.dot(v))
		lo = lo.min(l)
		hi = hi.max(l)
	var cl := CityMetrics.CAR_LENGTH
	var cw := CityMetrics.CAR_WIDTH
	# Auto stojí kolmo k řadě: délka podél v, šířka podél u. Dvojřada (zády k sobě, bez mezery)
	# sdílí místa, takže auta jsou zarovnaná a mezi řadami nevzniká šikmá skulina.
	var row_v := lo.y + PARKING_MARGIN
	while row_v + cl <= hi.y - PARKING_MARGIN + 0.001:
		var rows: Array[float] = [row_v]
		if row_v + 2.0 * cl <= hi.y - PARKING_MARGIN + 0.001:
			rows.append(row_v + cl)
		var s := lo.x + PARKING_MARGIN
		while s + cw <= hi.x - PARKING_MARGIN + 0.001:
			var gap := rng.randf_range(gap_min, gap_max)
			for r in rows:
				var place := rng.randf() < density
				var mid_l := Vector2(s + cw * 0.5, r + cl * 0.5)
				var car := {"pos": u * mid_l.x + v * mid_l.y, "yaw": atan2(-v.y, v.x), "dir": v}
				if place and _ring_inside(car_ring(car), ring):
					out.append(car)
			s += cw + gap
		row_v += cl * rows.size() + PARKING_AISLE
	return out


## Obrys auta (4 rohy) z {pos, dir}.
static func car_ring(car: Dictionary) -> PackedVector2Array:
	var d: Vector2 = car["dir"]
	var n := Vector2(-d.y, d.x)
	var p: Vector2 = car["pos"]
	var hl := d * CityMetrics.CAR_LENGTH * 0.5
	var hw := n * CityMetrics.CAR_WIDTH * 0.5
	return PackedVector2Array([p - hl - hw, p + hl - hw, p + hl + hw, p - hl + hw])


static func _ring_inside(inner: PackedVector2Array, outer: PackedVector2Array) -> bool:
	for p in inner:
		if not Geometry2D.is_point_in_polygon(p, outer):
			return false
	return true


## Nejmenší vzdálenost dvou mnohoúhelníků (0 = dotýkají se nebo se překrývají).
static func ring_distance(a: PackedVector2Array, b: PackedVector2Array) -> float:
	if Geometry2D.is_point_in_polygon(a[0], b) or Geometry2D.is_point_in_polygon(b[0], a):
		return 0.0
	var best := INF
	for i in a.size():
		var a1 := a[i]
		var a2 := a[(i + 1) % a.size()]
		for j in b.size():
			var b1 := b[j]
			var b2 := b[(j + 1) % b.size()]
			if Geometry2D.segment_intersects_segment(a1, a2, b1, b2) != null:
				return 0.0
			var pts := Geometry2D.get_closest_points_between_segments(a1, a2, b1, b2)
			best = minf(best, pts[0].distance_to(pts[1]))
	return best


## Výplně skulin (pravidlo 23): mezi nepřelezitelnými mnohoúhelníky blíž než `min_pass` (a ne
## dotykem) vrátí úsečky [roh, nejbližší bod druhého], které stavba uzavře zdí. Roh na obou koncích
## úzké mezery zavře celou skulinu, takže hráč nevidí průchod, kterým neprojde.
static func gap_fillers(rings: Array, min_pass: float) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var boxes: Array[Rect2] = []
	for r: PackedVector2Array in rings:
		var box := Rect2(r[0], Vector2.ZERO)
		for p in r:
			box = box.expand(p)
		boxes.append(box.grow(min_pass))
	var grid := _box_grid(boxes, 20.0)
	var seen := {}
	for key: Vector2i in grid:
		var ids: Array = grid[key]
		for x in ids.size():
			for y in range(x + 1, ids.size()):
				var i: int = mini(ids[x], ids[y])
				var j: int = maxi(ids[x], ids[y])
				if seen.has(Vector2i(i, j)) or not boxes[i].intersects(boxes[j]):
					continue
				seen[Vector2i(i, j)] = true
				var a: PackedVector2Array = rings[i]
				var b: PackedVector2Array = rings[j]
				if ring_distance(a, b) < 0.01:
					continue
				_corner_fillers(a, b, min_pass, out)
				_corner_fillers(b, a, min_pass, out)
	return out


static func _corner_fillers(a: PackedVector2Array, b: PackedVector2Array, min_pass: float,
		out: Array[PackedVector2Array]) -> void:
	for p in a:
		var best := Vector2.INF
		for k in b.size():
			var q := Geometry2D.get_closest_point_to_segment(p, b[k], b[(k + 1) % b.size()])
			if p.distance_squared_to(q) < p.distance_squared_to(best):
				best = q
		var d := p.distance_to(best)
		if d > 0.01 and d < min_pass:
			out.append(PackedVector2Array([p, best]))


## Mřížka indexů obálek (rychlé hledání sousedů).
static func _box_grid(boxes: Array[Rect2], cell: float) -> Dictionary:
	var grid := {}
	for i in boxes.size():
		var b := boxes[i]
		for gx in range(floori(b.position.x / cell), floori(b.end.x / cell) + 1):
			for gy in range(floori(b.position.y / cell), floori(b.end.y / cell) + 1):
				(grid.get_or_add(Vector2i(gx, gy), []) as Array).append(i)
	return grid
