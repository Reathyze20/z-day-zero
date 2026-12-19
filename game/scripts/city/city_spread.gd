extends RefCounted
## Město se šířením (pilot, docs/design/sireni.md kap. 10 a mesto.md §6): co šíření potřebuje od plánu
## výřezu a město samo nedodává. Místa vzniku zombie u budov zón (dveře, bez dveří hrana budovy, pravidlo 23)
## a obdélník domova hráče (`safe_home`). Čistá logika ve 2D (x východ, y jih), test `test_city_spread.gd`.

const CityZones := preload("res://scripts/city/city_zones.gd")

## Odstup místa vzniku od zdi budovy, m (kapsle zombie má poloměr 0,35 m, navmesh 0,5 m).
const SPAWN_OFFSET: float = 1.2
## Domov hráče = obálka budovy domova + okraj, aby do domova patřilo i místo před dveřmi, m.
## Interiéry přijdou až v 0.0.5a, do té doby se „doma“ stojí u dveří.
const HOME_MARGIN: float = 3.0


## Místa vzniku u budov výřezu: před každými dveřmi, budova bez dveří dostane střed nejdelší hrany.
## Okrajové budovy (`edge`) a body mimo výřez se vynechají. Prvek: {pos: Vector2, zone_id, building}.
static func spawn_points(plan: Dictionary, offset: float = SPAWN_OFFSET) -> Array[Dictionary]:
	var slice: Rect2 = plan["slice"]
	var out: Array[Dictionary] = []
	for b: Dictionary in plan.get("buildings", []):
		if bool(b.get("edge", false)):
			continue
		var ring: PackedVector2Array = b["ring"]
		var pts: Array[Vector2] = []
		for door: Array in b.get("doors", []):
			pts.append(outside(ring, door[0], door[1], offset))
		if pts.is_empty() and ring.size() >= 3:
			pts.append(edge_point(ring, offset))
		for p in pts:
			var zone := CityZones.zone_of(slice, p)
			if zone == &"":
				continue
			out.append({"pos": p, "zone_id": zone, "building": int(b["id"])})
	return out


## Bod `offset` od `at` po normále ven z budovy (normála dveří nemusí mířit ven).
static func outside(ring: PackedVector2Array, at: Vector2, normal: Vector2, offset: float) -> Vector2:
	var n := normal.normalized()
	var p := at + n * offset
	if Geometry2D.is_point_in_polygon(p, ring):
		p = at - n * offset
	return p


## Střed nejdelší hrany budovy, `offset` ven.
static func edge_point(ring: PackedVector2Array, offset: float) -> Vector2:
	var best := 0
	var best_len := -1.0
	for i in ring.size():
		var length := ring[i].distance_to(ring[(i + 1) % ring.size()])
		if length > best_len + 1e-6:
			best_len = length
			best = i
	var a := ring[best]
	var b := ring[(best + 1) % ring.size()]
	return outside(ring, (a + b) * 0.5, (b - a).orthogonal(), offset)


## Obdélník domova hráče (`plan.home_id`): obálka budovy + `margin`; bez domova prázdný Rect2.
static func home_rect(plan: Dictionary, margin: float = HOME_MARGIN) -> Rect2:
	var id := int(plan.get("home_id", -1))
	if id < 0:
		return Rect2()
	for b: Dictionary in plan.get("buildings", []):
		if int(b["id"]) == id:
			return ring_bounds(b["ring"]).grow(margin)
	return Rect2()


static func ring_bounds(ring: PackedVector2Array) -> Rect2:
	if ring.is_empty():
		return Rect2()
	var r := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		r = r.expand(p)
	return r
