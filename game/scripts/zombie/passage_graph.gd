extends RefCounted
## Sluch po průchodech (zivy_svet, pravidla 35–37): čistá logika bez scény.
##
## Prostor je venek (`OUTSIDE`) nebo místnost patra budovy (`Plan.room_id`). Průchod spojuje dva prostory
## (dveře, okno, schodiště): `{"id", "pos" (Vector3), "normal" (Vector3, u schodiště nula), "a", "b"}`.
## Hluk mezi prostory jde jen po průchodech; zavřený nebo zatlučený průchod násobí dosah faktorem
## (`tune_hear_closed_passage_factor`). Uvnitř prostoru se měří vzdušnou čarou.

const Plan := preload("res://scripts/building/building_plan.gd")
const View := preload("res://scripts/building/building_view.gd")

const OUTSIDE: String = "out"
## Výška bodu průchodu nad podlahou patra (střed dveří a okna).
const PASSAGE_Y: float = 1.0
## Krok výšky cíle u průchodu, m.
const TARGET_Y_STEP: float = 0.25


## Nejslyšitelnější cesta hluku ze `src` (prostor `src_space`) k posluchači `dst` (prostor `dst_space`).
## `closed`: id průchodu → true, když je zavřený nebo zatlučený. Prázdný slovník = neslyší (dosah
## nestačí nebo prostory nespojuje žádný průchod). Jinak `passage` (index posledního průchodu, kterým
## zvuk vešel do prostoru posluchače), `length` (délka po grafu), `air` (vzdušná vzdálenost),
## `reach` (dosah zkrácený zavřenými průchody) a `closed` (jejich počet).
static func route(passages: Array, closed: Dictionary, src_space: String, src: Vector3, dst_space: String,
		dst: Vector3, reach: float, closed_factor: float) -> Dictionary:
	# Dijkstra po stavech (průchod, strana, počet zavřených). Stav, jehož délka přesáhne dosah zkrácený
	# dosavadními zavřenými průchody, se zahodí: délka i počet zavřených jen rostou.
	var dist := {}
	var info := {}
	var open: Array[String] = []
	for i in passages.size():
		var p: Dictionary = passages[i]
		if String(p["a"]) == src_space or String(p["b"]) == src_space:
			_relax(dist, info, open, passages, closed, i, src_space, src.distance_to(p["pos"]), 0,
				reach, closed_factor)
	var best := {}
	var best_score := INF
	while not open.is_empty():
		var key := _pop_min(open, dist)
		var st: Dictionary = info[key]
		var i := int(st["i"])
		var here := String(st["space"])
		var d := float(dist[key])
		var k := int(st["k"])
		var pos: Vector3 = passages[i]["pos"]
		if here == dst_space:
			var total := d + pos.distance_to(dst)
			var cap := reach * pow(closed_factor, k)
			# Nejslyšitelnější = nejmenší podíl délky a zkráceného dosahu.
			if total <= cap and total / cap < best_score:
				best_score = total / cap
				best = {"passage": i, "length": total, "air": src.distance_to(dst), "reach": cap, "closed": k}
			continue
		for j in passages.size():
			if j == i:
				continue
			var q: Dictionary = passages[j]
			if String(q["a"]) == here or String(q["b"]) == here:
				_relax(dist, info, open, passages, closed, j, here, d + pos.distance_to(q["pos"]), k,
					reach, closed_factor)
	return best


## Projde průchod `i` z prostoru `from` s délkou `d`; uloží stav, když je kratší a dosah ještě stačí.
static func _relax(dist: Dictionary, info: Dictionary, open: Array[String], passages: Array, closed: Dictionary,
		i: int, from: String, d: float, k: int, reach: float, closed_factor: float) -> void:
	var p: Dictionary = passages[i]
	var nk := k + (1 if bool(closed.get(String(p["id"]), false)) else 0)
	if d > reach * pow(closed_factor, nk):
		return
	var to := String(p["b"]) if String(p["a"]) == from else String(p["a"])
	var key := "%d|%s|%d" % [i, to, nk]
	if dist.has(key) and float(dist[key]) <= d:
		return
	if not dist.has(key) or not open.has(key):
		open.append(key)
	dist[key] = d
	info[key] = {"i": i, "space": to, "k": nk}


static func _pop_min(open: Array[String], dist: Dictionary) -> String:
	var bi := 0
	for n in range(1, open.size()):
		if float(dist[open[n]]) < float(dist[open[bi]]):
			bi = n
	var key := open[bi]
	open.remove_at(bi)
	return key


