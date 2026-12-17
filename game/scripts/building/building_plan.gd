extends RefCounted
## Plán budovy (Interiéry 1–16): z půdorysu, počtu pater, dveří z města, typu a seedu vznikne
## dispozice (obdélníky, místnosti, chodby, haly, schodiště, dveře, okna, zdi) v lokálním rámu
## nejmenšího opsaného obdélníku. Čistá logika bez scény, deterministická (co-op).
##
## Rám: `world = origin + u * local.x + v * local.y`, souřadnice 2D jsou Godot (x, z). Vše leží na
## rastru `CELL` (0,5 m); obdélníky v buňkách jsou `Rect2i`, v metrech `Rect2`.
## Jedna dispozice platí pro všechna patra (pravidlo 12), vstupní dveře jen v přízemí.

const DoorLogic := preload("res://scripts/building/door_logic.gd")

const CELL: float = 0.5
const DOOR_W: float = 1.0
const DOOR_H: float = 2.1
const CORNER: float = 0.5
const FLOOR_H: float = 3.0
const WINDOW_W: float = 1.0
## Pravidlo 10: do budovy se vejde obdélník aspoň 2 × 2 m, jinak je kulisa.
const MIN_ENTER_SIDE: float = 2.0
const STAIR_W: float = 2.4
const LANE_W: float = 1.2
const LANDING_MIN: float = 1.0
const STAIR_MIN_LEN: float = 4.5

enum RoomKind { ROOM, CORRIDOR, HALL, STAIRS }
## Druh úseku zdi: vnější (1+2+8), vnitřní příčka (1+2), u plné hmoty (1+2).
enum WallKind { EXTERIOR, INNER, SOLID }

const GARAGE_TYPES: PackedStringArray = ["garaz_vedlejsi"]
const HALL_TYPES: PackedStringArray = ["kostel", "velka_jina"]
const FLAT_TYPES: PackedStringArray = ["panelak", "bytovy_dum", "bytovy_dum_maly"]
const NEVER_LOCKED_ENTRY: PackedStringArray = ["rodinny_dum", "garaz_vedlejsi", "kostel", "panelak",
	"bytovy_dum", "bytovy_dum_maly"]


## Výchozí ladění plánu (tabulka kap. 4 specifikace).
static func default_tune() -> Dictionary:
	return {
		"max_rects": 3, "min_room_side": 2.4, "room_target_area": 16.0, "single_room_area": 30.0,
		"corridor_area": 80.0, "corridor_width": 1.8, "hall_area": 300.0, "extra_door_chance": 0.3,
		"stair_length": 6.0, "window_spacing": 3.0, "window_sill": 0.9, "window_height": 1.2,
		"door_closed_share": 0.5, "flat_locked_share": 0.7, "other_locked_share": 0.5,
	}


