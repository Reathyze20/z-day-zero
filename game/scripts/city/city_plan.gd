extends RefCounted
## Plán výřezu města (0.0.4b, docs/design/mesto.md, pravidla 13–30): ze souboru města, seedu a
## středu výřezu spočítá, co se postaví (budovy, bariéry, auta, výplně skulin, zátarasy, okolní
## kvádry, ulice, plochy, POI, zóny). Čistá logika ve 2D (x východ, y jih); `CityBuilder` z plánu
## staví uzly a `SeedReport` z něj počítá průchodnost. Stejné vstupy = stejný plán.

const CityMetrics := preload("res://scripts/city/city_metrics.gd")
const CityData := preload("res://scripts/city/city_data.gd")
const CitySeed := preload("res://scripts/city/city_seed.gd")
const CityZones := preload("res://scripts/city/city_zones.gd")
const CityLayout := preload("res://scripts/city/city_layout.gd")

## Obytné typy budov (domov hráče, `tools/city_classify.py` OBYTNE).
const DWELLING_TYPES: Array[String] = ["rodinny_dum", "bytovy_dum_maly", "bytovy_dum", "panelak"]

## Greybox barvy budov podle typu (odstín mění seed, pravidlo 13).
const TYPE_COLORS: Dictionary = {
	"rodinny_dum": Color(0.78, 0.72, 0.62), "bytovy_dum_maly": Color(0.74, 0.70, 0.64),
	"bytovy_dum": Color(0.70, 0.68, 0.64), "panelak": Color(0.66, 0.67, 0.68),
	"garaz_vedlejsi": Color(0.58, 0.56, 0.53), "jina": Color(0.68, 0.64, 0.58),
	"velka_jina": Color(0.60, 0.60, 0.58), "kostel": Color(0.86, 0.84, 0.78),
}
const COLOR_SHADE: float = 0.06

## Auta jen tak daleko od hranice výřezu (m) a jen u obytných ulic (pravidlo 20).
const CAR_BORDER: float = 3.0
const CAR_STREETS: Array[String] = ["residential"]
## Zátaras na ulici přesahuje vozovku o tolik na každé straně (chodník).
const BARRICADE_OVERHANG: float = 1.5


## Zombie pro hraní aspoň tak daleko od startu (pravidlo 32), m.
const ZOMBIE_MIN_DISTANCE: float = 30.0


## Plán výřezu. `params`: car_density, car_gap_min (výchozí z tabulky metrik), zombies (počet).
static func make(city: Dictionary, code: String, center: Vector2, size: float, params: Dictionary = {}) -> Dictionary:
	var half := size * 0.5
	var slice := Rect2(center - Vector2(half, half), Vector2(size, size))
	var plan := {
		"seed": code, "center": center, "slice": slice,
		"buildings": [], "boxes": [], "streets": [], "areas": [], "ring_buildings": [], "pois": [],
		"border": _border(slice),
	}
	_add_buildings(plan, city, code)
	_add_ring_buildings(plan, city)
	_add_streets_and_areas(plan, city)
	_add_barriers(plan, city)
	_add_cars(plan, city, code, float(params.get("car_density", 0.5)),
		float(params.get("car_gap_min", CityMetrics.PASS_1)))
	_add_fillers(plan)
	_add_barricades(plan)
	_add_pois(plan, city)
	plan["zones"] = CityZones.zones(slice, city, PackedInt32Array(plan["building_ids"]))
	plan["start"] = street_start(plan)
	plan["zombies"] = zombie_spots(plan, code, int(params.get("zombies", 2)))
	return plan


static func _border(slice: Rect2) -> Array[PackedVector2Array]:
	var c := [slice.position, Vector2(slice.end.x, slice.position.y), slice.end, Vector2(slice.position.x, slice.end.y)]
	var out: Array[PackedVector2Array] = []
	for i in 4:
		out.append(PackedVector2Array([c[i], c[(i + 1) % 4]]))
	return out


