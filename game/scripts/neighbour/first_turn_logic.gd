extends RefCounted
## Čistá logika první proměny (0.0.10 kolo H, start_a_finale.md pravidla 33–35): kde na trase stojí
## soused, odkud přiběhne kousač a kdy se proměna spustí.


## Bod na trase `route` ve zlomku `frac` její délky: {pos, dir (jednotkový směr úseku), dist (m od startu)}.
static func point_on_route(route: PackedVector2Array, frac: float) -> Dictionary:
	var total := _length(route)
	return at_distance(route, clampf(frac, 0.0, 1.0) * total)


## Bod ve vzdálenosti `dist` m od začátku trasy (mimo trasu se zastaví na jejím konci), stejný tvar jako `point_on_route`.
static func at_distance(route: PackedVector2Array, dist: float) -> Dictionary:
	var out := {"pos": Vector2.ZERO, "dir": Vector2.ZERO, "dist": 0.0}
	if route.size() < 2:
		if route.size() == 1:
			out["pos"] = route[0]
		return out
	var left := maxf(dist, 0.0)
	var walked := 0.0
	for i in range(1, route.size()):
		var seg := route[i] - route[i - 1]
		var seg_len := seg.length()
		if seg_len <= 0.0001:
			continue
		out["dir"] = seg / seg_len
		if left <= seg_len or i == route.size() - 1:
			var t := minf(left, seg_len)
			out["pos"] = route[i - 1] + (out["dir"] as Vector2) * t
			out["dist"] = walked + t
			return out
		left -= seg_len
		walked += seg_len
	return out


static func _length(route: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(1, route.size()):
		total += route[i - 1].distance_to(route[i])
	return total


## Spuštění proměny (pravidla 34 a 35): zóna aspoň v nervozitě A (spouštěč 0.0.3c, nebo pojistka po
## `timeout` s od nervozity, když soused není v záběru). `since_nervous` = s na ose od nervozity.
static func should_start(nervous: bool, trigger_ok: bool, since_nervous: float, timeout: float,
		neighbour_in_view: bool) -> bool:
	if not nervous:
		return false
	return trigger_ok or (since_nervous >= timeout and not neighbour_in_view)


## Kandidáti na místo vzniku kousače: body trasy `offset` m před a za sousedem (`neighbour_dist` od startu),
## od nejbližšího odstupu k nejvzdálenějšímu; mimo trasu se vynechají.
static func biter_candidates(route: PackedVector2Array, neighbour_dist: float, offsets: PackedFloat32Array) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var total := _length(route)
	for o in offsets:
		if neighbour_dist - o >= 0.0:
			out.append(at_distance(route, neighbour_dist - o)["pos"])
		if neighbour_dist + o <= total:
			out.append(at_distance(route, neighbour_dist + o)["pos"])
	return out


## Index prvního kandidáta, který kamera nevidí; když je vidět každý, poslední (nejvzdálenější); -1 bez kandidátů.
static func pick_unseen(seen: Array[bool]) -> int:
	for i in seen.size():
		if not seen[i]:
			return i
	return seen.size() - 1
