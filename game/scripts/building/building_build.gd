extends RefCounted
## Z plánu budovy (`building_plan.gd`) čisté díly stavby v lokálním rámu plánu (Interiéry 28, 11, 23):
## kusy zdí kolem otvorů, desky stropů s dírou schodiště, zábradlí a obdélníky navigační sítě
## (místnosti zmenšené o poloměr agenta, pásy dveří, šikmé rampy). Bez scény, testovatelné.
## Lokální 2D (x, y) je 3D (x, výška, y) v uzlu interiéru.

const Plan := preload("res://scripts/building/building_plan.gd")

const WALL_T: float = 0.2
const SLAB_T: float = 0.2
const RAIL_T: float = 0.1
const RAIL_H: float = 1.0
## Poloměr agenta navigace (město, `CityMetrics.BODY_RADIUS`).
const AGENT_R: float = 0.35
## Okraj navigace od osy zdi: poloměr + půl tloušťky zdi.
const NAV_INSET: float = AGENT_R + WALL_T * 0.5
## Okraj navigace od zábradlí a díry.
const RAIL_INSET: float = AGENT_R + RAIL_T * 0.5


## Druhy kroků stavby interiéru po snímcích (0.0.12, pravidlo 4): uzel patra, jedna zeď, podlahy a schody
## patra, jedny dveře, kryty místností, navigace patra, nakonec střecha a průchody.
enum Step { FLOOR, WALL, PARTS, DOOR, COVERS, NAV, FINISH }


## Seznam malých kroků stavby: Vector3i(druh `Step`, patro, index zdi nebo dveří). Plné zdi se přeskočí.
static func build_steps(plan: Dictionary) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var walls: Array = plan["walls"]
	for f in int(plan["floors"]):
		out.append(Vector3i(Step.FLOOR, f, 0))
		for wi in walls.size():
			if int((walls[wi] as Dictionary)["kind"]) != Plan.WallKind.SOLID:
				out.append(Vector3i(Step.WALL, f, wi))
		out.append(Vector3i(Step.PARTS, f, 0))
		for di in Plan.doors_on_floor(plan, f):
			out.append(Vector3i(Step.DOOR, f, di))
		out.append(Vector3i(Step.COVERS, f, 0))
	for f in int(plan["floors"]):
		out.append(Vector3i(Step.NAV, f, 0))
	out.append(Vector3i(Step.FINISH, 0, 0))
	return out


static func wall_height() -> float:
	return Plan.FLOOR_H - SLAB_T


## Kusy jedné zdi kolem otvorů: pole {from, to (m podél úseku), bottom, top}. Kusy, které sahají na konec
## úseku, se prodlouží o půl tloušťky (zavřené rohy).
static func wall_pieces(seg_len: float, openings: Array, height: float) -> Array:
	var out: Array = []
	var s := 0.0
	for o: Dictionary in openings:
		var from := float(o["from"])
		var to := float(o["to"])
		if from > s + 0.001:
			out.append({"from": s, "to": from, "bottom": 0.0, "top": height})
		if float(o["bottom"]) > 0.001:
			out.append({"from": from, "to": to, "bottom": 0.0, "top": float(o["bottom"])})
		if float(o["top"]) < height - 0.001:
			out.append({"from": from, "to": to, "bottom": float(o["top"]), "top": height})
		s = maxf(s, to)
	if seg_len > s + 0.001:
		out.append({"from": s, "to": seg_len, "bottom": 0.0, "top": height})
	for p: Dictionary in out:
		if float(p["from"]) <= 0.001:
			p["from"] = -WALL_T * 0.5
		if float(p["to"]) >= seg_len - 0.001:
			p["to"] = seg_len + WALL_T * 0.5
	return out


