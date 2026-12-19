extends RefCounted
## Kontrola seedu (0.0.4b, docs/design/mesto.md, pravidla 33–38): rastr výřezu po `GRID_CELL`,
## kapsy, trasa start → domov a její druhá varianta, úseky bez úkrytu, mapa otevřenosti.
## Čistá logika nad mřížkou {w, h, cell, origin, cells}; `cells` má FREE / SOLID / VAULT.

const CityMetrics := preload("res://scripts/city/city_metrics.gd")
const CitySeed := preload("res://scripts/city/city_seed.gd")
const CityZones := preload("res://scripts/city/city_zones.gd")
const SpotPicker := preload("res://scripts/world/spot_picker.gd")

## Výchozí laditelné hodnoty (sekce 7); ve hře je drží uzel City jako `tune_*`.
const DEFAULTS: Dictionary = {
	"route_max_gap": 18.0, "route_overlap_max": 0.5, "open_radius": 5.0, "home_min": 200.0, "home_max": 300.0,
}
## Kolik dvojic start–domov se zkusí, než seed přejde na další střed (pravidlo 38).
const MAX_CANDIDATES: int = 10
## Druhá varianta trasy: penalizace buněk do `ROUTE_CORRIDOR` od první (× cena kroku).
const ROUTE_CORRIDOR: float = 5.0
const ROUTE_PENALTY: float = 4.0
## Úkryt (roh budovy, plot, auto) je „po ruce“, když k němu hráč z trasy doběhne do 1 s, m.
const COVER_REACH: float = CityMetrics.SPEED_RUN * 1.0
const COVER_STEP: float = 1.0
## Starty se berou z os ulic po tolika metrech, aspoň `START_BORDER` od hranice výřezu.
const START_STEP: float = 10.0
const START_BORDER: float = 10.0
## Domov se hledá mezi obytnými budovami, které jsou vzdušnou čarou v tomto podílu rozsahu trasy
## (trasa městem je delší než vzdušná čára).
const HOME_AIR_MIN: float = 0.7
const HOME_AIR_MAX: float = 0.95
## Bod před dveřmi domova, m od stěny.
const DOOR_OUTSIDE: float = 1.0

const FREE: int = 0
const SOLID: int = 1
const VAULT: int = 2


## Mřížka z řádků textu (testy): `.` volno, `#` nepřelezitelné, `v` přelezitelné.
static func grid_from_rows(rows: Array[String], cell: float, origin: Vector2 = Vector2.ZERO) -> Dictionary:
	var w := rows[0].length()
	var cells := PackedByteArray()
	cells.resize(w * rows.size())
	for y in rows.size():
		for x in w:
			var ch := rows[y][x]
			cells[y * w + x] = SOLID if ch == "#" else VAULT if ch == "v" else FREE
	return {"w": w, "h": rows.size(), "cell": cell, "origin": origin, "cells": cells}


## Souvislé průchozí oblasti (4-sousednost). Vrací {labels (-1 = nepřelezitelné), sizes (počty buněk)}.
static func components(grid: Dictionary) -> Dictionary:
	var w: int = grid["w"]
	var h: int = grid["h"]
	var cells: PackedByteArray = grid["cells"]
	var labels := PackedInt32Array()
	labels.resize(w * h)
	labels.fill(-2)
	var sizes := PackedInt32Array()
	var stack := PackedInt32Array()
	for i in w * h:
		if cells[i] == SOLID:
			labels[i] = -1
	for i in w * h:
		if labels[i] != -2:
			continue
		var label := sizes.size()
		var count := 0
		labels[i] = label
		stack.append(i)
		while not stack.is_empty():
			var c := stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			count += 1
			var cx := c % w
			if cx > 0 and labels[c - 1] == -2:
				labels[c - 1] = label
				stack.append(c - 1)
			if cx < w - 1 and labels[c + 1] == -2:
				labels[c + 1] = label
				stack.append(c + 1)
			if c >= w and labels[c - w] == -2:
				labels[c - w] = label
				stack.append(c - w)
			if c < w * (h - 1) and labels[c + w] == -2:
				labels[c + w] = label
				stack.append(c + w)
		sizes.append(count)
	return {"labels": labels, "sizes": sizes}


## Plochy (m²) uzavřených průchozích oblastí větších než `max_area`, které nejsou spojené
## s největší oblastí (pravidlo 34). Prázdné pole = výřez je průchozí.
static func pockets(grid: Dictionary, max_area: float, comps: Dictionary = {}) -> Array[float]:
	if comps.is_empty():
		comps = components(grid)
	var sizes: PackedInt32Array = comps["sizes"]
	var main := 0
	for i in sizes.size():
		if sizes[i] > sizes[main]:
			main = i
	var cell_area: float = float(grid["cell"]) * float(grid["cell"])
	var out: Array[float] = []
	for i in sizes.size():
		var area := sizes[i] * cell_area
		if i != main and area > max_area:
			out.append(area)
	return out