static func _add_buildings(plan: Dictionary, city: Dictionary, code: String) -> void:
	var rng := CitySeed.rng_for(code, &"colors")
	var slice: Rect2 = plan["slice"]
	var ids := CityData.buildings_in_rect(city, slice)
	plan["building_ids"] = Array(ids)
	# Budova s těžištěm za hranicí, která do výřezu zasahuje, se staví taky (s kolizí), jinak by
	# hráč prošel kulisou okolního města. Do zón se nepočítá (pravidlo 15 platí pro `building_ids`).
	var edge := PackedInt32Array()
	for i in CityData.buildings_in_rect(city, slice.grow(CityMetrics.RING)):
		if not ids.has(i) and _ring_touches(CityData.ring_of(city["buildings"][i]), slice):
			edge.append(i)
	plan["edge_ids"] = Array(edge)
	for i in Array(ids) + Array(edge):
		var b: Dictionary = city["buildings"][i]
		var type := String(b.get("type", "jina"))
		var base: Color = TYPE_COLORS.get(type, TYPE_COLORS["jina"])
		var shade := rng.randf_range(-COLOR_SHADE, COLOR_SHADE)
		var doors: Array = []
		var d := CityData.pts_of(b.get("doors", []))
		for k in range(0, d.size() - 1, 2):
			doors.append([d[k], d[k + 1]])
		(plan["buildings"] as Array).append({
			"id": i, "ring": CityData.ring_of(b), "type": type, "flats": int(b.get("flats", 0)),
			"height": maxf(1.0, float(b.get("floors", 1))) * CityMetrics.FLOOR_HEIGHT,
			"color": Color(base.r + shade, base.g + shade, base.b + shade), "doors": doors,
			"name": String(b.get("name", "")), "edge": edge.has(i),
		})


## Zasahuje mnohoúhelník do obdélníku (vrchol uvnitř nebo hrana protíná hranici)?
static func _ring_touches(ring: PackedVector2Array, rect: Rect2) -> bool:
	var box := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		box = box.expand(p)
	return box.intersects(rect) and not Geometry2D.intersect_polygons(ring, PackedVector2Array([rect.position,
		Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])).is_empty()


static func _add_streets_and_areas(plan: Dictionary, city: Dictionary) -> void:
	var grown: Rect2 = (plan["slice"] as Rect2).grow(CityMetrics.RING)
	for s: Dictionary in CityData.items_in_rect(city.get("streets", []), "pts", grown):
		(plan["streets"] as Array).append({"pts": CityData.pts_of(s["pts"]), "w": float(s["w"]),
			"cls": String(s["cls"]), "name": String(s.get("name", ""))})
	for a: Dictionary in CityData.items_in_rect(city.get("areas", []), "ring", grown):
		(plan["areas"] as Array).append({"ring": CityData.ring_of(a), "kind": String(a["kind"])})


## Kvádr podél úsečky a–b (bariéra, výplň, zátaras).
static func segment_box(kind: String, a: Vector2, b: Vector2, extra: Dictionary = {}) -> Dictionary:
	var cls := CityLayout.barrier_class(kind)
	var length := a.distance_to(b)
	var dir := (b - a) / maxf(length, 0.0001)
	var box := {
		"kind": cls["kind"], "pos": (a + b) * 0.5, "dir": dir, "yaw": atan2(-dir.y, dir.x),
		"length": length, "thickness": cls["thickness"], "height": cls["height"],
		"vaultable": cls["vaultable"], "blocks_view": cls["blocks_view"], "color": cls["color"],
	}
	box.merge(extra, true)
	return box


## Obrys kvádru (4 rohy) ve 2D.
static func box_ring(box: Dictionary) -> PackedVector2Array:
	var d: Vector2 = box["dir"]
	var n := Vector2(-d.y, d.x)
	var p: Vector2 = box["pos"]
	var hl := d * float(box["length"]) * 0.5
	var hw := n * float(box["thickness"]) * 0.5
	return PackedVector2Array([p - hl - hw, p + hl - hw, p + hl + hw, p - hl + hw])


## Bariéry z OSM (pravidla 18, 19): úseky se středem ve výřezu; zeď a živý plot mají v místě branky otvor.
static func _add_barriers(plan: Dictionary, city: Dictionary) -> void:
	var slice: Rect2 = plan["slice"]
	var items := CityData.items_in_rect(city.get("barriers", []), "pts", slice)
	var gates: Array[Vector2] = []
	for item: Dictionary in items:
		if String(item["kind"]) == "gate":
			var g := CityData.pts_of(item["pts"])
			for k in g.size() - 1:
				gates.append((g[k] + g[k + 1]) * 0.5)
	for item: Dictionary in items:
		var kind := String(item["kind"])
		var pts := CityData.pts_of(item["pts"])
		for k in pts.size() - 1:
			var parts: Array[PackedVector2Array] = [PackedVector2Array([pts[k], pts[k + 1]])]
			if kind != "gate" and kind != "fence":
				parts = _cut_gates(pts[k], pts[k + 1], gates)
			for part in parts:
				if part[0].distance_to(part[1]) < 0.2 or not slice.has_point((part[0] + part[1]) * 0.5):
					continue
				(plan["boxes"] as Array).append(segment_box(kind, part[0], part[1]))


