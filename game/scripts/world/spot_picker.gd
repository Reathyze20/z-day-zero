extends RefCounted
## Výběr míst alarmu a psa ve městě (docs/design/zivy_svet.md, D, pravidlo 23 a 25; rozhodnutí v logu).
## Město se generuje ze seedu, ručně psaný plán nemá, proto místa vybírá deterministicky z plánu
## (`plan`: start, home, boxes, buildings): auta a ploty u přímé trasy start → domov, ne u startu.
## Stejný plán dá stejná místa. Výsledek se zapíše do markerů plánu (`kind` alarm / dog), ať je vidět v HTML.

## Nejméně od startu hráče (m), nejvíc od trasy (m).
const MIN_FROM_START: float = 25.0
const MAX_FROM_ROUTE: float = 15.0
## Úsek trasy, kde místa leží (podíl délky start → domov).
const ROUTE_FROM: float = 0.25
const ROUTE_TO: float = 0.85
## Nejvýš aut s alarmem, jejich nejmenší rozestup (m).
const MAX_ALARMS: int = 2
const ALARM_SPACING: float = 40.0
## Nejmenší délka plotu pro psa (m), odstup psa od osy plotu navíc k polovině tloušťky (m), nejvýš psů.
const MIN_FENCE_LENGTH: float = 4.0
const DOG_OFFSET: float = 1.2
const MAX_DOGS: int = 1
## Záložní místo psa (BUG-46): dvůr obytné budovy. Typy budov (panelák ne), odstup od zdi (m, v rozsahu 1,2 až 2 m),
## nejvýš od trasy (m; dosah štěkání psa je 8 m, tak ať je pes dost blízko), nejmenší odstup od budov, silnic a
## kvádrů (m), nejmenší délka zdi (m) a okraj výřezu, kam pes nepatří (m).
const YARD_TYPES: Array[String] = ["rodinny_dum", "bytovy_dum_maly", "bytovy_dum"]
const YARD_OFFSET: float = 1.6
const YARD_MAX_FROM_ROUTE: float = 6.0
## Nejméně od trasy (m), ať pes nestojí hráči přímo na cestě.
const YARD_MIN_FROM_ROUTE: float = 2.0
const YARD_CLEARANCE: float = 0.8
const YARD_MIN_WALL: float = 3.0
const YARD_SLICE_MARGIN: float = 3.0
## Podíly délky zdi, ze kterých se zkouší místo psa (rohy dvora jsou blíž k rohům zdi než střed).
const YARD_WALL_SAMPLES: Array[float] = [0.15, 0.5, 0.85]


## {alarm: [{pos, yaw, length, thickness}], dog: [{pos, yaw}]}; bez domova prázdné.
static func pick(plan: Dictionary) -> Dictionary:
	var out := {"alarm": [] as Array[Dictionary], "dog": [] as Array[Dictionary]}
	if not plan.has("home") or not plan.has("start"):
		return out
	var start: Vector2 = plan["start"]
	var home: Vector2 = plan["home"]
	var boxes: Array = plan.get("boxes", [])
	var cars: Array[Dictionary] = []
	var fences: Array[Dictionary] = []
	for box: Dictionary in boxes:
		var kind := StringName(box["kind"])
		if kind == &"car" and _on_route(box["pos"], start, home):
			cars.append(box)
		elif kind == &"fence" and float(box["length"]) >= MIN_FENCE_LENGTH and _on_route(box["pos"], start, home):
			fences.append(box)
	cars.sort_custom(_by_route_distance.bind(start, home))
	for car: Dictionary in cars:
		if (out["alarm"] as Array).size() >= MAX_ALARMS:
			break
		var pos: Vector2 = car["pos"]
		var spaced := true
		for other: Dictionary in out["alarm"]:
			spaced = spaced and (other["pos"] as Vector2).distance_to(pos) >= ALARM_SPACING
		if spaced:
			(out["alarm"] as Array).append({"pos": pos, "yaw": float(car["yaw"]),
				"length": float(car["length"]), "thickness": float(car["thickness"])})
	var rings: Array[PackedVector2Array] = []
	for b: Dictionary in plan.get("buildings", []):
		rings.append(b["ring"])
	fences.sort_custom(_by_route_distance.bind(start, home))
	for fence: Dictionary in fences:
		if (out["dog"] as Array).size() >= MAX_DOGS:
			break
		var dog := _dog_behind(fence, start, home)
		var blocked := false
		for ring in rings:
			blocked = blocked or Geometry2D.is_point_in_polygon(dog, ring)
		if not blocked:
			(out["dog"] as Array).append({"pos": dog, "yaw": float(fence["yaw"])})
	if (out["dog"] as Array).is_empty():
		var yard := _dog_in_yard(plan)
		if not yard.is_empty():
			(out["dog"] as Array).append(yard)
	return out