static func _rng(seed_value: int, building_id: String, stream: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d:%s:%s" % [seed_value, building_id, stream]).hash()
	return rng


# --- Pravidlo 1: celý plán ---------------------------------------------------------------------

## Plán budovy. `door_slots` = pole [Vector2 poloha, Vector2 normála] ve světě (z města).
static func make(footprint: PackedVector2Array, floors: int, door_slots: Array, type: String, seed_value: int,
		building_id: String, tune: Dictionary = {}) -> Dictionary:
	var t := default_tune()
	t.merge(tune, true)
	var frame := min_area_frame(footprint)
	var local := PackedVector2Array()
	for p in footprint:
		local.append(to_local(frame, p))
	var size: Vector2 = frame["size"]
	var gw := maxi(int(ceil(size.x / CELL - 0.001)), 1)
	var gh := maxi(int(ceil(size.y / CELL - 0.001)), 1)
	var inside := raster(local, gw, gh)
	var plan := {
		"id": building_id, "type": type, "floors": maxi(floors, 1), "seed": seed_value, "frame": frame,
		"grid": Vector2i(gw, gh), "prop": false, "rects": [], "rooms": [], "doors": [], "windows": [],
		"walls": [], "solid": [], "stairs": {}, "tune": t,
	}
	var min_c := cells_of(float(t["min_room_side"]))
	var rects := decompose(inside, gw, gh, min_c, int(t["max_rects"]))
	if rects.is_empty():
		# Pravidlo 10: malá stavba, aspoň jedna místnost 2 × 2 m, jinak kulisa.
		rects = decompose(inside, gw, gh, cells_of(MIN_ENTER_SIDE), 1)
	if rects.is_empty():
		plan["prop"] = true
		plan["solid"] = merge_cells(inside, gw, gh)
		return plan
	plan["rects"] = rects
	var rng := _rng(seed_value, building_id, "plan")
	var total := 0
	for r: Rect2i in rects:
		total += r.get_area()
	var total_m2 := float(total) * CELL * CELL
	# Pravidlo 11: schodiště v obdélníku se vstupními dveřmi (nejbližším ke slotu).
	var stair_rect := -1
	var stairs := {}
	if floors >= 2:
		stair_rect = _entry_rect(rects, inside, gw, gh, door_slots, frame)
	var rooms: Array = []
	for i in rects.size():
		var r: Rect2i = rects[i]
		if i == stair_rect:
			stairs = _carve_stairs(r, inside, gw, gh, door_slots, frame, t)
			if not stairs.is_empty():
				rooms.append(_room(stairs["rect"], RoomKind.STAIRS, i))
				stairs["room"] = rooms.size() - 1
				r = stairs["rest"]
				if r.size.x <= 0 or r.size.y <= 0:
					continue
		_split_rect(r, i, type, total_m2, t, rng, rooms)
	plan["stairs"] = stairs
	var owner := PackedInt32Array()
	owner.resize(gw * gh)
	owner.fill(-1)
	for ri in rooms.size():
		var rr: Rect2i = rooms[ri]["cells"]
		for y in range(rr.position.y, rr.end.y):
			for x in range(rr.position.x, rr.end.x):
				owner[y * gw + x] = ri
	# Pravidla 9 a 10: vstupní dveře na vnější zdi místnosti nejblíž slotu z města.
	var doors: Array = _entry_doors(rooms, owner, inside, gw, gh, door_slots, frame, stairs)
	# Pravidla 7 a 8: kostra grafu místností od vstupů + další dveře s pravděpodobností.
	var reached := _inner_doors(rooms, owner, gw, gh, doors, stairs, type, t, rng)
	# Nedosažitelné místnosti se stanou plnou hmotou (pravidlo 8 pak platí).
	var keep: Array = []
	var remap := PackedInt32Array()
	remap.resize(rooms.size())
	for ri in rooms.size():
		if reached[ri]:
			remap[ri] = keep.size()
			keep.append(rooms[ri])
		else:
			remap[ri] = -1
	doors = doors.filter(func(d: Dictionary) -> bool: return remap[int(d["rooms"][0])] >= 0)
	for d: Dictionary in doors:
		var a: Array = d["rooms"]
		d["rooms"] = [remap[a[0]], remap[a[1]] if int(a[1]) >= 0 else -1]
	if not stairs.is_empty():
		stairs["room"] = remap[int(stairs["room"])]
		if int(stairs["room"]) < 0:
			stairs = {}
			plan["stairs"] = stairs
	rooms = keep
	owner.fill(-1)
	for ri in rooms.size():
		var rr: Rect2i = rooms[ri]["cells"]
		rooms[ri]["id_index"] = ri
		for y in range(rr.position.y, rr.end.y):
			for x in range(rr.position.x, rr.end.x):
				owner[y * gw + x] = ri
	for di in doors.size():
		var d: Dictionary = doors[di]
		for ri: int in d["rooms"]:
			if ri >= 0:
				(rooms[ri]["doors"] as Array).append(di)
	plan["rooms"] = rooms
	plan["doors"] = doors
	plan["windows"] = _windows(rooms, owner, inside, gw, gh, doors, t)
	plan["walls"] = walls(rooms, owner, inside, gw, gh, doors, plan["windows"], t)
	var solid_mask := inside.duplicate()
	for i in solid_mask.size():
		if owner[i] >= 0:
			solid_mask[i] = 0
	plan["solid"] = merge_cells(solid_mask, gw, gh)
	if doors.filter(func(d: Dictionary) -> bool: return bool(d["entry"])).is_empty():
		plan["prop"] = true
	return plan


static func _room(cells: Rect2i, kind: RoomKind, rect_index: int) -> Dictionary:
	return {"cells": cells, "rect": rect_m(cells), "kind": kind, "type": "GENERIC", "rect_index": rect_index,
		"doors": [], "windows": [], "loot_anchors": [], "behind_lock": false}


static func cells_of(meters: float) -> int:
	return int(ceil(meters / CELL - 0.001))


static func rect_m(cells: Rect2i) -> Rect2:
	return Rect2(Vector2(cells.position) * CELL, Vector2(cells.size) * CELL)


# --- Pravidlo 2: rám, rastr, rozklad ---------------------------------------------------------

## Nejmenší opsaný obdélník: {origin, u, v, size}; lokální (0, 0) je jeho roh, osa u je delší strana
## nebo hrana obalu, se kterou vychází nejmenší plocha.
static func min_area_frame(poly: PackedVector2Array) -> Dictionary:
	var hull := Geometry2D.convex_hull(poly)
	var best := {}
	var best_area := INF
	for i in hull.size():
		var e := hull[(i + 1) % hull.size()] - hull[i]
		if e.length_squared() < 1e-8:
			continue
		var u := e.normalized()
		var v := Vector2(-u.y, u.x)
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p in hull:
			var l := Vector2(p.dot(u), p.dot(v))
			lo = lo.min(l)
			hi = hi.max(l)
		var area := (hi.x - lo.x) * (hi.y - lo.y)
		if area < best_area - 1e-6:
			best_area = area
			best = {"origin": u * lo.x + v * lo.y, "u": u, "v": v, "size": hi - lo}
	if best.is_empty():
		var c := poly[0] if not poly.is_empty() else Vector2.ZERO
		best = {"origin": c, "u": Vector2.RIGHT, "v": Vector2.DOWN, "size": Vector2.ZERO}
	return best


static func to_local(frame: Dictionary, p: Vector2) -> Vector2:
	var d: Vector2 = p - frame["origin"]
	return Vector2(d.dot(frame["u"]), d.dot(frame["v"]))


static func to_world(frame: Dictionary, l: Vector2) -> Vector2:
	return frame["origin"] + frame["u"] * l.x + frame["v"] * l.y


static func dir_to_world(frame: Dictionary, l: Vector2) -> Vector2:
	return frame["u"] * l.x + frame["v"] * l.y


static func dir_to_local(frame: Dictionary, d: Vector2) -> Vector2:
	return Vector2(d.dot(frame["u"]), d.dot(frame["v"]))


## Buňka je uvnitř, když v mnohoúhelníku leží všechny její rohy (místnost nevyčnívá z obrysu).
static func raster(local: PackedVector2Array, gw: int, gh: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(gw * gh)
	var inset := 0.02
	for y in gh:
		for x in gw:
			var x0 := x * CELL + inset
			var y0 := y * CELL + inset
			var x1 := (x + 1) * CELL - inset
			var y1 := (y + 1) * CELL - inset
			var ok := Geometry2D.is_point_in_polygon(Vector2(x0, y0), local) \
				and Geometry2D.is_point_in_polygon(Vector2(x1, y0), local) \
				and Geometry2D.is_point_in_polygon(Vector2(x0, y1), local) \
				and Geometry2D.is_point_in_polygon(Vector2(x1, y1), local)
			out[y * gw + x] = 1 if ok else 0
	return out


## Rozklad na nejvýš `max_rects` obdélníků se stranou aspoň `min_c` buněk. Další obdélník musí
## s už vybranými sdílet hranu aspoň na dveře (aby šel propojit). Bere vždy největší.
static func decompose(inside: PackedByteArray, gw: int, gh: int, min_c: int, max_rects: int) -> Array[Rect2i]:
	var free := inside.duplicate()
	var rects: Array[Rect2i] = []
	var need := cells_of(DOOR_W + 2.0 * CORNER)
	while rects.size() < max_rects:
		var best := _best_rect(free, gw, gh, min_c, rects, need)
		if best.size.x <= 0:
			break
		rects.append(best)
		for y in range(best.position.y, best.end.y):
			for x in range(best.position.x, best.end.x):
				free[y * gw + x] = 0
	return rects


## Největší volný obdélník (histogram po řádcích) se stranami ≥ `min_c`, sousedící s `rects`.
static func _best_rect(free: PackedByteArray, gw: int, gh: int, min_c: int, rects: Array[Rect2i],
		need: int) -> Rect2i:
	var h := PackedInt32Array()
	h.resize(gw)
	h.fill(0)
	var best := Rect2i()
	var best_area := 0
	var left := PackedInt32Array()
	left.resize(gw)
	var right := PackedInt32Array()
	right.resize(gw)
	for y in gh:
		for x in gw:
			h[x] = h[x] + 1 if free[y * gw + x] != 0 else 0
		# Nejbližší nižší sloupec vlevo a vpravo (zásobník).
		var stack: Array[int] = []
		for x in gw:
			while not stack.is_empty() and h[stack[-1]] >= h[x]:
				stack.pop_back()
			left[x] = stack[-1] + 1 if not stack.is_empty() else 0
			stack.append(x)
		stack.clear()
		for x in range(gw - 1, -1, -1):
			while not stack.is_empty() and h[stack[-1]] >= h[x]:
				stack.pop_back()
			right[x] = stack[-1] - 1 if not stack.is_empty() else gw - 1
			stack.append(x)
		for x in gw:
			var hh := h[x]
			if hh < min_c:
				continue
			var w := right[x] - left[x] + 1
			if w < min_c or w * hh <= best_area:
				continue
			var cand := Rect2i(left[x], y - hh + 1, w, hh)
			if not rects.is_empty() and not _touches_any(cand, rects, need):
				continue
			best = cand
			best_area = w * hh
	return best


static func _touches_any(c: Rect2i, rects: Array[Rect2i], need: int) -> bool:
	for r in rects:
		if shared_edge(c, r).y - shared_edge(c, r).x >= need:
			return true
	return false


## Společná hrana dvou obdélníků v buňkách: Vector3i(od, do, osa) – osa 0 = svislá hrana (x pevné),
## 1 = vodorovná; délka 0 = nesousedí. Vrací Vector2i(od, do) pro test délky, osu v `shared_edge_info`.
static func shared_edge(a: Rect2i, b: Rect2i) -> Vector2i:
	var info := shared_edge_info(a, b)
	return Vector2i(info["from"], info["to"])


static func shared_edge_info(a: Rect2i, b: Rect2i) -> Dictionary:
	if a.end.x == b.position.x or b.end.x == a.position.x:
		var x := a.end.x if a.end.x == b.position.x else a.position.x
		var lo := maxi(a.position.y, b.position.y)
		var hi := mini(a.end.y, b.end.y)
		if hi > lo:
			return {"from": lo, "to": hi, "vertical": true, "at": x}
	if a.end.y == b.position.y or b.end.y == a.position.y:
		var y := a.end.y if a.end.y == b.position.y else a.position.y
		var lo := maxi(a.position.x, b.position.x)
		var hi := mini(a.end.x, b.end.x)
		if hi > lo:
			return {"from": lo, "to": hi, "vertical": false, "at": y}
	return {"from": 0, "to": 0, "vertical": false, "at": 0}


## Sloučí buňky masky do obdélníků (hladově po řádcích), v metrech. Plná hmota a kulisy.
static func merge_cells(mask: PackedByteArray, gw: int, gh: int) -> Array[Rect2]:
	var m := mask.duplicate()
	var out: Array[Rect2] = []
	for y in gh:
		var x := 0
		while x < gw:
			if m[y * gw + x] == 0:
				x += 1
				continue
			var x1 := x
			while x1 < gw and m[y * gw + x1] != 0:
				x1 += 1
			var y1 := y + 1
			var full := true
			while y1 < gh and full:
				for xx in range(x, x1):
					if m[y1 * gw + xx] == 0:
						full = false
						break
				if full:
					y1 += 1
			for yy in range(y, y1):
				for xx in range(x, x1):
					m[yy * gw + xx] = 0
			out.append(rect_m(Rect2i(x, y, x1 - x, y1 - y)))
			x = x1
	return out


# --- Pravidla 3–6: místnosti ----------------------------------------------------------------

static func _split_rect(r: Rect2i, rect_index: int, type: String, total_m2: float, t: Dictionary,
		rng: RandomNumberGenerator, rooms: Array) -> void:
	var area := float(r.get_area()) * CELL * CELL
	var min_c := cells_of(float(t["min_room_side"]))
	if GARAGE_TYPES.has(type) or total_m2 <= float(t["single_room_area"]):
		rooms.append(_room(r, RoomKind.ROOM, rect_index))
		return
	if area > float(t["hall_area"]) and HALL_TYPES.has(type):
		rooms.append(_room(r, RoomKind.HALL, rect_index))
		return
	if area > float(t["corridor_area"]):
		if _corridor(r, rect_index, t, min_c, rooms):
			return
	_bsp(r, rect_index, t, min_c, rng, rooms)


## Pravidlo 4: chodba podél delší osy, místnosti po obou stranách (nebo jedné).
static func _corridor(r: Rect2i, rect_index: int, t: Dictionary, min_c: int, rooms: Array) -> bool:
	var along_x := r.size.x >= r.size.y
	var depth := r.size.y if along_x else r.size.x
	var cw := cells_of(float(t["corridor_width"]))
	var two := (depth - cw) / 2
	var sides: Array[Vector2i] = []
	var corridor_at := 0
	if two >= min_c:
		corridor_at = two
		sides = [Vector2i(0, two), Vector2i(two + cw, depth - two - cw)]
	elif depth - cw >= min_c:
		corridor_at = 0
		sides = [Vector2i(cw, depth - cw)]
	else:
		return false
	rooms.append(_room(_sub(r, along_x, 0, (r.size.x if along_x else r.size.y), corridor_at, cw),
		RoomKind.CORRIDOR, rect_index))
	var length := r.size.x if along_x else r.size.y
	for s in sides:
		var side_area := float(s.y * length) * CELL * CELL
		var n := maxi(1, roundi(side_area / float(t["room_target_area"])))
		n = mini(n, maxi(1, length / min_c))
		var start := 0
		for k in n:
			var end := length if k == n - 1 else roundi(float(length) * float(k + 1) / float(n))
			rooms.append(_room(_sub(r, along_x, start, end - start, s.x, s.y), RoomKind.ROOM, rect_index))
			start = end
	return true


## Podobdélník `r`: podél osy od `a` délky `la`, napříč od `b` hloubky `lb` (v buňkách).
static func _sub(r: Rect2i, along_x: bool, a: int, la: int, b: int, lb: int) -> Rect2i:
	if along_x:
		return Rect2i(r.position.x + a, r.position.y + b, la, lb)
	return Rect2i(r.position.x + b, r.position.y + a, lb, la)


## Pravidlo 3: BSP dělení na místnosti s cílovou plochou, strana nikdy pod `min_c`.
static func _bsp(r: Rect2i, rect_index: int, t: Dictionary, min_c: int, rng: RandomNumberGenerator,
		rooms: Array) -> void:
	var area := float(r.get_area()) * CELL * CELL
	var along_x := r.size.x >= r.size.y
	var length := r.size.x if along_x else r.size.y
	if area <= float(t["room_target_area"]) * 1.5 or length < 2 * min_c:
		rooms.append(_room(r, RoomKind.ROOM, rect_index))
		return
	var cut := clampi(roundi(float(length) * rng.randf_range(0.4, 0.6)), min_c, length - min_c)
	var depth := r.size.y if along_x else r.size.x
	_bsp(_sub(r, along_x, 0, cut, 0, depth), rect_index, t, min_c, rng, rooms)
	_bsp(_sub(r, along_x, cut, length - cut, 0, depth), rect_index, t, min_c, rng, rooms)


# --- Pravidlo 11: schodiště ----------------------------------------------------------------------

## Obdélník, ke kterému míří první slot dveří (nejbližší vnější hrana); bez slotů největší.
static func _entry_rect(rects: Array[Rect2i], _inside: PackedByteArray, _gw: int, _gh: int, slots: Array,
		frame: Dictionary) -> int:
	if slots.is_empty():
		return 0
	var p := to_local(frame, slots[0][0])
	var best := 0
	var best_d := INF
	for i in rects.size():
		var d := _rect_distance(rect_m(rects[i]), p)
		if d < best_d:
			best_d = d
			best = i
	return best


static func _rect_distance(r: Rect2, p: Vector2) -> float:
	var q := Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))
	return q.distance_to(p)