## Úsečka bez otvorů kolem branek, které na ní leží (±0,6 m).
static func _cut_gates(a: Vector2, b: Vector2, gates: Array[Vector2]) -> Array[PackedVector2Array]:
	var length := a.distance_to(b)
	var dir := (b - a) / maxf(length, 0.0001)
	var cuts: Array[float] = []
	for g in gates:
		var q := Geometry2D.get_closest_point_to_segment(g, a, b)
		if q.distance_to(g) < 0.3:
			cuts.append((q - a).dot(dir))
	cuts.sort()
	var out: Array[PackedVector2Array] = []
	var s := 0.0
	for t in cuts:
		if t - 0.6 > s:
			out.append(PackedVector2Array([a + dir * s, a + dir * (t - 0.6)]))
		s = maxf(s, t + 0.6)
	if s < length:
		out.append(PackedVector2Array([a + dir * s, b]))
	return out


## Nepřelezitelné obrysy (budovy, zdi, živé ploty, auta, zátarasy) pro kontrolu skulin a odstupů.
static func solid_rings(plan: Dictionary) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for b: Dictionary in plan["buildings"]:
		out.append(b["ring"])
	for box: Dictionary in plan["boxes"]:
		if not box["vaultable"]:
			out.append(box_ring(box))
	return out


## Auta u obytných ulic a na parkovištích (pravidlo 20). Auto, které by překrylo budovu, bariéru
## nebo jiné auto, nebo nechalo skulinu užší než `PASS_1`, se vynechá.
static func _add_cars(plan: Dictionary, city: Dictionary, code: String, density: float, gap_min: float) -> void:
	var rng := CitySeed.rng_for(code, &"cars")
	var inner: Rect2 = (plan["slice"] as Rect2).grow(-CAR_BORDER)
	var candidates: Array = []
	var source := 0
	for s: Dictionary in plan["streets"]:
		source += 1
		if not CAR_STREETS.has(s["cls"]):
			continue
		for car in CityLayout.street_cars(s["pts"], s["w"], density, gap_min, CityMetrics.CAR_GAP_MAX, rng):
			car["source"] = source
			candidates.append(car)
	for a: Dictionary in plan["areas"]:
		source += 1
		if a["kind"] != "parking":
			continue
		for car in CityLayout.parking_cars(a["ring"], density, gap_min, CityMetrics.CAR_GAP_MAX, rng):
			car["source"] = source
			candidates.append(car)
	var obstacles: Array[PackedVector2Array] = []
	for b: Dictionary in plan["buildings"]:
		obstacles.append(b["ring"])
	var fences: Array[PackedVector2Array] = []
	for box: Dictionary in plan["boxes"]:
		if box["vaultable"]:
			fences.append(box_ring(box))
		else:
			obstacles.append(box_ring(box))
	var grid := _ring_grid(obstacles)
	var fence_grid := _ring_grid(fences)
	var placed: Array[Dictionary] = []
	var placed_grid := {}
	for car: Dictionary in candidates:
		var ring := CityLayout.car_ring(car)
		var ok := true
		for p in ring:
			ok = ok and inner.has_point(p)
		ok = ok and _min_distance(ring, obstacles, grid) >= CityMetrics.PASS_1
		ok = ok and _min_distance(ring, fences, fence_grid) > 0.05
		if ok:
			for other: Dictionary in _near(placed, placed_grid, car["pos"]):
				var d := CityLayout.ring_distance(ring, CityLayout.car_ring(other))
				var touching_row := d < 0.01 and int(other["source"]) == int(car["source"])
				if not touching_row and d < CityMetrics.PASS_1 - 0.01:
					ok = false
					break
		if not ok:
			continue
		placed.append(car)
		(placed_grid.get_or_add(_cell(car["pos"], 10.0), []) as Array).append(car)
		var color := CityLayout.COLOR_CAR
		(plan["boxes"] as Array).append({
			"kind": &"car", "pos": car["pos"], "dir": car["dir"], "yaw": car["yaw"],
			"length": CityMetrics.CAR_LENGTH, "thickness": CityMetrics.CAR_WIDTH, "height": CityMetrics.CAR_HEIGHT,
			"vaultable": false, "blocks_view": true, "color": color,
		})


