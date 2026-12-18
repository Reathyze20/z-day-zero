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