## Pás schodiště 2,4 m (+ ulička, když zbytek nestačí na místnost) po celé delší straně obdélníku,
## na straně dál od vstupního slotu. Rampy (dva pruhy po 1,2 m) střídají směr po patrech, na koncích
## jsou podesty. Vrací {} když se nevejde (pak patra nejsou přístupná, pořadí řezu b).
static func _carve_stairs(r: Rect2i, _inside: PackedByteArray, _gw: int, _gh: int, slots: Array,
		frame: Dictionary, t: Dictionary) -> Dictionary:
	var along_x := r.size.x >= r.size.y
	var length := float(r.size.x if along_x else r.size.y) * CELL
	var depth_c := r.size.y if along_x else r.size.x
	var sw := cells_of(STAIR_W)
	if depth_c < sw:
		return {}
	var stair_len := minf(float(t["stair_length"]), length - 2.0 * LANDING_MIN)
	if stair_len < STAIR_MIN_LEN - 0.001:
		return {}
	var min_c := cells_of(float(t["min_room_side"]))
	var width_c := sw if depth_c - sw >= min_c else depth_c
	# Strana: dál od slotu (vstup ať nevede rovnou na rampu).
	var at_far := true
	if not slots.is_empty():
		var p := to_local(frame, slots[0][0])
		var rm := rect_m(r)
		var mid := rm.get_center().y if along_x else rm.get_center().x
		var coord := p.y if along_x else p.x
		at_far = coord < mid
	var b := depth_c - width_c if at_far else 0
	var cells := _sub(r, along_x, 0, r.size.x if along_x else r.size.y, b, width_c)
	var rest := Rect2i()
	if width_c < depth_c:
		rest = _sub(r, along_x, 0, r.size.x if along_x else r.size.y, 0 if at_far else width_c, depth_c - width_c)
	var landing := (length - stair_len) * 0.5
	# Pruhy ramp leží u vnější (dlouhé) zdi obdélníku, ulička (je-li) u zbytku.
	return {
		"rect": cells, "rest": rest, "along_x": along_x, "length": length, "width": float(width_c) * CELL,
		"stair_length": stair_len, "landing": landing, "lanes_at_far": at_far,
	}