static func _cell(p: Vector2, size: float) -> Vector2i:
	return Vector2i(floori(p.x / size), floori(p.y / size))


static func _near(items: Array[Dictionary], grid: Dictionary, p: Vector2) -> Array:
	var out: Array = []
	var c := _cell(p, 10.0)
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			out.append_array(grid.get(c + Vector2i(dx, dy), []))
	return out


## Mřížka indexů obrysů po 10 m (obálka + `PASS_1`).
static func _ring_grid(rings: Array[PackedVector2Array]) -> Dictionary:
	var grid := {}
	for i in rings.size():
		var box := Rect2(rings[i][0], Vector2.ZERO)
		for p in rings[i]:
			box = box.expand(p)
		box = box.grow(CityMetrics.PASS_1)
		for gx in range(floori(box.position.x / 10.0), floori(box.end.x / 10.0) + 1):
			for gy in range(floori(box.position.y / 10.0), floori(box.end.y / 10.0) + 1):
				(grid.get_or_add(Vector2i(gx, gy), []) as Array).append(i)
	return grid


static func _min_distance(ring: PackedVector2Array, rings: Array[PackedVector2Array], grid: Dictionary) -> float:
	var best := INF
	var seen := {}
	for p in ring:
		for i: int in grid.get(_cell(p, 10.0), []):
			if seen.has(i):
				continue
			seen[i] = true
			best = minf(best, CityLayout.ring_distance(ring, rings[i]))
	return best


## Výplně skulin užších než `PASS_1` (pravidlo 23) jako zeď: stejný vzhled = stejné chování.
static func _add_fillers(plan: Dictionary) -> void:
	for f in CityLayout.gap_fillers(solid_rings(plan), CityMetrics.PASS_1):
		var dir := (f[1] - f[0]).normalized()
		var pad := dir * CityMetrics.WALL_THICKNESS
		(plan["boxes"] as Array).append(segment_box("wall", f[0] - pad, f[1] + pad, {"filler": true}))


## Zátarasy, kde ulice protíná hranici výřezu (pravidlo 25).
static func _add_barricades(plan: Dictionary) -> void:
	var slice: Rect2 = plan["slice"]
	for s: Dictionary in plan["streets"]:
		var pts: PackedVector2Array = s["pts"]
		for k in pts.size() - 1:
			for edge: PackedVector2Array in plan["border"]:
				var hit: Variant = Geometry2D.segment_intersects_segment(pts[k], pts[k + 1], edge[0], edge[1])
				if hit == null:
					continue
				var along := (edge[1] - edge[0]).normalized()
				var half := float(s["w"]) * 0.5 + BARRICADE_OVERHANG
				var p: Vector2 = hit
				# Zátaras stojí těsně uvnitř výřezu, podél hranice.
				var inward := (slice.get_center() - p)
				inward = Vector2(signf(inward.x), 0.0) if absf(along.y) > 0.5 else Vector2(0.0, signf(inward.y))
				var c := p + inward * CityMetrics.BARRICADE_THICKNESS
				(plan["boxes"] as Array).append(segment_box("barricade", c - along * half, c + along * half))


## Okolní město za hranicí do `RING` (pravidlo 27): natočené obdélníky budov bez kolize.
static func _add_ring_buildings(plan: Dictionary, city: Dictionary) -> void:
	var slice: Rect2 = plan["slice"]
	var outer := slice.grow(CityMetrics.RING)
	var built: Array = plan["building_ids"] + plan["edge_ids"]
	for i in CityData.buildings_in_rect(city, outer):
		if built.has(i):
			continue
		var b: Dictionary = city["buildings"][i]
		var ring := CityData.ring_of(b)
		var u := (ring[1] - ring[0]).normalized()
		var v := Vector2(-u.y, u.x)
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p in ring:
			var l := Vector2(p.dot(u), p.dot(v))
			lo = lo.min(l)
			hi = hi.max(l)
		var mid := (lo + hi) * 0.5
		(plan["ring_buildings"] as Array).append({
			"pos": u * mid.x + v * mid.y, "size": hi - lo, "yaw": atan2(-u.y, u.x),
			"height": maxf(1.0, float(b.get("floors", 1))) * CityMetrics.FLOOR_HEIGHT,
		})


