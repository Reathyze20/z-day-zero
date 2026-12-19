class_name ZoneGraph
extends RefCounted
## Graf zón šíření (0.0.9a, docs/design/sireni.md kap. 10, formát jako `mesto.md` §6).
## Čistá logika bez scény. Graf je Dictionary `{"zones": {id: zóna}, "order": [id…]}`, zóna je
## `{id, polygon: PackedVector2Array, center: Vector2, neighbors: Array[StringName], dwellings, building_ids}`.
## Souřadnice 2D = (x, z) světa. Geometrie se čte jen z polygonu, na obdélník se nespoléhá.

const EDGE_EPS: float = 0.05
const UNREACHABLE: int = 1 << 20


## Z pole zón ve formátu města (`polygon` jako [[x, z], …], `center` [x, z], `neighbors` ids).
static func from_zones(zones: Array) -> Dictionary:
	var graph := {"zones": {}, "order": []}
	for raw: Variant in zones:
		var z: Dictionary = raw
		var id := StringName(String(z["id"]))
		var poly := PackedVector2Array()
		for pt: Variant in z["polygon"]:
			poly.append(Vector2(float(pt[0]), float(pt[1])))
		var center: Vector2 = polygon_centroid(poly)
		if z.has("center"):
			center = Vector2(float(z["center"][0]), float(z["center"][1]))
		var neighbors: Array[StringName] = []
		for n: Variant in z.get("neighbors", []):
			neighbors.append(StringName(String(n)))
		var building_ids: Array = z.get("building_ids", [])
		graph["zones"][id] = {"id": id, "polygon": poly, "center": center, "neighbors": neighbors,
			"dwellings": int(z.get("dwellings", 0)), "building_ids": building_ids}
		graph["order"].append(id)
	return graph


## Z plánu úrovně (`docs/levels/*.json`, `zones[].rect` = [x, y, š, v], y = světové z): zóny se
## převedou na polygony a sousedé se najdou ze sdílené hrany (4-sousednost).
static func from_level(plan: Dictionary) -> Dictionary:
	var zones: Array = []
	for raw: Variant in plan.get("zones", []):
		var z: Dictionary = raw
		var r: Array = z["rect"]
		var x0: float = float(r[0])
		var y0: float = float(r[1])
		var x1: float = x0 + float(r[2])
		var y1: float = y0 + float(r[3])
		zones.append({"id": z["id"], "polygon": [[x0, y0], [x1, y0], [x1, y1], [x0, y1]],
			"center": [(x0 + x1) * 0.5, (y0 + y1) * 0.5], "neighbors": [],
			"dwellings": int(z.get("dwellings", 0)), "building_ids": z.get("building_ids", [])})
	var graph := from_zones(zones)
	var ids: Array = graph["order"]
	for a: StringName in ids:
		for b: StringName in ids:
			if a != b and _shared_edge(graph["zones"][a]["polygon"], graph["zones"][b]["polygon"]).size() == 2:
				graph["zones"][a]["neighbors"].append(b)
	return graph


static func ids(graph: Dictionary) -> Array:
	return graph["order"]


static func center(graph: Dictionary, id: StringName) -> Vector2:
	return graph["zones"][id]["center"]


static func neighbors(graph: Dictionary, id: StringName) -> Array:
	return graph["zones"][id]["neighbors"]


## Zóna s bodem; bod mimo všechny polygony dostane zónu s nejbližším `center`.
static func zone_of(graph: Dictionary, pos: Vector2) -> StringName:
	var best: StringName = &""
	var best_d: float = INF
	for id: StringName in graph["order"]:
		var zone: Dictionary = graph["zones"][id]
		if Geometry2D.is_point_in_polygon(pos, zone["polygon"]):
			return id
		var d: float = pos.distance_squared_to(zone["center"])
		if d < best_d:
			best_d = d
			best = id
	return best


## Obdélník obalující všechny polygony (výřez).
static func bounds(graph: Dictionary) -> Rect2:
	var r := Rect2()
	var first := true
	for id: StringName in graph["order"]:
		for pt: Vector2 in graph["zones"][id]["polygon"]:
			if first:
				r = Rect2(pt, Vector2.ZERO)
				first = false
			else:
				r = r.expand(pt)
	return r


## Dotýká se polygon zóny okraje výřezu (aspoň jeden vrchol na obvodu `bounds`)?
static func is_edge_zone(graph: Dictionary, id: StringName, bounds_rect: Rect2) -> bool:
	for pt: Vector2 in graph["zones"][id]["polygon"]:
		if absf(pt.x - bounds_rect.position.x) <= EDGE_EPS or absf(pt.x - bounds_rect.end.x) <= EDGE_EPS \
				or absf(pt.y - bounds_rect.position.y) <= EDGE_EPS or absf(pt.y - bounds_rect.end.y) <= EDGE_EPS:
			return true
	return false