## Geometrie schodiště v lokálních metrech: pruh rampy na patře `f` (Rect2), směr stoupání (+1 po ose,
## −1 proti), pruh díry (rampa z patra pod), podesty a ulička. Pruh A je u zdi, B vedle něj.
static func stair_parts(stairs: Dictionary, f: int, floors: int) -> Dictionary:
	var r := rect_m(stairs["rect"])
	var along_x: bool = stairs["along_x"]
	var length: float = stairs["length"]
	var landing: float = stairs["landing"]
	var sl: float = stairs["stair_length"]
	var width: float = stairs["width"]
	var far: bool = stairs["lanes_at_far"]
	# Napříč: 0 = strana u zbytku obdélníku. Pruhy u vzdálené strany (far) = od konce. Zbytek šířky
	# pod 1 m se rozdělí do pruhů (žádná úzká ulička), jinak je z něj ulička.
	var lw := width * 0.5 if width < STAIR_W + 1.0 else LANE_W
	var out := {
		"landing_a": _part(r, along_x, 0.0, landing, 0.0, width),
		"landing_b": _part(r, along_x, landing + sl, length, 0.0, width),
		"ramp": Rect2(), "ramp_dir": 0, "hole": Rect2(), "floor_lanes": [], "aisle": Rect2(),
	}
	var up_lane := f % 2
	var down_lane := (f - 1) % 2
	if width > 2.0 * lw + 0.01:
		var a0 := 0.0 if far else 2.0 * lw
		var a1 := width - 2.0 * lw if far else width
		out["aisle"] = _part(r, along_x, landing, landing + sl, a0, a1)
	for k in 2:
		var c0 := width - lw * (k + 1) if far else lw * k
		var part := _part(r, along_x, landing, landing + sl, c0, c0 + lw)
		if k == up_lane and f < floors - 1:
			out["ramp"] = part
			out["ramp_dir"] = 1 if k == 0 else -1
		elif f >= 1 and k == down_lane:
			out["hole"] = part
		else:
			(out["floor_lanes"] as Array).append(part)
	return out