## POI (pravidlo 30): křižovatky → corner, branky a vchody → gate, parkoviště, náměstí, park → open.
## Bod musí ležet ve výřezu a aspoň `POI_WALL_CLEAR` od nepřelezitelné překážky.
static func _add_pois(plan: Dictionary, city: Dictionary) -> void:
	var slice: Rect2 = plan["slice"]
	var rings := solid_rings(plan)
	var grid := _ring_grid(rings)
	var raw: Array = []
	var crossings := CityData.pts_of(city.get("crossings", []))
	for p in crossings:
		raw.append([p, "corner"])
	for poi: Dictionary in city.get("pois", []):
		var kind := String(poi["kind"])
		raw.append([CityData.pts_of(poi["pos"])[0], "open" if kind == "amenity" else "gate"])
	for a: Dictionary in plan["areas"]:
		if a["kind"] in ["parking", "square", "park"]:
			raw.append([CityData.centroid(a["ring"]), "open"])
	for item: Array in raw:
		var p: Vector2 = item[0]
		if not slice.grow(-CityMetrics.POI_WALL_CLEAR).has_point(p):
			continue
		var clear := true
		for i: int in grid.get(_cell(p, 10.0), []):
			var r: PackedVector2Array = rings[i]
			if Geometry2D.is_point_in_polygon(p, r) or _point_ring_distance(p, r) < CityMetrics.POI_WALL_CLEAR:
				clear = false
				break
		if clear:
			(plan["pois"] as Array).append({"pos": p, "type": item[1], "zone_id": CityZones.zone_of(slice, p)})


static func _point_ring_distance(p: Vector2, ring: PackedVector2Array) -> float:
	var best := INF
	for k in ring.size():
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, ring[k], ring[(k + 1) % ring.size()])))
	return best


## Start hráče do kroku 5 (pravidlo 12 doplní `SeedReport` trasou): bod na ose ulice (ne pěšiny)
## nejblíž středu výřezu, aspoň 5 m od hranice. Osa je volná, auta stojí u kraje.
static func street_start(plan: Dictionary) -> Vector2:
	var inner: Rect2 = (plan["slice"] as Rect2).grow(-5.0)
	var center := inner.get_center()
	var best := center
	var best_d := INF
	for s: Dictionary in plan["streets"]:
		if s["cls"] == "footway":
			continue
		var pts: PackedVector2Array = s["pts"]
		for k in pts.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(center, pts[k], pts[k + 1])
			if inner.has_point(q) and q.distance_to(center) < best_d:
				best_d = q.distance_to(center)
				best = q
	return best


## Místa zombie pro hraní (pravidlo 32): POI aspoň `ZOMBIE_MIN_DISTANCE` od startu, ze startu
## zakrytá budovou nebo překážkou nad výšku očí; pořadí losuje proud seedu `zombies`.
static func zombie_spots(plan: Dictionary, code: String, count: int) -> Array[Dictionary]:
	var start: Vector2 = plan["start"]
	var blockers: Array[PackedVector2Array] = []
	for b: Dictionary in plan["buildings"]:
		blockers.append(b["ring"])
	for box: Dictionary in plan["boxes"]:
		if box["blocks_view"]:
			blockers.append(box_ring(box))
	var candidates: Array[Dictionary] = []
	for poi: Dictionary in plan["pois"]:
		var p: Vector2 = poi["pos"]
		if p.distance_to(start) >= ZOMBIE_MIN_DISTANCE and not _visible(start, p, blockers):
			candidates.append(poi)
	var rng := CitySeed.rng_for(code, &"zombies")
	var out: Array[Dictionary] = []
	while out.size() < count and not candidates.is_empty():
		var poi: Dictionary = candidates.pop_at(rng.randi_range(0, candidates.size() - 1))
		out.append({"pos": poi["pos"], "zone_id": poi["zone_id"], "yaw": rng.randf_range(-PI, PI)})
	return out


## Vidí bod `a` na bod `b` (úsečka neprotíná žádný obrys)?
static func _visible(a: Vector2, b: Vector2, blockers: Array[PackedVector2Array]) -> bool:
	var box := Rect2(a, Vector2.ZERO).expand(b)
	for ring in blockers:
		var rb := Rect2(ring[0], Vector2.ZERO)
		for p in ring:
			rb = rb.expand(p)
		if not rb.intersects(box, true):
			continue
		for k in ring.size():
			if Geometry2D.segment_intersects_segment(a, b, ring[k], ring[(k + 1) % ring.size()]) != null:
				return false
	return true