## Leží bod v povoleném úseku u trasy a dost daleko od startu?
static func _on_route(p: Vector2, start: Vector2, home: Vector2) -> bool:
	var route := home - start
	var length_sq := route.length_squared()
	if length_sq <= 0.0 or p.distance_to(start) < MIN_FROM_START:
		return false
	var t := (p - start).dot(route) / length_sq
	return t >= ROUTE_FROM and t <= ROUTE_TO and _route_distance(p, start, home) <= MAX_FROM_ROUTE


static func _route_distance(p: Vector2, start: Vector2, home: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, start, home))


## Řazení: blíž k trase první, shoda podle polohy (x, pak y), ať je výběr deterministický.
static func _by_route_distance(a: Dictionary, b: Dictionary, start: Vector2, home: Vector2) -> bool:
	var da := snappedf(_route_distance(a["pos"], start, home), 0.01)
	var db := snappedf(_route_distance(b["pos"], start, home), 0.01)
	if da != db:
		return da < db
	var pa: Vector2 = a["pos"]
	var pb: Vector2 = b["pos"]
	return pa.x < pb.x if pa.x != pb.x else pa.y < pb.y


## Pes stojí 1,2 m za osou plotu na straně od trasy.
static func _dog_behind(fence: Dictionary, start: Vector2, home: Vector2) -> Vector2:
	var pos: Vector2 = fence["pos"]
	var dir: Vector2 = fence["dir"]
	var normal := Vector2(-dir.y, dir.x)
	var nearest := Geometry2D.get_closest_point_to_segment(pos, start, home)
	var side := 1.0 if normal.dot(pos - nearest) >= 0.0 else -1.0
	return pos + normal * side * (float(fence["thickness"]) * 0.5 + DOG_OFFSET)


## Záložní pes: dvůr obytné budovy nejblíž trase (BUG-46). Pes stojí YARD_OFFSET od zdi na vnější straně, mimo
## budovy, silnice a kvádry, uvnitř výřezu, dost daleko od startu a v úseku trasy jako auta. Trasa je skutečná
## cesta z plánu (`routes[0]`), jinak úsečka start → domov. Prázdný slovník = nic nevyhovuje.
static func _dog_in_yard(plan: Dictionary) -> Dictionary:
	var start: Vector2 = plan["start"]
	var route := _route_points(plan)
	var rings: Array[PackedVector2Array] = []
	for b: Dictionary in plan.get("buildings", []):
		rings.append(b["ring"])
	var solids: Array[PackedVector2Array] = []
	for box: Dictionary in plan.get("boxes", []):
		if StringName(box["kind"]) != &"car":
			solids.append(_box_ring(box))
	var best := {}
	var best_key := Vector3(INF, 0.0, 0.0)
	for b: Dictionary in plan.get("buildings", []):
		if not YARD_TYPES.has(String(b.get("type", ""))):
			continue
		var ring: PackedVector2Array = b["ring"]
		for i in ring.size():
			var a := ring[i]
			var c := ring[(i + 1) % ring.size()]
			if a.distance_to(c) < YARD_MIN_WALL:
				continue
			var n := (c - a).normalized().orthogonal()
			for t in YARD_WALL_SAMPLES:
				var wall := a.lerp(c, t)
				var pos := wall + n * YARD_OFFSET
				if Geometry2D.is_point_in_polygon(pos, ring):
					n = -n
					pos = wall + n * YARD_OFFSET
				if not _yard_free(pos, plan, rings, solids):
					continue
				var from_route := _route_distance_poly(pos, route)
				if from_route > YARD_MAX_FROM_ROUTE or from_route < YARD_MIN_FROM_ROUTE or pos.distance_to(start) < MIN_FROM_START:
					continue
				var share := _route_share(pos, route)
				if share < ROUTE_FROM or share > ROUTE_TO:
					continue
				var key := Vector3(snappedf(from_route, 0.01), pos.x, pos.y)
				if _key_less(key, best_key):
					best_key = key
					best = {"pos": pos, "yaw": atan2(-n.y, n.x)}
	return best