static func cell_of(grid: Dictionary, p: Vector2) -> Vector2i:
	var c: float = grid["cell"]
	var o: Vector2 = grid["origin"]
	return Vector2i(floori((p.x - o.x) / c), floori((p.y - o.y) / c))


static func cell_center(grid: Dictionary, c: Vector2i) -> Vector2:
	var s: float = grid["cell"]
	return (grid["origin"] as Vector2) + (Vector2(c) + Vector2(0.5, 0.5)) * s


static func in_grid(grid: Dictionary, c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < int(grid["w"]) and c.y < int(grid["h"])


## A* nad mřížkou (souřadnice v buňkách, diagonála jen bez rohu překážky). Nepřelezitelné buňky
## se zapisují po souvislých bězích v řádku.
static func make_astar(grid: Dictionary) -> AStarGrid2D:
	var w: int = grid["w"]
	var h: int = grid["h"]
	var cells: PackedByteArray = grid["cells"]
	var astar := AStarGrid2D.new()
	astar.region = Rect2i(0, 0, w, h)
	astar.cell_size = Vector2.ONE
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	for y in h:
		var x := 0
		while x < w:
			if cells[y * w + x] != SOLID:
				x += 1
				continue
			var x0 := x
			while x < w and cells[y * w + x] == SOLID:
				x += 1
			astar.fill_solid_region(Rect2i(x0, y, x - x0, 1))
	return astar


## Trasa mezi dvěma body světa jako středy buněk; prázdná, když neexistuje.
static func find_route(astar: AStarGrid2D, grid: Dictionary, from: Vector2, to: Vector2) -> PackedVector2Array:
	var a := cell_of(grid, from)
	var b := cell_of(grid, to)
	var out := PackedVector2Array()
	if not in_grid(grid, a) or not in_grid(grid, b) or astar.is_point_solid(a) or astar.is_point_solid(b):
		return out
	for c: Vector2i in astar.get_id_path(a, b):
		out.append(cell_center(grid, c))
	return out


static func path_length(pts: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i - 1].distance_to(pts[i])
	return total


## Maska buněk do `radius` od bodů trasy.
static func route_mask(grid: Dictionary, pts: PackedVector2Array, radius: float) -> PackedByteArray:
	var w: int = grid["w"]
	var h: int = grid["h"]
	var s: float = grid["cell"]
	var o: Vector2 = grid["origin"]
	var mask := PackedByteArray()
	mask.resize(w * h)
	var r2 := radius * radius + 0.0001
	# Po řádcích: v řádku leží středy buněk do poloměru v jednom souvislém úseku.
	for p in pts:
		var y0 := maxi(0, ceili((p.y - radius - o.y) / s - 0.5))
		var y1 := mini(h - 1, floori((p.y + radius - o.y) / s - 0.5))
		for y in range(y0, y1 + 1):
			var dy := o.y + (y + 0.5) * s - p.y
			var rest := r2 - dy * dy
			if rest < 0.0:
				continue
			var half := sqrt(rest)
			var x0 := maxi(0, ceili((p.x - half - o.x) / s - 0.5))
			var x1 := mini(w - 1, floori((p.x + half - o.x) / s - 0.5))
			var row := y * w
			for x in range(x0, x1 + 1):
				mask[row + x] = 1
	return mask


## Podíl délky trasy `second`, který vede do `corridor` od trasy `first` (pravidlo 35).
static func overlap(grid: Dictionary, first: PackedVector2Array, second: PackedVector2Array, corridor: float) -> float:
	var total := path_length(second)
	if total <= 0.0:
		return 1.0
	var mask := route_mask(grid, first, corridor)
	var w: int = grid["w"]
	var shared := 0.0
	for i in range(1, second.size()):
		var c := cell_of(grid, (second[i - 1] + second[i]) * 0.5)
		if mask[c.y * w + c.x] == 1:
			shared += second[i - 1].distance_to(second[i])
	return shared / total


## Trasa a druhá varianta: druhá se hledá s penalizací `penalty` (násobek ceny) buněk do `corridor`
## od první. Vrací [první, druhá]; když trasa neexistuje, obě prázdné.
static func two_routes(grid: Dictionary, from: Vector2, to: Vector2, corridor: float, penalty: float,
		astar: AStarGrid2D = null) -> Array[PackedVector2Array]:
	if astar == null:
		astar = make_astar(grid)
	var first := find_route(astar, grid, from, to)
	if first.is_empty():
		return [first, PackedVector2Array()]
	var mask := route_mask(grid, first, corridor)
	var w: int = grid["w"]
	for i in mask.size():
		if mask[i] == 1:
			astar.set_point_weight_scale(Vector2i(i % w, i / w), penalty)
	var second := find_route(astar, grid, from, to)
	for i in mask.size():
		if mask[i] == 1:
			astar.set_point_weight_scale(Vector2i(i % w, i / w), 1.0)
	return [first, second]


const OPEN_SOLID: int = -1
const OPEN_TIGHT: int = 0
const OPEN_MID: int = 1
const OPEN_WIDE: int = 2


## Vzdálenost (m) od každé buňky k hraně nejbližší nepřelezitelné buňky (chamfer 1 / √2, dva
## průchody). Přelezitelné buňky a okolí mřížky překážkou nejsou; bez překážky INF.
static func distance_field(grid: Dictionary) -> PackedFloat32Array:
	var w: int = grid["w"]
	var h: int = grid["h"]
	var s: float = grid["cell"]
	var d1 := s
	var d2 := s * sqrt(2.0)
	var cells: PackedByteArray = grid["cells"]
	var dist := PackedFloat32Array()
	dist.resize(w * h)
	for i in w * h:
		dist[i] = 0.0 if cells[i] == SOLID else INF
	for y in h:
		for x in w:
			var i := y * w + x
			var v := dist[i]
			if v == 0.0:
				continue
			if x > 0:
				v = minf(v, dist[i - 1] + d1)
			if y > 0:
				v = minf(v, dist[i - w] + d1)
				if x > 0:
					v = minf(v, dist[i - w - 1] + d2)
				if x < w - 1:
					v = minf(v, dist[i - w + 1] + d2)
			dist[i] = v
	for y in range(h - 1, -1, -1):
		for x in range(w - 1, -1, -1):
			var i := y * w + x
			var v := dist[i]
			if v == 0.0:
				continue
			if x < w - 1:
				v = minf(v, dist[i + 1] + d1)
			if y < h - 1:
				v = minf(v, dist[i + w] + d1)
				if x < w - 1:
					v = minf(v, dist[i + w + 1] + d2)
				if x > 0:
					v = minf(v, dist[i + w - 1] + d2)
			dist[i] = v
	# Ze středu buňky na hranu překážky.
	for i in w * h:
		if dist[i] > 0.0:
			dist[i] -= s * 0.5
	return dist


## Třída otevřenosti každé buňky (pravidlo 37): těsné < `tight`, otevřené > `open_radius`.
static func openness(grid: Dictionary, dist: PackedFloat32Array, tight: float, open_radius: float) -> PackedInt32Array:
	var cells: PackedByteArray = grid["cells"]
	var out := PackedInt32Array()
	out.resize(dist.size())
	for i in dist.size():
		var c := OPEN_SOLID if cells[i] == SOLID else OPEN_TIGHT if dist[i] < tight \
			else OPEN_WIDE if dist[i] > open_radius else OPEN_MID
		out[i] = c
	return out


## Podíly těsné / střední / otevřené mezi průchozími buňkami (volitelně jen v masce).
static func openness_shares(classes: PackedInt32Array, mask: PackedByteArray = PackedByteArray()) -> Dictionary:
	var counts := [0, 0, 0]
	for i in classes.size():
		var c := classes[i]
		if c == OPEN_SOLID or (not mask.is_empty() and mask[i] == 0):
			continue
		counts[c] += 1
	var total := maxf(1.0, float(counts[0] + counts[1] + counts[2]))
	return {"tight": counts[0] / total, "mid": counts[1] / total, "open": counts[2] / total}


## Délky úseků trasy (m) mezi dvěma krytými body (nebo koncem trasy), kde žádný bod uvnitř není
## v masce úkrytu (pravidlo 36). Kroky do krytého bodu a z něj se počítají do úseku.
static func cover_gaps(grid: Dictionary, route: PackedVector2Array, cover: PackedByteArray) -> Array[float]:
	var w: int = grid["w"]
	var out: Array[float] = []
	var run := 0.0
	var uncovered := false
	for i in route.size():
		var c := cell_of(grid, route[i])
		var covered := cover[c.y * w + c.x] == 1
		if i > 0:
			run += route[i - 1].distance_to(route[i])
		if not covered:
			uncovered = true
			continue
		if uncovered:
			out.append(run)
		uncovered = false
		run = 0.0
	if uncovered:
		out.append(run)
	return out


## Tenké kvádry (ploty, zdi) se do rastru kreslí aspoň takhle tlusté (× buňka), aby šikmá
## stěna nepropustila trasu mezi středy buněk.
const MIN_RASTER_THICKNESS: float = 1.5


## Rastr výřezu plánu po `cell` (pravidlo 34): budovy a nepřelezitelné kvádry SOLID,
## přelezitelné VAULT. Buňka patří tvaru, když v něm leží její střed. `owner` u buňky drží
## index budovy v `plan.buildings`, nebo `buildings.size() + index kvádru` v `plan.boxes`, jinak -1.
static func rasterize(plan: Dictionary, cell: float) -> Dictionary:
	const CityPlan := preload("res://scripts/city/city_plan.gd")
	var slice: Rect2 = plan["slice"]
	var w := ceili(slice.size.x / cell - 0.001)
	var h := ceili(slice.size.y / cell - 0.001)
	var cells := PackedByteArray()
	cells.resize(w * h)
	var owner := PackedInt32Array()
	owner.resize(w * h)
	owner.fill(-1)
	var grid := {"w": w, "h": h, "cell": cell, "origin": slice.position}
	var boxes: Array = plan["boxes"]
	var nb := (plan["buildings"] as Array).size()
	for pass_solid in [false, true]:
		for j in boxes.size():
			var box: Dictionary = boxes[j]
			if bool(box["vaultable"]) == pass_solid:
				continue
			var fat := box.duplicate()
			fat["thickness"] = maxf(float(box["thickness"]), cell * MIN_RASTER_THICKNESS)
			var value := VAULT if box["vaultable"] else SOLID
			for span in polygon_spans(grid, CityPlan.box_ring(fat)):
				for x in range(span.y, span.z + 1):
					cells[span.x * w + x] = value
					owner[span.x * w + x] = nb + j
	var i := 0
	for b: Dictionary in plan["buildings"]:
		for span in polygon_spans(grid, b["ring"]):
			for x in range(span.y, span.z + 1):
				cells[span.x * w + x] = SOLID
				owner[span.x * w + x] = i
		i += 1
	grid["cells"] = cells
	grid["owner"] = owner
	return grid


## Řádkové úseky buněk, jejichž střed leží v mnohoúhelníku: Vector3i(řádek, x od, x do).
static func polygon_spans(grid: Dictionary, ring: PackedVector2Array) -> Array[Vector3i]:
	var w: int = grid["w"]
	var h: int = grid["h"]
	var s: float = grid["cell"]
	var o: Vector2 = grid["origin"]
	var out: Array[Vector3i] = []
	var lo_y := INF
	var hi_y := -INF
	for p in ring:
		lo_y = minf(lo_y, p.y)
		hi_y = maxf(hi_y, p.y)
	var y0 := maxi(0, floori((lo_y - o.y) / s - 0.5))
	var y1 := mini(h - 1, ceili((hi_y - o.y) / s - 0.5))
	var n := ring.size()
	for y in range(y0, y1 + 1):
		var yc := o.y + (y + 0.5) * s
		var xs: Array[float] = []
		for k in n:
			var a := ring[k]
			var b := ring[(k + 1) % n]
			if (a.y <= yc) != (b.y <= yc):
				xs.append(a.x + (yc - a.y) / (b.y - a.y) * (b.x - a.x))
		xs.sort()
		for k in range(0, xs.size() - 1, 2):
			var x0 := maxi(0, ceili((xs[k] - o.x) / s - 0.5))
			var x1 := mini(w - 1, ceili((xs[k + 1] - o.x) / s - 0.5) - 1)
			if x1 >= x0:
				out.append(Vector3i(y, x0, x1))
	return out


# --- Výběr startu, domova a tras (pravidla 12, 32, 35, 36, 38) ----------------------

## Rastr, kapsy a A* pro plán (sdílí `place`, `check` a ladicí vrstvy). Kapsy, které jde
## otevřít (zeď, živý plot nebo auto na hranici), plán otevře a rastr se spočítá znovu.
static func prepare(plan: Dictionary) -> Dictionary:
	var grid := rasterize(plan, CityMetrics.GRID_CELL)
	var comps := components(grid)
	var found := classify_pockets(plan, grid, comps, CityMetrics.MAX_POCKET)
	var opened := open_pockets(plan, found)
	if opened > 0:
		grid = rasterize(plan, CityMetrics.GRID_CELL)
		comps = components(grid)
		found = classify_pockets(plan, grid, comps, CityMetrics.MAX_POCKET)
	return {"grid": grid, "comps": comps, "pockets": found, "opened": opened, "astar": make_astar(grid)}


## Kapsy (průchozí oblasti nad `max_area` bez spojení s největší) s druhem:
## `edge` (sahá na hranici výřezu nebo k zátarasu, je „za karanténou“), `yard` (ohraničená jen
## budovami a výplněmi skulin mezi nimi, dvůr nevypadá přístupně), `closed` (ohraničená i zdí,
## živým plotem nebo autem, vypadá přístupně, pravidlo 34). {area, kind, owners}.
static func classify_pockets(plan: Dictionary, grid: Dictionary, comps: Dictionary, max_area: float) -> Array[Dictionary]:
	var w: int = grid["w"]
	var h: int = grid["h"]
	var labels: PackedInt32Array = comps["labels"]
	var sizes: PackedInt32Array = comps["sizes"]
	var owner: PackedInt32Array = grid["owner"]
	var cell_area: float = float(grid["cell"]) * float(grid["cell"])
	var main := 0
	for i in sizes.size():
		if sizes[i] > sizes[main]:
			main = i
	var info := {}
	for i in sizes.size():
		if i != main and sizes[i] * cell_area > max_area:
			info[i] = {"area": sizes[i] * cell_area, "edge": false, "owners": {}}
	if info.is_empty():
		return []
	for y in h:
		for x in w:
			var i := y * w + x
			var l := labels[i]
			if l < 0 or not info.has(l):
				continue
			var item: Dictionary = info[l]
			if x == 0 or y == 0 or x == w - 1 or y == h - 1:
				item["edge"] = true
			for n in [i - 1, i + 1, i - w, i + w]:
				if n >= 0 and n < w * h and labels[n] == -1:
					(item["owners"] as Dictionary)[owner[n]] = true
	var nb := (plan["buildings"] as Array).size()
	var boxes: Array = plan["boxes"]
	var out: Array[Dictionary] = []
	for l: int in info:
		var item: Dictionary = info[l]
		var kind := "yard"
		for o: int in item["owners"]:
			if o < nb:
				continue
			var box: Dictionary = boxes[o - nb]
			if box["kind"] == &"barricade":
				item["edge"] = true
			elif not box.get("filler", false):
				kind = "closed"
		if item["edge"]:
			kind = "edge"
		out.append({"area": item["area"], "kind": kind, "owners": PackedInt32Array((item["owners"] as Dictionary).keys())})
	return out


## Otevře kapsy druhu `closed`: zeď nebo živý plot na jejich hranici se změní na plot (stejný
## vzhled = stejné chování), auto zmizí. Vrací počet změněných kvádrů.
static func open_pockets(plan: Dictionary, found: Array[Dictionary]) -> int:
	const CityPlan := preload("res://scripts/city/city_plan.gd")
	var nb := (plan["buildings"] as Array).size()
	var boxes: Array = plan["boxes"]
	var remove := {}
	var changed := 0
	for p: Dictionary in found:
		if p["kind"] != "closed":
			continue
		for o in p["owners"]:
			if o < nb or remove.has(o - nb):
				continue
			var box: Dictionary = boxes[o - nb]
			if box.get("filler", false) or box["kind"] == &"barricade" or box["vaultable"]:
				continue
			if box["kind"] == &"car":
				remove[o - nb] = true
			else:
				var half := (box["dir"] as Vector2) * float(box["length"]) * 0.5
				boxes[o - nb] = CityPlan.segment_box("fence", (box["pos"] as Vector2) - half, (box["pos"] as Vector2) + half)
			changed += 1
	if not remove.is_empty():
		var kept: Array = []
		for j in boxes.size():
			if not remove.has(j):
				kept.append(boxes[j])
		plan["boxes"] = kept
	return changed


## Vybere start, domov a dvě varianty trasy, zapíše je do plánu (`start`, `home`, `home_id`,
## `routes`) a přepočítá místa zombie (jen dosažitelná). Vrací report trasy {ok, reason, length,
## length2, overlap, gaps, long_gaps, longest_gap, tried}. Když žádná dvojice neprojde, plán
## zůstane s náhradním startem a report má ok = false.
static func place(plan: Dictionary, code: String, params: Dictionary, ctx: Dictionary = {}) -> Dictionary:
	if ctx.is_empty():
		ctx = prepare(plan)
	var grid: Dictionary = ctx["grid"]
	var astar: AStarGrid2D = ctx["astar"]
	var slice: Rect2 = plan["slice"]
	var p := DEFAULTS.duplicate()
	p.merge(params, true)
	var starts := _start_candidates(plan, grid)
	var homes := _home_candidates(plan, grid)
	var rng_start := CitySeed.rng_for(code, &"start")
	var rng_home := CitySeed.rng_for(code, &"home")
	_shuffle(starts, rng_start)
	var cover := route_mask(grid, cover_points(plan), COVER_REACH)
	var report := {"ok": false, "reason": "žádný start na ulici" if starts.is_empty() else "žádný domov", "tried": 0}
	var tried := 0
	var si := 0
	while tried < MAX_CANDIDATES and si < starts.size():
		var start: Vector2 = starts[si]
		si += 1
		var zone := CityZones.zone_of(slice, start)
		var fit: Array = homes.filter(func(h: Dictionary) -> bool:
			var air := (h["pos"] as Vector2).distance_to(start)
			return h["zone"] != zone and air >= float(p["home_min"]) * HOME_AIR_MIN \
				and air <= float(p["home_max"]) * HOME_AIR_MAX)
		if fit.is_empty():
			continue
		tried += 1
		var home: Dictionary = fit[rng_home.randi_range(0, fit.size() - 1)]
		var routes := two_routes(grid, start, home["pos"], ROUTE_CORRIDOR, ROUTE_PENALTY, astar)
		var r := _route_report(grid, routes, cover, p)
		r["tried"] = tried
		report = r
		if not r["ok"]:
			continue
		plan["start"] = start
		plan["home"] = home["pos"]
		plan["home_id"] = home["id"]
		plan["routes"] = [routes[0], routes[1]]
		break
	report["tried"] = tried
	if report["ok"]:
		plan["zombies"] = _reachable_zombies(plan, code, (plan["zombies"] as Array).size(), grid, astar)
	return report


## Posoudí dvojici tras podle pravidel 35 a 36.
static func _route_report(grid: Dictionary, routes: Array[PackedVector2Array], cover: PackedByteArray,
		p: Dictionary) -> Dictionary:
	var first := routes[0]
	if first.is_empty():
		return {"ok": false, "reason": "trasa neexistuje"}
	var length := path_length(first)
	var gaps := cover_gaps(grid, first, cover)
	var long_gaps := gaps.filter(func(g: float) -> bool: return g > float(p["route_max_gap"])).size()
	var r := {
		"ok": false, "reason": "", "length": length, "length2": path_length(routes[1]),
		"overlap": overlap(grid, first, routes[1], ROUTE_CORRIDOR), "gaps": gaps, "long_gaps": long_gaps,
		"longest_gap": gaps.max() if not gaps.is_empty() else 0.0,
	}
	if length < float(p["home_min"]) or length > float(p["home_max"]):
		r["reason"] = "trasa %.0f m mimo %.0f–%.0f" % [length, p["home_min"], p["home_max"]]
	elif routes[1].is_empty() or float(r["overlap"]) > float(p["route_overlap_max"]):
		r["reason"] = "varianta sdílí %.0f %%" % (float(r["overlap"]) * 100.0)
	elif long_gaps > 1:
		r["reason"] = "%d úseky bez úkrytu nad %.0f m" % [long_gaps, p["route_max_gap"]]
	else:
		r["ok"] = true
	return r


## Body na osách ulic (ne pěšin) po `START_STEP`, uvnitř výřezu, na průchozí buňce.
static func _start_candidates(plan: Dictionary, grid: Dictionary) -> Array:
	var inner: Rect2 = (plan["slice"] as Rect2).grow(-START_BORDER)
	var cells: PackedByteArray = grid["cells"]
	var w: int = grid["w"]
	var out: Array = []
	for s: Dictionary in plan["streets"]:
		if s["cls"] == "footway":
			continue
		var pts: PackedVector2Array = s["pts"]
		for k in pts.size() - 1:
			var length := pts[k].distance_to(pts[k + 1])
			var t := 0.0
			while t <= length:
				var q := pts[k].lerp(pts[k + 1], t / maxf(length, 0.001))
				var c := cell_of(grid, q)
				if inner.has_point(q) and cells[c.y * w + c.x] == FREE:
					out.append(q)
				t += START_STEP
	return out


## Obytné budovy výřezu (ne okrajové) s bodem před dveřmi na průchozí buňce.
static func _home_candidates(plan: Dictionary, grid: Dictionary) -> Array:
	const CityPlan := preload("res://scripts/city/city_plan.gd")
	var slice: Rect2 = plan["slice"]
	var cells: PackedByteArray = grid["cells"]
	var w: int = grid["w"]
	var out: Array = []
	for b: Dictionary in plan["buildings"]:
		if b["edge"] or not CityPlan.DWELLING_TYPES.has(b["type"]):
			continue
		for door: Array in b["doors"]:
			var found := false
			for side in [1.0, -1.0]:
				var q: Vector2 = door[0] + (door[1] as Vector2) * DOOR_OUTSIDE * side
				var c := cell_of(grid, q)
				if in_grid(grid, c) and cells[c.y * w + c.x] != SOLID:
					out.append({"id": b["id"], "pos": q, "zone": CityZones.zone_of(slice, q)})
					found = true
					break
			if found:
				break
	return out


## Fisher–Yates se zadaným generátorem (deterministické pořadí).
static func _shuffle(items: Array, rng: RandomNumberGenerator) -> void:
	for i in range(items.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = items[i]
		items[i] = items[j]
		items[j] = tmp


## Body „po ruce“ pro útěk (pravidlo 36): rohy budov a body po `COVER_STEP` podél plotů,
## branek a aut (přeskočit nebo obíhat jde kdekoli podél nich, ne jen na konci).
static func cover_points(plan: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	for b: Dictionary in plan["buildings"]:
		out.append_array(b["ring"])
	for box: Dictionary in plan["boxes"]:
		if not (box["vaultable"] or box["kind"] == &"car"):
			continue
		var d: Vector2 = box["dir"]
		var half := float(box["length"]) * 0.5
		var t := -half
		while t < half:
			out.append((box["pos"] as Vector2) + d * t)
			t += COVER_STEP
		out.append((box["pos"] as Vector2) + d * half)
	return out


## Místa zombie (pravidlo 32) jen z POI, kam ze startu vede cesta. Vzdušná čára ≥ 30 m už
## zaručuje ≥ 30 m po trase.
static func _reachable_zombies(plan: Dictionary, code: String, count: int, grid: Dictionary,
		astar: AStarGrid2D) -> Array[Dictionary]:
	const CityPlan := preload("res://scripts/city/city_plan.gd")
	var out: Array[Dictionary] = []
	for spot in CityPlan.zombie_spots(plan, code, 1 << 20):
		if out.size() >= count:
			break
		if not find_route(astar, grid, plan["start"], spot["pos"]).is_empty():
			out.append(spot)
	return out


# --- Celý report seedu (pravidlo 33) ---------------------------------------------------

## Report seedu: počty budov, start, domov, trasy, kapsy, otevřenost a verdikt OK / FAIL s důvodem.
## Do `ctx` uloží rastr, A*, vzdálenosti a třídy otevřenosti (vrstvy F3, náhled seedu).
static func check(plan: Dictionary, code: String, params: Dictionary, ctx: Dictionary = {}) -> Dictionary:
	const CityPlan := preload("res://scripts/city/city_plan.gd")
	if not ctx.has("grid"):
		ctx.merge(prepare(plan), true)
	var p := DEFAULTS.duplicate()
	p.merge(params, true)
	var grid: Dictionary = ctx["grid"]
	var report := place(plan, code, p, ctx)
	var holes: Array[float] = []
	for p_item: Dictionary in ctx["pockets"]:
		if p_item["kind"] == "closed":
			holes.append(float(p_item["area"]))
	var dist := distance_field(grid)
	var classes := openness(grid, dist, CityMetrics.PASS_1, float(p["open_radius"]))
	ctx["classes"] = classes
	var route_cells := PackedByteArray()
	if report["ok"]:
		route_cells = route_mask(grid, (plan["routes"] as Array)[0], float(grid["cell"]) * 0.5)
	var dwellings := 0
	var count := 0
	for b: Dictionary in plan["buildings"]:
		if not b["edge"]:
			count += 1
			if CityPlan.DWELLING_TYPES.has(b["type"]):
				dwellings += 1
	report["seed"] = code
	report["center"] = plan["center"]
	report["buildings"] = count
	report["dwellings"] = dwellings
	report["start"] = plan["start"]
	report["home"] = plan.get("home", null)
	report["pockets"] = holes
	report["yards"] = (ctx["pockets"] as Array).filter(func(q: Dictionary) -> bool: return q["kind"] != "closed").size()
	report["opened"] = ctx["opened"]
	report["openness"] = {"slice": openness_shares(classes),
		"route": openness_shares(classes, route_cells) if report["ok"] else {"tight": 0.0, "mid": 0.0, "open": 0.0}}
	if not holes.is_empty():
		report["ok"] = false
		report["reason"] = "kapsa %.0f m² bez spojení" % holes.max()
	report["verdict"] = "OK" if report["ok"] else "FAIL"
	return report


## Kolik středů seed zkusí, než to vzdá (pravidlo 38).
const MAX_CENTER_ATTEMPTS: int = 20


## Plán pro seed: střed ze seznamu (jen OK středy), výběr startu a domova; když neprojde,
## další střed podle `CitySeed.center_index(code, n, attempt)`. Vrací {plan, report, ctx, attempt};
## při úplném neúspěchu poslední plán s náhradním startem (hra jde dál, report to řekne).
static func resolve(city: Dictionary, centers: PackedVector2Array, code: String, params: Dictionary,
		max_attempts: int = MAX_CENTER_ATTEMPTS) -> Dictionary:
	const CityPlan := preload("res://scripts/city/city_plan.gd")
	var out := {}
	for attempt in max_attempts:
		var center := centers[CitySeed.center_index(code, centers.size(), attempt)] if not centers.is_empty() else Vector2.ZERO
		var plan := CityPlan.make(city, code, center, CityMetrics.SLICE_SIZE, params)
		var ctx := prepare(plan)
		var report := place(plan, code, params, ctx)
		out = {"plan": plan, "report": report, "ctx": ctx, "attempt": attempt}
		if report["ok"]:
			break
	return out


# --- Náhled seedu pro tools/level_plan.py (pravidla 40, 41) -----------------------------

## Buňka vrstvy otevřenosti v náhledu, m (stejně jako heatmapa, pravidlo 42).
const OVERLAY_CELL: float = 2.0
const OPEN_COLORS: Dictionary = {"0": "#d9534f", "1": "#f0c36d", "2": "#7fbf7f"}


## Mřížka tříd zmenšená `factor`× (řádky hodnot): nejčastější průchozí třída (při shodě
## těsnější), buňka celá z překážek OPEN_SOLID.
static func downsample(classes: PackedInt32Array, w: int, h: int, factor: int) -> Array:
	var rows: Array = []
	for y in range(0, h, factor):
		var row: Array = []
		for x in range(0, w, factor):
			var counts := [0, 0, 0]
			for dy in factor:
				for dx in factor:
					if x + dx < w and y + dy < h:
						var c := classes[(y + dy) * w + x + dx]
						if c >= 0:
							counts[c] += 1
			var best := OPEN_SOLID
			var best_n := 0
			for c in 3:
				if counts[c] > best_n:
					best = c
					best_n = counts[c]
			row.append(best)
		rows.append(row)
	return rows


static func _rel(p: Vector2, center: Vector2) -> Array:
	return [snappedf(p.x - center.x, 0.01), snappedf(p.y - center.y, 0.01)]


static func _rel_ring(ring: PackedVector2Array, center: Vector2) -> Array:
	var out: Array = []
	for p in ring:
		out.append(_rel(p, center))
	return out


## Plán úrovně `docs/levels/seed_<SEED>.json` (formát `tools/level_plan.py`, souřadnice od středu
## výřezu): zóny, budovy, překážky, start, domov, trasy, zombie a vrstva otevřenosti.
static func level_plan(plan: Dictionary, report: Dictionary, ctx: Dictionary, city_name: String) -> Dictionary:
	const CityPlan := preload("res://scripts/city/city_plan.gd")
	var slice: Rect2 = plan["slice"]
	var c := slice.get_center()
	var code := String(plan["seed"])
	var zones: Array = []
	for z: Dictionary in plan["zones"]:
		var poly: Array = z["polygon"]
		var p0 := Vector2(float(poly[0][0]), float(poly[0][1]))
		var p2 := Vector2(float(poly[2][0]), float(poly[2][1]))
		zones.append({"id": String(z["id"]), "name": String(z["id"]),
			"rect": [p0.x - c.x, p0.y - c.y, p2.x - p0.x, p2.y - p0.y]})
	var buildings: Array = []
	for b: Dictionary in plan["buildings"]:
		var item := {"id": "b%d" % int(b["id"]), "name": String(b["name"]) if b["name"] != "" else String(b["type"]),
			"ring": _rel_ring(b["ring"], c), "access": "inaccessible"}
		if plan.get("home_id", -1) == b["id"]:
			item["access"] = "open"
			item["label"] = "domov"
		buildings.append(item)
	var obstacles: Array = []
	var k := 0
	for box: Dictionary in plan["boxes"]:
		k += 1
		var ring := CityPlan.box_ring(box)
		if not Array(ring).any(func(q: Vector2) -> bool: return slice.has_point(q)):
			continue  # zátaras těsně za okrajem výřezu, v náhledu by ležel mimo plochu
		obstacles.append({"id": "o%d" % k, "name": String(box["kind"]), "ring": _rel_ring(ring, c),
			"height": snappedf(float(box["height"]), 0.01), "vaultable": bool(box["vaultable"])})
	var routes: Array = []
	var colors := ["#1f5fd0", "#9a3fc0"]
	var names := ["trasa", "varianta"]
	var i := 0
	for r: PackedVector2Array in plan.get("routes", []):
		routes.append({"name": names[i], "color": colors[i], "pts": _rel_ring(_thin(r), c)})
		i += 1
	var markers: Array = []
	if plan.has("home"):
		markers.append({"id": "domov", "at": _rel(plan["home"], c), "note": "domov"})
	var zi := 0
	for z: Dictionary in plan["zombies"]:
		zi += 1
		markers.append({"id": "zombie%d" % zi, "at": _rel(z["pos"], c), "note": "zombie"})
	# Levné okolí (zivy_svet D): stejná místa, která do pilotního města postaví SpotPicker.
	var picks: Dictionary = SpotPicker.pick(plan)
	var ai := 0
	for a: Dictionary in picks["alarm"]:
		ai += 1
		markers.append({"id": "alarm%d" % ai, "at": _rel(a["pos"], c), "note": "alarm auta"})
	ai = 0
	for d: Dictionary in picks["dog"]:
		ai += 1
		markers.append({"id": "pes%d" % ai, "at": _rel(d["pos"], c), "note": "pes"})
	var grid: Dictionary = ctx["grid"]
	var factor := roundi(OVERLAY_CELL / float(grid["cell"]))
	var overlays: Array = []
	if ctx.has("classes"):
		overlays.append({"name": "otevřenost", "cell": OVERLAY_CELL, "origin": [-slice.size.x * 0.5, -slice.size.y * 0.5],
			"values": downsample(ctx["classes"], grid["w"], grid["h"], factor), "colors": OPEN_COLORS,
			"labels": {"0": "těsné < 1,2 m", "1": "střední", "2": "otevřené"}})
	var o: Dictionary = report.get("openness", {}).get("route", {})
	return {
		"name": "seed_" + code, "generated": true,
		"title": "Seed %s · %s · střed (%.0f, %.0f)" % [code, city_name, c.x, c.y],
		"note": "%s%s. Trasa %.0f m, varianta %.0f m (sdílí %.0f %%), nejdelší úsek bez úkrytu %.0f m. Otevřenost trasy: těsné %.0f %%, otevřené %.0f %%. Vygenerováno SeedReport (tests/city_scan.gd)." % [
			report.get("verdict", "?"), (", " + String(report["reason"])) if report.get("reason", "") != "" else "", float(report.get("length", 0.0)),
			float(report.get("length2", 0.0)), float(report.get("overlap", 0.0)) * 100.0,
			float(report.get("longest_gap", 0.0)), float(o.get("tight", 0.0)) * 100.0, float(o.get("open", 0.0)) * 100.0],
		"city": city_name, "seed": code, "center": [c.x, c.y],
		"size": [slice.size.x, slice.size.y], "zones": zones, "buildings": buildings, "obstacles": obstacles,
		"routes": routes, "markers": markers, "player_start": {"at": _rel(plan["start"], c)}, "overlays": overlays,
	}


## Trasa po buňkách zředěná na body se změnou směru (menší JSON).
static func _thin(r: PackedVector2Array) -> PackedVector2Array:
	if r.size() < 3:
		return r
	var out := PackedVector2Array([r[0]])
	for i in range(1, r.size() - 1):
		if not (r[i] - r[i - 1]).is_equal_approx(r[i + 1] - r[i]):
			out.append(r[i])
	out.append(r[r.size() - 1])
	return out
