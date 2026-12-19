extends RefCounted
## Co je z budovy vidět (Interiéry, pravidla 33–39): patro hráče s hysterezí, viditelné části (patra,
## střecha), kryty místností (FULL / PEEK / HIDDEN) a zdi mezi kamerou a hráčem. Bez scény, jen
## `static func`. Vše v rámu plánu (lokální x, z = 2D x, y).
##
## Návrh pro sjednocení se Smysly: kryt místnosti je jen „krytí oblasti“ (barva + alfa). Až `ViewField`
## dostane ztmavení za překážkami, obě vrstvy budou plnit jeden zdroj pravdy o viditelnosti (oblast →
## krytí) se společnou barvou `tune_room_cover_color`; tato logika pak jen dodá oblasti místností.

const Plan := preload("res://scripts/building/building_plan.gd")

enum View { FULL, PEEK, HIDDEN }

## Hystereze přepnutí patra při cestě dolů (pravidlo 35), m.
const FLOOR_HYSTERESIS: float = 0.3
## Poloviční šířka „průhledu“ od kamery k hráči (tělo hráče), m.
const SIGHT_HALF_WIDTH: float = 0.5


## Pravidlo 35: patro hráče. Nahoru se přepne, když nohy (`y` nad přízemím budovy) překročí
## `switch_h` nad podlahou patra, dolů o `FLOOR_HYSTERESIS` níž. `current` je dosavadní patro.
static func floor_index(y: float, current: int, floors: int, switch_h: float) -> int:
	var f := clampi(current, 0, maxi(floors - 1, 0))
	while f + 1 < floors and y > float(f) * Plan.FLOOR_H + switch_h:
		f += 1
	while f > 0 and y < float(f - 1) * Plan.FLOOR_H + switch_h - FLOOR_HYSTERESIS:
		f -= 1
	return f


## Pravidla 33–34: viditelnost pater a střechy. Pole délky `floors + 1`, poslední prvek je střecha.
## Hráč venku: vše; uvnitř: patra do `player_floor` včetně, střecha a vyšší patra skrytá.
static func visible_parts(floors: int, player_floor: int, inside: bool) -> Array[bool]:
	var out: Array[bool] = []
	for f in floors:
		out.append(not inside or f <= player_floor)
	out.append(not inside)
	return out


## Je bod (lokální 2D) v půdorysu budovy (místnosti a plná hmota)?
static func is_inside(plan: Dictionary, p: Vector2) -> bool:
	return room_at(plan, p) >= 0 or _in_solid(plan, p)


## Index místnosti, ve které leží bod (lokální 2D), jinak −1.
static func room_at(plan: Dictionary, p: Vector2) -> int:
	var rooms: Array = plan["rooms"]
	for i in rooms.size():
		var r: Rect2 = rooms[i]["rect"]
		if p.x >= r.position.x and p.x <= r.end.x and p.y >= r.position.y and p.y <= r.end.y:
			return i
	return -1


static func _in_solid(plan: Dictionary, p: Vector2) -> bool:
	for s: Rect2 in plan["solid"]:
		if s.has_point(p):
			return true
	return false


## Pravidlo 37: kryt každé místnosti patra. `open_doors` = {index dveří: true} otevřených dveří v patře,
## `peek` = varianta P2 (sousední místnost otevřenými dveřmi je PEEK, v P1 HIDDEN).
## Hráč mimo místnost (−1): všechny HIDDEN.
static func visible_rooms(plan: Dictionary, player_room: int, open_doors: Dictionary, peek: bool) -> Dictionary:
	var out := {}
	var rooms: Array = plan["rooms"]
	for i in rooms.size():
		out[i] = View.HIDDEN
	if player_room < 0 or player_room >= rooms.size():
		return out
	out[player_room] = View.FULL
	if not peek:
		return out
	var doors: Array = plan["doors"]
	for di: int in open_doors:
		if not bool(open_doors[di]) or di < 0 or di >= doors.size():
			continue
		var r: Array = doors[di]["rooms"]
		if int(r[1]) < 0:
			continue
		if int(r[0]) == player_room:
			out[int(r[1])] = View.PEEK
		elif int(r[1]) == player_room:
			out[int(r[0])] = View.PEEK
	return out


## Krytí krytu podle pohledu (0 = bez krytu).
static func cover_alpha(view: int, cover_alpha_value: float, peek_alpha: float) -> float:
	if view == View.PEEK:
		return peek_alpha
	if view == View.HIDDEN:
		return cover_alpha_value
	return 0.0


## Pravidlo 36: indexy zdí (`plan["walls"]`), které leží mezi kamerou a hráčem v 2D průmětu
## (pás šířky 2 × `SIGHT_HALF_WIDTH` od hráče ke kameře). Bez ohledu na úhel kamery (Q/R).
static func walls_between(plan: Dictionary, camera: Vector2, player: Vector2) -> Array[int]:
	var out: Array[int] = []
	var walls: Array = plan["walls"]
	var dir := camera - player
	if dir.length() < 0.001:
		return out
	var side := Vector2(-dir.y, dir.x).normalized() * SIGHT_HALF_WIDTH
	for i in walls.size():
		var a: Vector2 = walls[i]["a"]
		var b: Vector2 = walls[i]["b"]
		if _seg_hit(player, camera, a, b) or _seg_hit(player + side, camera + side, a, b) \
				or _seg_hit(player - side, camera - side, a, b):
			out.append(i)
	return out


static func _seg_hit(p1: Vector2, p2: Vector2, q1: Vector2, q2: Vector2) -> bool:
	return Geometry2D.segment_intersects_segment(p1, p2, q1, q2) != null


## Pravidlo 39: postava se ukáže jako obrys, když ji hráč vidí (`ViewField`) a zakrývá ji střecha
## nebo kryt místnosti (`covered`). Nevidí-li ji, zůstává skrytá (rozhoduje jen `ViewField`).
static func silhouette(seen: bool, covered: bool) -> bool:
	return seen and covered