## Obdélník `r` bez obdélníku `cut`: nejvýš 4 kusy (pruhy nad, pod, vlevo, vpravo).
static func subtract(r: Rect2, cut: Rect2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var i := r.intersection(cut)
	if not r.intersects(cut) or i.get_area() <= 0.0001:
		out.append(r)
		return out
	if i.position.y > r.position.y + 0.001:
		out.append(Rect2(r.position.x, r.position.y, r.size.x, i.position.y - r.position.y))
	if i.end.y < r.end.y - 0.001:
		out.append(Rect2(r.position.x, i.end.y, r.size.x, r.end.y - i.end.y))
	if i.position.x > r.position.x + 0.001:
		out.append(Rect2(r.position.x, i.position.y, i.position.x - r.position.x, i.size.y))
	if i.end.x < r.end.x - 0.001:
		out.append(Rect2(i.end.x, i.position.y, r.end.x - i.end.x, i.size.y))
	return out


static func subtract_all(rects: Array[Rect2], cuts: Array[Rect2]) -> Array[Rect2]:
	var cur := rects
	for c in cuts:
		var next: Array[Rect2] = []
		for r in cur:
			next.append_array(subtract(r, c))
		cur = next
	var out: Array[Rect2] = []
	for r in cur:
		if r.size.x > 0.05 and r.size.y > 0.05:
			out.append(r)
	return out


## Deska stropu patra `f` (podlaha patra f ≥ 1): obdélníky místností bez díry schodiště, v metrech.
## Střecha (f = floors) pokrývá i plnou hmotu.
static func slab_rects(plan: Dictionary, f: int) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for r: Dictionary in plan["rooms"]:
		rects.append(r["rect"])
	if f >= int(plan["floors"]):
		for s: Rect2 in plan["solid"]:
			rects.append(s)
		return rects
	var st: Dictionary = plan["stairs"]
	if st.is_empty() or f < 1:
		return rects
	var hole: Rect2 = Plan.stair_parts(st, f, int(plan["floors"]))["hole"]
	var cuts: Array[Rect2] = [hole]
	return subtract_all(rects, cuts)


## Navigační obdélníky patra `f` (lokální 2D): místnosti zmenšené o `NAV_INSET`, ve schodišti podesty,
## pruhy a ulička bez rampy a díry (s okrajem `RAIL_INSET`).
static func nav_rects(plan: Dictionary, f: int) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var st: Dictionary = plan["stairs"]
	var stair_room := int(st.get("room", -1)) if not st.is_empty() else -1
	var rooms: Array = plan["rooms"]
	for ri in rooms.size():
		var inner := (rooms[ri]["rect"] as Rect2).grow(-NAV_INSET)
		if inner.size.x <= 0.05 or inner.size.y <= 0.05:
			continue
		if ri != stair_room:
			out.append(inner)
			continue
		var parts := Plan.stair_parts(st, f, int(plan["floors"]))
		var walk: Array[Rect2] = [parts["landing_a"], parts["landing_b"]]
		for lane: Rect2 in parts["floor_lanes"]:
			walk.append(lane)
		if (parts["aisle"] as Rect2).has_area():
			walk.append(parts["aisle"])
		var clipped: Array[Rect2] = []
		for w in walk:
			var c := w.intersection(inner)
			if c.has_area():
				clipped.append(c)
		var cuts: Array[Rect2] = []
		for key in ["ramp", "hole"]:
			var b: Rect2 = parts[key]
			if b.has_area():
				cuts.append(b.grow(RAIL_INSET))
		out.append_array(subtract_all(clipped, cuts))
	return out


## Šikmá navigační rampa z patra `f` do f + 1: 4 lokální 3D vrcholy (dolní hrana na podlaze patra f,
## horní na podlaze f + 1), prodloužené o `RAIL_INSET` k podestám. Prázdné, když rampa není.
static func ramp_quad(plan: Dictionary, f: int) -> PackedVector3Array:
	var st: Dictionary = plan["stairs"]
	if st.is_empty():
		return PackedVector3Array()
	var parts := Plan.stair_parts(st, f, int(plan["floors"]))
	var ramp: Rect2 = parts["ramp"]
	if not ramp.has_area():
		return PackedVector3Array()
	var along_x: bool = st["along_x"]
	var dir := int(parts["ramp_dir"])
	var y0 := float(f) * Plan.FLOOR_H
	var y1 := y0 + Plan.FLOOR_H
	var lo := ramp.grow(-RAIL_INSET)
	# Napříč nesmí přesahovat navigaci podest (u zdi je okraj NAV_INSET, ne RAIL_INSET).
	var room_rect: Rect2 = plan["rooms"][int(st["room"])]["rect"]
	lo = lo.intersection(room_rect.grow(-NAV_INSET))
	# Podél osy: s0 = začátek (dole při dir +1), s1 = konec.
	var s0 := (ramp.position.x if along_x else ramp.position.y) - RAIL_INSET
	var s1 := (ramp.end.x if along_x else ramp.end.y) + RAIL_INSET
	var c0 := lo.position.y if along_x else lo.position.x
	var c1 := lo.end.y if along_x else lo.end.x
	var bottom := s0 if dir > 0 else s1
	var top := s1 if dir > 0 else s0
	var p := func(s: float, c: float, y: float) -> Vector3:
		return Vector3(s, y, c) if along_x else Vector3(c, y, s)
	return PackedVector3Array([p.call(bottom, c0, y0), p.call(bottom, c1, y0), p.call(top, c1, y1),
		p.call(top, c0, y1)])


## Fyzická rampa: {center (lokální 3D), size, angle (rad kolem osy napříč), along_x}.
static func ramp_box(plan: Dictionary, f: int) -> Dictionary:
	var st: Dictionary = plan["stairs"]
	if st.is_empty():
		return {}
	var parts := Plan.stair_parts(st, f, int(plan["floors"]))
	var ramp: Rect2 = parts["ramp"]
	if not ramp.has_area():
		return {}
	var along_x: bool = st["along_x"]
	var run := ramp.size.x if along_x else ramp.size.y
	var width := ramp.size.y if along_x else ramp.size.x
	var slope := atan2(Plan.FLOOR_H, run)
	var c := ramp.get_center()
	var length := sqrt(run * run + Plan.FLOOR_H * Plan.FLOOR_H)
	var y := float(f) * Plan.FLOOR_H + Plan.FLOOR_H * 0.5 - SLAB_T * 0.5 / cos(slope)
	var dir := float(int(parts["ramp_dir"]))
	# Kladné otočení kolem Z zvedá konec +x, kladné kolem X sklání konec +z.
	var basis := Basis(Vector3.BACK, slope * dir) if along_x else Basis(Vector3.RIGHT, -slope * dir)
	var size := Vector3(length, SLAB_T, width) if along_x else Vector3(width, SLAB_T, length)
	return {"center": Vector3(c.x, y, c.y), "size": size, "basis": basis, "slope": slope}


## Zábradlí schodiště na patře `f`: úsečky (lokální 2D) [a, b]. Mezi pruhy po celé délce, mezi pruhy
## a uličkou, a na konci díry, odkud není výstup z rampy.
static func rails(plan: Dictionary, f: int) -> Array:
	var st: Dictionary = plan["stairs"]
	if st.is_empty():
		return []
	var parts := Plan.stair_parts(st, f, int(plan["floors"]))
	var out: Array = []
	var along_x: bool = st["along_x"]
	var lanes: Array[Rect2] = []
	for key in ["ramp", "hole"]:
		if (parts[key] as Rect2).has_area():
			lanes.append(parts[key])
	for l: Rect2 in parts["floor_lanes"]:
		lanes.append(l)
	if lanes.size() < 2:
		return out
	var a: Rect2 = lanes[0]
	var b: Rect2 = lanes[1]
	var lane_box := a.merge(b)
	# Dělicí čára mezi pruhy a hrana k uličce / zbytku obdélníku.
	if along_x:
		var mid := a.end.y if a.position.y < b.position.y else b.end.y
		out.append([Vector2(lane_box.position.x, mid), Vector2(lane_box.end.x, mid)])
	else:
		var mid := a.end.x if a.position.x < b.position.x else b.end.x
		out.append([Vector2(mid, lane_box.position.y), Vector2(mid, lane_box.end.y)])
	var aisle: Rect2 = parts["aisle"]
	if aisle.has_area():
		if along_x:
			var y := lane_box.end.y if aisle.position.y >= lane_box.end.y - 0.01 else lane_box.position.y
			out.append([Vector2(lane_box.position.x, y), Vector2(lane_box.end.x, y)])
		else:
			var x := lane_box.end.x if aisle.position.x >= lane_box.end.x - 0.01 else lane_box.position.x
			out.append([Vector2(x, lane_box.position.y), Vector2(x, lane_box.end.y)])
	var hole: Rect2 = parts["hole"]
	if hole.has_area():
		# Rampa z patra pod končí na straně podle svého směru; opačný konec díry je sráz.
		var below := Plan.stair_parts(st, f - 1, int(plan["floors"]))
		var dir := int(below["ramp_dir"])
		if along_x:
			var x := hole.position.x if dir > 0 else hole.end.x
			out.append([Vector2(x, hole.position.y), Vector2(x, hole.end.y)])
		else:
			var y := hole.position.y if dir > 0 else hole.end.y
			out.append([Vector2(hole.position.x, y), Vector2(hole.end.x, y)])
	return out


## Pás navigace ve dveřích mezi dvěma místnostmi (lokální 2D): šířka otvoru bez poloměru agenta na každé
## straně, hloubka od navigace jedné místnosti k druhé (`NAV_INSET` na obě strany).
static func door_strip(door: Dictionary) -> Rect2:
	var a: Vector2 = door["a"]
	var b: Vector2 = door["b"]
	var n: Vector2 = door["normal"]
	var c := (a + b) * 0.5
	var half_w := maxf(a.distance_to(b) * 0.5 - AGENT_R, 0.05)
	var dir := (b - a).normalized()
	var p0 := c - dir * half_w - n * NAV_INSET
	var p1 := c + dir * half_w + n * NAV_INSET
	return Rect2(p0.min(p1), (p1 - p0).abs())


## Body odkazu navigace vstupních dveří (lokální 2D): uvnitř na okraji navigace místnosti, venku za zdí.
static func entry_link(door: Dictionary, outside: float = 0.9) -> Array[Vector2]:
	var a: Vector2 = door["a"]
	var b: Vector2 = door["b"]
	var n: Vector2 = door["normal"]
	var c := (a + b) * 0.5
	return [c - n * (NAV_INSET + 0.15), c + n * outside]


## Vrcholy obdélníku na navigaci ve výšce `y` (po směru hodinových ručiček shora: +x vpravo, +z dolů).
static func quad(r: Rect2, y: float) -> PackedVector3Array:
	return PackedVector3Array([Vector3(r.position.x, y, r.position.y), Vector3(r.end.x, y, r.position.y),
		Vector3(r.end.x, y, r.end.y), Vector3(r.position.x, y, r.end.y)])