static func _part(r: Rect2, along_x: bool, s0: float, s1: float, c0: float, c1: float) -> Rect2:
	if along_x:
		return Rect2(r.position.x + s0, r.position.y + c0, s1 - s0, c1 - c0)
	return Rect2(r.position.x + c0, r.position.y + s0, c1 - c0, s1 - s0)


## Úseky hrany místnosti schodiště, kudy smí vést dveře (podesty a ulička, ne pruhy ramp).
static func _stair_allows(stairs: Dictionary, a: Vector2, b: Vector2) -> bool:
	if stairs.is_empty():
		return true
	var parts := stair_parts(stairs, 0, 2)
	var ok: Array[Rect2] = [parts["landing_a"], parts["landing_b"]]
	if (parts["aisle"] as Rect2).has_area():
		ok.append(parts["aisle"])
	for p in ok:
		var g := p.grow(0.01)
		if g.has_point(a) and g.has_point(b):
			return true
	return false


# --- Pravidla 7–10: dveře ------------------------------------------------------------------------

## Úseky hran místnosti `ri`, za kterými je soused: pole {a: Vector2, b: Vector2 (m), normal: Vector2,
## other: index místnosti / −1 venku / −2 plná hmota}. Hrana se prochází po buňkách.
static func room_edges(rooms: Array, ri: int, owner: PackedInt32Array, inside: PackedByteArray, gw: int,
		gh: int) -> Array:
	var c: Rect2i = rooms[ri]["cells"]
	var out: Array = []
	# (start buňka, krok podél, normála ven, počet)
	var sides := [
		[Vector2i(c.position.x, c.position.y), Vector2i(1, 0), Vector2i(0, -1), c.size.x],
		[Vector2i(c.position.x, c.end.y - 1), Vector2i(1, 0), Vector2i(0, 1), c.size.x],
		[Vector2i(c.position.x, c.position.y), Vector2i(0, 1), Vector2i(-1, 0), c.size.y],
		[Vector2i(c.end.x - 1, c.position.y), Vector2i(0, 1), Vector2i(1, 0), c.size.y],
	]
	for s: Array in sides:
		var start: Vector2i = s[0]
		var step: Vector2i = s[1]
		var n: Vector2i = s[2]
		var count: int = s[3]
		var run_from := 0
		var run_kind := -99
		for k in count + 1:
			var kind := -99
			if k < count:
				var cell := start + step * k + n
				if cell.x < 0 or cell.y < 0 or cell.x >= gw or cell.y >= gh or inside[cell.y * gw + cell.x] == 0:
					kind = -1
				elif owner[cell.y * gw + cell.x] >= 0:
					kind = owner[cell.y * gw + cell.x]
				else:
					kind = -2
			if kind != run_kind:
				if run_kind != -99:
					out.append(_edge(start, step, n, run_from, k, run_kind))
				run_kind = kind
				run_from = k
	return out


static func _edge(start: Vector2i, step: Vector2i, n: Vector2i, k0: int, k1: int, other: int) -> Dictionary:
	# Hrana buňky na straně normály: počátek buňky + (n kladná → +1).
	var base := Vector2(start)
	if n.x > 0:
		base.x += 1
	if n.y > 0:
		base.y += 1
	var a := (base + Vector2(step) * k0) * CELL
	var b := (base + Vector2(step) * k1) * CELL
	return {"a": a, "b": b, "normal": Vector2(n), "other": other}