## Pravidlo 36: cíl INVESTIGATE = průchod posunutý o `offset` po normále na stranu posluchače, ve výšce
## posluchače zaokrouhlené na `TARGET_Y_STEP` (opakovaný hluk ze stejného průchodu dá stejný cíl a cesta se
## nepřepočítá; schodiště nemá normálu, cíl je jeho střed).
static func target(passage: Dictionary, listener: Vector3, offset: float) -> Vector3:
	var pos: Vector3 = passage["pos"]
	var n: Vector3 = passage["normal"]
	var side := signf((listener - pos).dot(n))
	var out := pos + n * side * offset
	return Vector3(out.x, snappedf(listener.y, TARGET_Y_STEP), out.z)


## Id schodiště z patra `f` do `f + 1`.
static func stairs_id(plan: Dictionary, f: int) -> String:
	return "%s:%d:s" % [plan["id"], f]


## Pravidlo 38: průchody budovy v lokálních souřadnicích plánu, předpočítané při stavbě interiéru.
static func plan_passages(plan: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var floors := int(plan["floors"])
	var doors: Array = plan["doors"]
	var windows: Array = plan["windows"]
	var stairs: Dictionary = plan["stairs"]
	for f in floors:
		var y := float(f) * Plan.FLOOR_H + PASSAGE_Y
		for di in Plan.doors_on_floor(plan, f):
			var d: Dictionary = doors[di]
			var rooms: Array = d["rooms"]
			var b := OUTSIDE if int(rooms[1]) < 0 else Plan.room_id(plan, f, int(rooms[1]))
			out.append(_passage(Plan.door_id(plan, f, di), d, y, Plan.room_id(plan, f, int(rooms[0])), b))
		for wi in windows.size():
			var w: Dictionary = windows[wi]
			out.append(_passage(Plan.window_id(plan, f, wi), w, y, Plan.room_id(plan, f, int(w["room"])), OUTSIDE))
		if not stairs.is_empty() and f < floors - 1:
			var c := Plan.rect_m(stairs["rect"]).get_center()
			var sr := int(stairs["room"])
			out.append({"id": stairs_id(plan, f), "pos": Vector3(c.x, float(f) * Plan.FLOOR_H + Plan.FLOOR_H * 0.5, c.y),
				"normal": Vector3.ZERO, "a": Plan.room_id(plan, f, sr), "b": Plan.room_id(plan, f + 1, sr)})
	return out


static func _passage(id: String, o: Dictionary, y: float, a: String, b: String) -> Dictionary:
	var mid: Vector2 = (o["a"] + o["b"]) * 0.5
	var n: Vector2 = o["normal"]
	return {"id": id, "pos": Vector3(mid.x, y, mid.y), "normal": Vector3(n.x, 0.0, n.y).normalized(), "a": a, "b": b}


## Prostor bodu v lokálních souřadnicích plánu: venek, místnost patra, nebo "" (v půdorysu mimo
## místnost, např. plná hmota; pak platí sluch vzdušnou čarou).
static func space_of(plan: Dictionary, local: Vector3) -> String:
	var floors := int(plan["floors"])
	var p := Vector2(local.x, local.z)
	if local.y < -1.0 or local.y > float(floors) * Plan.FLOOR_H or not View.is_inside(plan, p):
		return OUTSIDE
	var r := View.room_at(plan, p)
	if r < 0:
		return ""
	return Plan.room_id(plan, clampi(int(floor((local.y + 0.5) / Plan.FLOOR_H)), 0, floors - 1), r)


## Pravidlo 37: je průchod `id` pro zombii (její `memo`) ještě nedosažitelný? Blok platí do `until`
## a jen ve stejné verzi světa `world` (iterace navigační mapy: dveře, barikáda, nový interiér).
static func blocked(memo: Dictionary, id: String, now: float, world: int) -> bool:
	var e: Dictionary = memo.get(id, {})
	return not e.is_empty() and now < float(e["until"]) and int(e["world"]) == world


## Označí průchod jako nedosažitelný na `retry` s.
static func mark_unreachable(memo: Dictionary, id: String, now: float, retry: float, world: int) -> void:
	memo[id] = {"until": now + retry, "world": world}


## Hluk přišel průchodem `id`: blok jiných průchodů končí (nový hluk z jiného průchodu).
static func heard_via(memo: Dictionary, id: String) -> void:
	for key: String in memo.keys():
		if key != id:
			memo.erase(key)
