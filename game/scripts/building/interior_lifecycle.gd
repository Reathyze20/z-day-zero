extends RefCounted
## Životní cyklus interiérů ve městě (0.0.12 Pilot ve městě, pravidla 4 a 7; interiery.md 40–45).
## Čistá logika bez scény: kdo vzniká, kdo zaniká a kterou zombii přestěhovat před dveře.
## Záznam budovy (`entries`): {id, dist (m po zemi k nejbližším vstupním dveřím od nejbližšího hráče),
## alive (interiér žije nebo se staví), busy (je v něm hráč nebo zombie), home (`safe_home`)}.

const Brain := preload("res://scripts/zombie/zombie_brain.gd")
const Plan := preload("res://scripts/building/building_plan.gd")
const View := preload("res://scripts/building/building_view.gd")
const Build := preload("res://scripts/building/building_build.gd")


## Záznamy pro `step` z budov plánu města (`CityPlan` budovy s `doors` [[poloha, normála], …]).
## `alive` a `busy` jsou množiny id (Dictionary id → true), `home_id` −1 = bez domova.
static func entries(buildings: Array, players: PackedVector2Array, alive: Dictionary, busy: Dictionary,
		home_id: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for b: Dictionary in buildings:
		var id := int(b["id"])
		out.append({"id": id, "dist": door_distance(b["doors"], players), "alive": alive.has(id),
			"busy": busy.has(id), "home": id == home_id})
	return out


## Nejkratší vzdálenost po zemi od kteréhokoli hráče ke kterýmkoli dveřím ([[Vector2 poloha, normála], …]).
static func door_distance(doors: Array, players: PackedVector2Array) -> float:
	var best := INF
	for d: Array in doors:
		var p: Vector2 = d[0]
		for pl in players:
			best = minf(best, p.distance_to(pl))
	return best


## Jeden krok cyklu: {spawn: [id] od nejbližšího, drop: [id]}.
## Zánik za `drop_r` (ne domov, ne obsazený), vznik blíž než `spawn_r`. Nejvýš `max_n` živých mimo domov;
## když chce vzniknout bližší a místo není, zanikne nejvzdálenější neobsazený (interiery.md 41).
static func step(list: Array[Dictionary], spawn_r: float, drop_r: float, max_n: int) -> Dictionary:
	var drop: Array[int] = []
	var spawn: Array[int] = []
	## Živé mimo domov, které můžou zaniknout kvůli místu (neobsazené), od nejvzdálenějšího.
	var spare: Array[Dictionary] = []
	var count := 0
	var wanted: Array[Dictionary] = []
	for e: Dictionary in list:
		var home := bool(e["home"])
		if bool(e["alive"]):
			if home:
				continue
			if not bool(e["busy"]) and float(e["dist"]) > drop_r:
				drop.append(int(e["id"]))
				continue
			count += 1
			if not bool(e["busy"]):
				spare.append(e)
		elif float(e["dist"]) < spawn_r:
			wanted.append(e)
	spare.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["dist"]) > float(b["dist"]))
	wanted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["dist"]) < float(b["dist"]))
	# Přebytek (např. po snížení `max_n` v F1): zanikají nejvzdálenější neobsazené.
	while count > max_n and not spare.is_empty():
		drop.append(int(spare.pop_front()["id"]))
		count -= 1
	for e: Dictionary in wanted:
		if bool(e["home"]):
			spawn.append(int(e["id"]))
			continue
		if count < max_n:
			spawn.append(int(e["id"]))
			count += 1
		elif not spare.is_empty() and float(spare[0]["dist"]) > float(e["dist"]):
			drop.append(int(spare.pop_front()["id"]))
			spawn.append(int(e["id"]))
	return {"spawn": spawn, "drop": drop}


# --- Pravidlo 7: zombie v opuštěném interiéru -----------------------------------------------------

## Klidná zombie (ne CHASE ani SEARCH) smí být přestěhována před dveře.
static func is_calm(state: int) -> bool:
	return state != Brain.State.CHASE and state != Brain.State.SEARCH


## Časovač vystěhování: roste, když je interiér za `drop_r` (`far`), zombie je klidná a nikdo ji nevidí.
## Jinak začíná od nuly.
static func evict_timer(timer: float, dt: float, far: bool, calm: bool, seen: bool) -> float:
	return timer + dt if far and calm and not seen else 0.0


static func should_evict(timer: float, evict_s: float) -> bool:
	return timer >= evict_s


## Index nejbližšího východu (venkovní bod vstupních dveří), který je mimo dohled (`hidden[i]`),
## −1 = všechny v dohledu (počká se). Shoda: dřívější index.
static func pick_exit(exits: PackedVector2Array, from: Vector2, hidden: Array) -> int:
	var best := -1
	var best_d := INF
	for i in exits.size():
		if not bool(hidden[i]):
			continue
		var d := exits[i].distance_to(from)
		if d < best_d:
			best_d = d
			best = i
	return best


## Je bod ve světě uvnitř budovy? `xform` = `Interior.frame_transform(plan["frame"])`. Půdorys a výška pater
## (o metr pod podlahou ještě uvnitř, stejně jako `Interior.covers`).
static func contains(plan: Dictionary, xform: Transform3D, world: Vector3) -> bool:
	var l := xform.affine_inverse() * world
	return View.is_inside(plan, Vector2(l.x, l.z)) and l.y > -1.0 and l.y < float(plan["floors"]) * Plan.FLOOR_H


## Venkovní body vstupních dveří ve světě: [{pos: Vector3, yaw: natočení ven od budovy (dopředu je −Z)}].
static func entry_exits(plan: Dictionary, xform: Transform3D) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d: Dictionary in plan["doors"]:
		if not bool(d["entry"]):
			continue
		var p: Vector2 = Build.entry_link(d)[1]
		var n: Vector2 = d["normal"]
		var wn := xform.basis * Vector3(n.x, 0.0, n.y)
		out.append({"pos": xform * Vector3(p.x, 0.0, p.y), "yaw": atan2(-wn.x, -wn.z)})
	return out


## F3 (pravidlo 29): id budovy pod paprskem kamery (`origin`, směr `dir`). Bere nejbližší zásah střechy
## (rovina ve výšce budovy uvnitř půdorysu), jinak budovu, do které padne paprsek na zemi; -1 = žádná.
static func building_under_ray(buildings: Array, origin: Vector3, dir: Vector3) -> int:
	if dir.y >= -0.0001:
		return -1
	var best := -1
	var best_t := INF
	for b: Dictionary in buildings:
		var ring: PackedVector2Array = b["ring"]
		for h: float in [float(b["height"]), 0.0]:
			var t := (h - origin.y) / dir.y
			if t < 0.0 or t >= best_t:
				continue
			var p := origin + dir * t
			if Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), ring):
				best = int(b["id"])
				best_t = t
	return best