## Pravidla 9 a 10: vstupní dveře na vnějších hranách místností nejblíž slotům; bez slotu uprostřed
## nejdelší vnější hrany. Dveře: {a, b (konce otvoru, m), normal (ven z rooms[0]), rooms [i, -1], entry, kind}.
static func _entry_doors(rooms: Array, owner: PackedInt32Array, inside: PackedByteArray, gw: int, gh: int,
		slots: Array, frame: Dictionary, stairs: Dictionary) -> Array:
	var runs: Array = []
	var span := DOOR_W + 2.0 * CORNER
	for ri in rooms.size():
		for e: Dictionary in room_edges(rooms, ri, owner, inside, gw, gh):
			if int(e["other"]) != -1:
				continue
			var a: Vector2 = e["a"]
			var b: Vector2 = e["b"]
			if a.distance_to(b) < span - 0.001:
				continue
			e["room"] = ri
			runs.append(e)
	var doors: Array = []
	var targets: Array[Vector2] = []
	for s: Array in slots:
		targets.append(to_local(frame, s[0]))
	if targets.is_empty() and not runs.is_empty():
		var longest: Dictionary = runs[0]
		for e: Dictionary in runs:
			if (e["a"] as Vector2).distance_to(e["b"]) > (longest["a"] as Vector2).distance_to(longest["b"]):
				longest = e
		targets.append(((longest["a"] as Vector2) + (longest["b"] as Vector2)) * 0.5)
	for p in targets:
		var best := {}
		var best_d := INF
		for e: Dictionary in runs:
			var a: Vector2 = e["a"]
			var b: Vector2 = e["b"]
			var dir := (b - a).normalized()
			var seg_len := a.distance_to(b)
			var along := clampf((p - a).dot(dir), CORNER + DOOR_W * 0.5, seg_len - CORNER - DOOR_W * 0.5)
			var c := a + dir * along
			var d0 := c - dir * DOOR_W * 0.5
			var d1 := c + dir * DOOR_W * 0.5
			if int(e["room"]) == int(stairs.get("room", -1)) and not _stair_allows(stairs, d0, d1):
				continue
			var d := c.distance_to(p)
			if d < best_d:
				best_d = d
				best = {"a": d0, "b": d1, "normal": e["normal"], "rooms": [e["room"], -1], "entry": true,
					"kind": DoorLogic.Kind.ENTRY}
		if best.is_empty():
			continue
		var dup := false
		for o: Dictionary in doors:
			if ((o["a"] + o["b"]) * 0.5).distance_to((best["a"] + best["b"]) * 0.5) < span:
				dup = true
		if not dup:
			doors.append(best)
	return doors


## Pravidla 7 a 8: kostra grafu sousedství od místností se vstupem (pořadí sousedů ze seedu), další
## sousední dvojice s pravděpodobností `extra_door_chance`. Vrací, které místnosti jsou dosažitelné.
static func _inner_doors(rooms: Array, owner: PackedInt32Array, gw: int, gh: int, doors: Array,
		stairs: Dictionary, type: String, t: Dictionary, rng: RandomNumberGenerator) -> Array:
	var span := DOOR_W + 2.0 * CORNER
	var stair_room := int(stairs.get("room", -1))
	# Sousedství: (i, j) → společný úsek, kudy smí vést dveře.
	var adj := {}
	for i in rooms.size():
		for j in range(i + 1, rooms.size()):
			var info := shared_edge_info(rooms[i]["cells"], rooms[j]["cells"])
			if int(info["to"]) <= int(info["from"]):
				continue
			var seg := _shared_segment(info)
			var a: Vector2 = seg[0]
			var b: Vector2 = seg[1]
			if a.distance_to(b) < span - 0.001:
				continue
			var door := _door_on(a, b, rooms, i, j)
			if (i == stair_room or j == stair_room) and not _stair_allows(stairs, door["a"], door["b"]):
				door = _door_in_stair_zone(a, b, stairs, rooms, i, j)
				if door.is_empty():
					continue
			adj[Vector2i(i, j)] = door
	var reached := []
	reached.resize(rooms.size())
	reached.fill(false)
	var queue: Array[int] = []
	# Pravidlo 8: jedna komponenta od prvních vstupních dveří; vstup do odříznuté části zanikne.
	var start := -1
	var best_area := -1
	for d: Dictionary in doors:
		var area := _component_area(int(d["rooms"][0]), rooms, adj)
		if area > best_area:
			best_area = area
			start = int(d["rooms"][0])
	if start >= 0:
		reached[start] = true
		queue.append(start)
	var used := {}
	while not queue.is_empty():
		var cur: int = queue.pop_front()
		var nbrs: Array[int] = []
		for j in rooms.size():
			if j != cur and not reached[j] and adj.has(Vector2i(mini(cur, j), maxi(cur, j))):
				nbrs.append(j)
		_shuffle(nbrs, rng)
		for j in nbrs:
			if reached[j]:
				continue
			reached[j] = true
			queue.append(j)
			var key := Vector2i(mini(cur, j), maxi(cur, j))
			used[key] = true
			doors.append(_inner_door(adj[key], rooms, key, stair_room, type))
	var keys := adj.keys()
	keys.sort()
	for key: Vector2i in keys:
		if used.has(key) or not reached[key.x] or not reached[key.y]:
			continue
		if rng.randf() < float(t["extra_door_chance"]):
			doors.append(_inner_door(adj[key], rooms, key, stair_room, type))
	return reached


## Plocha (v buňkách) místností dosažitelných z `from` přes možné dveře `adj`.
static func _component_area(from: int, rooms: Array, adj: Dictionary) -> int:
	var seen := {from: true}
	var queue: Array[int] = [from]
	var area := 0
	while not queue.is_empty():
		var cur: int = queue.pop_front()
		area += (rooms[cur]["cells"] as Rect2i).get_area()
		for j in rooms.size():
			if not seen.has(j) and adj.has(Vector2i(mini(cur, j), maxi(cur, j))):
				seen[j] = true
				queue.append(j)
	return area