static func _key_less(a: Vector3, b: Vector3) -> bool:
	if a.x != b.x:
		return a.x < b.x
	return a.y < b.y if a.y != b.y else a.z < b.z


## Je bod mimo budovy (s odstupem), mimo kvádry a silnice a uvnitř výřezu?
static func _yard_free(p: Vector2, plan: Dictionary, rings: Array[PackedVector2Array],
		solids: Array[PackedVector2Array]) -> bool:
	if plan.has("slice") and not (plan["slice"] as Rect2).grow(-YARD_SLICE_MARGIN).has_point(p):
		return false
	for ring in rings:
		if Geometry2D.is_point_in_polygon(p, ring) or _ring_distance(p, ring) < YARD_CLEARANCE:
			return false
	for ring in solids:
		if Geometry2D.is_point_in_polygon(p, ring) or _ring_distance(p, ring) < YARD_CLEARANCE:
			return false
	for s: Dictionary in plan.get("streets", []):
		if _route_distance_poly(p, s["pts"]) < float(s["w"]) * 0.5 + YARD_CLEARANCE:
			return false
	return true


static func _ring_distance(p: Vector2, ring: PackedVector2Array) -> float:
	var best := INF
	for i in ring.size():
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, ring[i], ring[(i + 1) % ring.size()])))
	return best


static func _box_ring(box: Dictionary) -> PackedVector2Array:
	var d: Vector2 = box["dir"]
	var n := d.orthogonal()
	var p: Vector2 = box["pos"]
	var hl := d * float(box["length"]) * 0.5
	var hw := n * float(box["thickness"]) * 0.5
	return PackedVector2Array([p - hl - hw, p + hl - hw, p + hl + hw, p - hl + hw])


## Trasa hráče: skutečná cesta z plánu, jinak úsečka start → domov.
static func _route_points(plan: Dictionary) -> PackedVector2Array:
	var routes: Array = plan.get("routes", [])
	if not routes.is_empty() and (routes[0] as PackedVector2Array).size() >= 2:
		return routes[0]
	return PackedVector2Array([plan["start"], plan["home"]])


static func _route_distance_poly(p: Vector2, pts: PackedVector2Array) -> float:
	var best := INF
	for i in pts.size() - 1:
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])))
	return best


## Podíl délky trasy (0 až 1) u nejbližšího bodu trasy.
static func _route_share(p: Vector2, pts: PackedVector2Array) -> float:
	var total := 0.0
	var best := INF
	var best_at := 0.0
	for i in pts.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])
		if p.distance_to(q) < best:
			best = p.distance_to(q)
			best_at = total + pts[i].distance_to(q)
		total += pts[i].distance_to(pts[i + 1])
	return best_at / maxf(total, 0.0001)