## Kandidáti na zdroj (pravidlo 3): okrajové zóny, které nejsou startovní a sousedí s ní.
## Pořadí podle `order`, aby seed vybíral stabilně.
static func source_candidates(graph: Dictionary, start_zone: StringName, home_zone: StringName = &"") -> Array[StringName]:
	var result: Array[StringName] = []
	var b := bounds(graph)
	for id: StringName in graph["order"]:
		# Pravidlo 52: ani zóna domova, ať fronta má kam přijít.
		if id != start_zone and id != home_zone and neighbors(graph, start_zone).has(id) and is_edge_zone(graph, id, b):
			result.append(id)
	return result


## Počet kroků grafu mezi zónami (BFS po sousedech, pravidlo 53); nedosažitelná = `UNREACHABLE`.
static func hops(graph: Dictionary, from_id: StringName, to_id: StringName) -> int:
	if from_id == to_id:
		return 0
	var dist: Dictionary = {from_id: 0}
	var queue: Array[StringName] = [from_id]
	while not queue.is_empty():
		var id: StringName = queue.pop_front()
		if not (graph["zones"] as Dictionary).has(id):
			continue
		for n: StringName in neighbors(graph, id):
			if dist.has(n):
				continue
			dist[n] = int(dist[id]) + 1
			if n == to_id:
				return int(dist[n])
			queue.append(n)
	return UNREACHABLE


## Vynucený zdroj (scénáře F6 mají `z_0_0` z plochy): když ho graf nemá nebo je zónou startu, nahradí ho
## první kandidát (`source_candidates`), ať scénář na městě dává pokaždé stejnou situaci. &"" = podle seedu.
## Zdroj nesmí být ani zóna domova (pravidlo 52).
static func fit_source(graph: Dictionary, start_zone: StringName, source: StringName, home_zone: StringName = &"") -> StringName:
	if source == &"" or ((graph["zones"] as Dictionary).has(source) and source != start_zone and source != home_zone):
		return source
	var cand := source_candidates(graph, start_zone, home_zone)
	return cand[0] if not cand.is_empty() else &""


## Sdílený úsek hran zón `a` a `b` (2 body), prázdné pole bez sdílené hrany.
static func shared_edge(graph: Dictionary, a: StringName, b: StringName) -> PackedVector2Array:
	return _shared_edge(graph["zones"][a]["polygon"], graph["zones"][b]["polygon"])


## Střed sdílené hrany dvou polygonů; bez sdílené hrany střed mezi `center`y.
static func shared_edge_mid(graph: Dictionary, a: StringName, b: StringName) -> Vector2:
	var seg := _shared_edge(graph["zones"][a]["polygon"], graph["zones"][b]["polygon"])
	if seg.size() == 2:
		return (seg[0] + seg[1]) * 0.5
	return (center(graph, a) + center(graph, b)) * 0.5


## Plocha polygonu (m²).
static func polygon_area(poly: PackedVector2Array) -> float:
	var s: float = 0.0
	for i in poly.size():
		var p: Vector2 = poly[i]
		var q: Vector2 = poly[(i + 1) % poly.size()]
		s += p.x * q.y - q.x * p.y
	return absf(s) * 0.5


static func polygon_centroid(poly: PackedVector2Array) -> Vector2:
	var sum := Vector2.ZERO
	for p in poly:
		sum += p
	return sum / maxf(1.0, float(poly.size()))


## Plocha průniku polygonu s kruhem, m² (pravidlo 49). Kruh je 64úhelník se stejnou plochou jako kruh,
## takže celý kruh uvnitř polygonu dá přesně πr².
static func area_in_circle(poly: PackedVector2Array, c: Vector2, radius: float) -> float:
	if poly.size() < 3 or radius <= 0.0:
		return 0.0
	var n: int = 64
	var r: float = radius * sqrt(PI / (0.5 * float(n) * sin(TAU / float(n))))
	var circle := PackedVector2Array()
	for i in n:
		var a: float = TAU * float(i) / float(n)
		circle.append(c + Vector2(cos(a), sin(a)) * r)
	var total: float = 0.0
	# Průnik jednoduchého polygonu s konvexním kruhem nemá díry, části se jen sečtou.
	for part: PackedVector2Array in Geometry2D.intersect_polygons(poly, circle):
		total += polygon_area(part)
	return total


## Sdílený úsek hran (2 body) nebo prázdné pole.
static func _shared_edge(pa: PackedVector2Array, pb: PackedVector2Array) -> PackedVector2Array:
	for i in pa.size():
		var a0: Vector2 = pa[i]
		var a1: Vector2 = pa[(i + 1) % pa.size()]
		var dir: Vector2 = a1 - a0
		var len: float = dir.length()
		if len < 0.001:
			continue
		dir /= len
		for j in pb.size():
			var b0: Vector2 = pb[j]
			var b1: Vector2 = pb[(j + 1) % pb.size()]
			if absf((b0 - a0).cross(dir)) > EDGE_EPS or absf((b1 - a0).cross(dir)) > EDGE_EPS:
				continue
			var t0: float = (b0 - a0).dot(dir)
			var t1: float = (b1 - a0).dot(dir)
			var lo: float = maxf(0.0, minf(t0, t1))
			var hi: float = minf(len, maxf(t0, t1))
			if hi - lo > EDGE_EPS:
				return PackedVector2Array([a0 + dir * lo, a0 + dir * hi])
	return PackedVector2Array()