static func _shuffle(a: Array[int], rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := a[i]
		a[i] = a[j]
		a[j] = tmp


static func _shared_segment(info: Dictionary) -> Array[Vector2]:
	var at := float(info["at"]) * CELL
	var lo := float(info["from"]) * CELL
	var hi := float(info["to"]) * CELL
	if bool(info["vertical"]):
		return [Vector2(at, lo), Vector2(at, hi)]
	return [Vector2(lo, at), Vector2(hi, at)]


## Dveře uprostřed společného úseku; normála míří z `rooms[i]` do `rooms[j]`.
static func _door_on(a: Vector2, b: Vector2, rooms: Array, i: int, j: int) -> Dictionary:
	var dir := (b - a).normalized()
	var c := (a + b) * 0.5
	var n := Vector2(-dir.y, dir.x)
	var ci: Vector2 = (rooms[i]["rect"] as Rect2).get_center()
	if (ci - c).dot(n) > 0.0:
		n = -n
	return {"a": c - dir * DOOR_W * 0.5, "b": c + dir * DOOR_W * 0.5, "normal": n, "rooms": [i, j],
		"entry": false, "kind": DoorLogic.Kind.INNER}


## Dveře do místnosti schodiště jen v pásmu podesty nebo uličky.
static func _door_in_stair_zone(a: Vector2, b: Vector2, stairs: Dictionary, rooms: Array, i: int,
		j: int) -> Dictionary:
	var dir := (b - a).normalized()
	var seg_len := a.distance_to(b)
	var k := CORNER + DOOR_W * 0.5
	while k <= seg_len - CORNER - DOOR_W * 0.5 + 0.001:
		var c := a + dir * k
		var d0 := c - dir * DOOR_W * 0.5
		var d1 := c + dir * DOOR_W * 0.5
		if _stair_allows(stairs, d0, d1):
			var door := _door_on(d0 - dir * CORNER, d1 + dir * CORNER, rooms, i, j)
			return door
		k += CELL
	return {}


## Druh vnitřních dveří (pravidlo 16): v paneláku a bytovém domě dveře z chodby nebo schodiště do pokoje = byt.
static func _inner_door(door: Dictionary, rooms: Array, key: Vector2i, stair_room: int, type: String) -> Dictionary:
	var d := door.duplicate()
	if FLAT_TYPES.has(type):
		var ka := int(rooms[key.x]["kind"])
		var kb := int(rooms[key.y]["kind"])
		var hall_a := ka == RoomKind.CORRIDOR or key.x == stair_room
		var hall_b := kb == RoomKind.CORRIDOR or key.y == stair_room
		if hall_a != hall_b:
			d["kind"] = DoorLogic.Kind.FLAT
	return d


# --- Pravidlo 13: okna -----------------------------------------------------------------------------

static func _windows(rooms: Array, owner: PackedInt32Array, inside: PackedByteArray, gw: int, gh: int,
		doors: Array, t: Dictionary) -> Array:
	var out: Array = []
	var spacing := float(t["window_spacing"])
	for ri in rooms.size():
		if int(rooms[ri]["kind"]) == RoomKind.STAIRS:
			continue
		var placed := 0
		var free_spots: Array = []
		for e: Dictionary in room_edges(rooms, ri, owner, inside, gw, gh):
			if int(e["other"]) != -1:
				continue
			var a: Vector2 = e["a"]
			var b: Vector2 = e["b"]
			var seg_len := a.distance_to(b)
			var usable := seg_len - 2.0 * CORNER
			if usable < WINDOW_W - 0.001:
				continue
			var dir := (b - a).normalized()
			var n := maxi(1, int(floor(seg_len / spacing)))
			n = mini(n, int(floor(usable / WINDOW_W)))
			for k in n:
				var c := a + dir * (CORNER + usable * (float(k) + 0.5) / float(n))
				if _hits_door(c, doors):
					continue
				out.append({"a": c - dir * WINDOW_W * 0.5, "b": c + dir * WINDOW_W * 0.5, "normal": e["normal"],
					"room": ri})
				placed += 1
			var k2 := CORNER + WINDOW_W * 0.5
			while k2 <= seg_len - CORNER - WINDOW_W * 0.5 + 0.001:
				free_spots.append([a + dir * k2, dir, e["normal"]])
				k2 += CELL
		if placed == 0:
			for s: Array in free_spots:
				var c: Vector2 = s[0]
				if not _hits_door(c, doors):
					out.append({"a": c - s[1] * WINDOW_W * 0.5, "b": c + s[1] * WINDOW_W * 0.5, "normal": s[2],
						"room": ri})
					placed += 1
					break
		if placed == 0:
			var w := _window_beside_entry(rooms, ri, owner, inside, gw, gh, doors)
			if not w.is_empty():
				out.append(w)
	for wi in out.size():
		(rooms[int(out[wi]["room"])]["windows"] as Array).append(wi)
	return out


## Pravidlo 13 na krátké zdi se vstupem: dveře se posunou k bližšímu kraji zdi (rohová mezera) a okno
## dostane druhý kraj. {} když na to žádná vnější zeď místnosti nestačí.
static func _window_beside_entry(rooms: Array, ri: int, owner: PackedInt32Array, inside: PackedByteArray,
		gw: int, gh: int, doors: Array) -> Dictionary:
	for e: Dictionary in room_edges(rooms, ri, owner, inside, gw, gh):
		if int(e["other"]) != -1:
			continue
		var a: Vector2 = e["a"]
		var b: Vector2 = e["b"]
		var seg_len := a.distance_to(b)
		if seg_len < 2.0 * CORNER + DOOR_W + WINDOW_W + 0.35 - 0.001:
			continue
		var dir := (b - a) / seg_len
		for d: Dictionary in doors:
			if not bool(d["entry"]) or int(d["rooms"][0]) != ri:
				continue
			var dc: Vector2 = ((d["a"] as Vector2) + (d["b"] as Vector2)) * 0.5
			if _opening_on(a, b, d["a"], d["b"]).is_empty():
				continue
			var along := (dc - a).dot(dir)
			var near_a := along < seg_len * 0.5
			var door_c := CORNER + DOOR_W * 0.5 if near_a else seg_len - CORNER - DOOR_W * 0.5
			var win_c := seg_len - CORNER - WINDOW_W * 0.5 if near_a else CORNER + WINDOW_W * 0.5
			var da: Vector2 = d["a"]
			var db: Vector2 = d["b"]
			var flip := (db - da).dot(dir) < 0.0
			var p0 := a + dir * (door_c - DOOR_W * 0.5)
			var p1 := a + dir * (door_c + DOOR_W * 0.5)
			d["a"] = p1 if flip else p0
			d["b"] = p0 if flip else p1
			var wc := a + dir * win_c
			return {"a": wc - dir * WINDOW_W * 0.5, "b": wc + dir * WINDOW_W * 0.5, "normal": e["normal"], "room": ri}
	return {}


static func _hits_door(c: Vector2, doors: Array) -> bool:
	for d: Dictionary in doors:
		var dc: Vector2 = ((d["a"] as Vector2) + (d["b"] as Vector2)) * 0.5
		if dc.distance_to(c) < (DOOR_W + WINDOW_W) * 0.5 + 0.25:
			return true
	return false


# --- Zdi ------------------------------------------------------------------------------------------

## Úseky zdí každé místnosti (příčka mezi dvěma místnostmi jen jednou): {a, b, normal, kind (`WallKind`),
## openings: [{from, to (m podél úseku), bottom, top, door: index / -1, window: index / -1}]}.
static func walls(rooms: Array, owner: PackedInt32Array, inside: PackedByteArray, gw: int, gh: int,
		doors: Array, windows: Array, t: Dictionary) -> Array:
	var out: Array = []
	for ri in rooms.size():
		for e: Dictionary in room_edges(rooms, ri, owner, inside, gw, gh):
			var other := int(e["other"])
			if other >= 0 and other < ri:
				continue
			var kind := WallKind.EXTERIOR if other == -1 else (WallKind.SOLID if other == -2 else WallKind.INNER)
			var a: Vector2 = e["a"]
			var b: Vector2 = e["b"]
			var openings: Array = []
			for di in doors.size():
				var o := _opening_on(a, b, doors[di]["a"], doors[di]["b"])
				if not o.is_empty():
					o["bottom"] = 0.0
					o["top"] = DOOR_H
					o["door"] = di
					o["window"] = -1
					openings.append(o)
			if kind == WallKind.EXTERIOR:
				for wi in windows.size():
					var o := _opening_on(a, b, windows[wi]["a"], windows[wi]["b"])
					if not o.is_empty():
						o["bottom"] = float(t["window_sill"])
						o["top"] = float(t["window_sill"]) + float(t["window_height"])
						o["door"] = -1
						o["window"] = wi
						openings.append(o)
			openings.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["from"]) < float(y["from"]))
			out.append({"a": a, "b": b, "normal": e["normal"], "kind": kind, "openings": openings, "room": ri,
				"other": other})
	return out


## Otvor p–q na úseku a–b (oba na stejné přímce), jako vzdálenosti od `a`; {} když na něm neleží.
static func _opening_on(a: Vector2, b: Vector2, p: Vector2, q: Vector2) -> Dictionary:
	var dir := b - a
	var seg_len := dir.length()
	if seg_len < 0.001:
		return {}
	dir /= seg_len
	var n := Vector2(-dir.y, dir.x)
	if absf((p - a).dot(n)) > 0.01 or absf((q - a).dot(n)) > 0.01:
		return {}
	var s0 := (p - a).dot(dir)
	var s1 := (q - a).dot(dir)
	if s0 > s1:
		var tmp := s0
		s0 = s1
		s1 = tmp
	if s1 <= 0.001 or s0 >= seg_len - 0.001:
		return {}
	return {"from": maxf(s0, 0.0), "to": minf(s1, seg_len)}


# --- Pravidla 14–16: id a stav dveří ---------------------------------------------------------------

static func room_id(plan: Dictionary, f: int, i: int) -> String:
	return "%s:%d:r%d" % [plan["id"], f, i]


static func door_id(plan: Dictionary, f: int, i: int) -> String:
	return "%s:%d:d%d" % [plan["id"], f, i]


static func window_id(plan: Dictionary, f: int, i: int) -> String:
	return "%s:%d:w%d" % [plan["id"], f, i]


static func rect_id(plan: Dictionary, i: int) -> String:
	return "%s:0:k%d" % [plan["id"], i]


## Dveře na patře `f`: vstupní jen v přízemí.
static func doors_on_floor(plan: Dictionary, f: int) -> Array[int]:
	var out: Array[int] = []
	var doors: Array = plan["doors"]
	for i in doors.size():
		if f == 0 or not bool(doors[i]["entry"]):
			out.append(i)
	return out


## Pravidla 15–16: počáteční stav dveří ze seedu (`DoorLogic.State`).
static func door_state(seed_value: int, building_id: String, did: String, kind: int, type: String,
		tune: Dictionary = {}) -> int:
	var t := default_tune()
	t.merge(tune, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d:%s:%s:door" % [seed_value, building_id, did]).hash()
	var lock_roll := rng.randf()
	var closed_roll := rng.randf()
	var locked := false
	if kind == DoorLogic.Kind.ENTRY and not NEVER_LOCKED_ENTRY.has(type):
		locked = lock_roll < float(t["other_locked_share"])
	elif kind == DoorLogic.Kind.FLAT:
		locked = lock_roll < float(t["flat_locked_share"])
	if locked:
		return DoorLogic.State.LOCKED
	return DoorLogic.State.CLOSED if closed_roll < float(t["door_closed_share"]) else DoorLogic.State.OPEN


## Pravidlo 8: lze z místnosti `from_room` dojít do všech místností přes dveře? (Bez ohledu na stav.)
static func reachable_rooms(plan: Dictionary, from_room: int) -> Array[int]:
	var rooms: Array = plan["rooms"]
	var seen := {from_room: true}
	var queue: Array[int] = [from_room]
	while not queue.is_empty():
		var cur: int = queue.pop_front()
		for d: Dictionary in plan["doors"]:
			var r: Array = d["rooms"]
			if int(r[1]) < 0:
				continue
			var other := -1
			if int(r[0]) == cur:
				other = int(r[1])
			elif int(r[1]) == cur:
				other = int(r[0])
			if other >= 0 and not seen.has(other):
				seen[other] = true
				queue.append(other)
	var out: Array[int] = []
	for k: int in seen:
		out.append(k)
	out.sort()
	assert(out.size() <= rooms.size())
	return out
