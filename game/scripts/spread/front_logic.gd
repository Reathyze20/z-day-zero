class_name FrontLogic
extends RefCounted
## Fronta nákazy (0.0.9a, sireni.md pravidla 28–38): jedna vlna, která jde zónu po zóně.
## Čistá logika: pozice hlavy po trase, výběr cíle, odpad a přidávání členů, tlumení hluku.

const Model := preload("res://scripts/spread/spread_model.gd")

enum Phase { GATHER, MOVE, DONE }
## Druh zdroje hluku jako `ZombieBrain.NoiseSource` (WORLD, SELF, PLAYER, ZOMBIE, OTHER).
const SRC_SELF: int = 1
const SRC_ZOMBIE: int = 3
## O kolik dál než `tune_front_pass_dist` musí hlava odejít, aby fronta „prošla“ (pravidlo 57), m.
const PASS_AWAY_EXTRA: float = 20.0


## Fronta vyrazí ze zóny `from_id` po `tune_front_gather_s`.
static func new_front(graph: Dictionary, from_id: StringName, params: Dictionary) -> Dictionary:
	return {"phase": Phase.GATHER, "from": from_id, "to": &"", "route": PackedVector2Array(),
		"seg": 0, "head": ZoneGraph.center(graph, from_id), "gather_left": float(params["tune_front_gather_s"]),
		"entered": false, "dir": Vector2.RIGHT, "travelled": 0.0}


## Nepadlý soused. Dokud fronta neprošla kolem hráče, s nejmenším počtem kroků k zóně hráče (pravidlo 53),
## potom s nejvyšším `p`; při shodě rozhoduje pořadí ze seedu (pravidlo 28).
static func pick_target(graph: Dictionary, model: Dictionary, from_id: StringName) -> StringName:
	var toward: StringName = &"" if bool(model.get("passed", false)) else StringName(model.get("player_zone", &""))
	var best: StringName = &""
	var best_hops: int = 1 << 30
	var best_p: float = -1.0
	var best_rank: int = 1 << 30
	for n: StringName in ZoneGraph.neighbors(graph, from_id):
		if Model.is_fallen(model, n):
			continue
		var h: int = ZoneGraph.hops(graph, n, toward) if toward != &"" else 0
		var p: float = model["p"][n]
		var rank: int = (model["order_seed"] as Array).find(n)
		var better: bool = h < best_hops or (h == best_hops and (p > best_p + 0.000001
			or (absf(p - best_p) <= 0.000001 and rank < best_rank)))
		if better:
			best = n
			best_hops = h
			best_p = p
			best_rank = rank
	return best


## Trasa: center zóny → střed sdílené hrany → center cíle (pravidlo 30).
static func build_route(graph: Dictionary, a: StringName, b: StringName) -> PackedVector2Array:
	return PackedVector2Array([ZoneGraph.center(graph, a), ZoneGraph.shared_edge_mid(graph, a, b), ZoneGraph.center(graph, b)])


## Krok fronty. Vrátí události `{type: started | entered | done, from, to}`; vstup do zóny ji shodí.
static func step(front: Dictionary, model: Dictionary, graph: Dictionary, dt: float, params: Dictionary) -> Array:
	var events: Array = []
	if front["phase"] == Phase.DONE:
		return events
	var remaining: float = dt
	if front["phase"] == Phase.GATHER:
		front["gather_left"] = float(front["gather_left"]) - dt
		if float(front["gather_left"]) > 0.0:
			return events
		remaining = -float(front["gather_left"])
		if not _start_leg(front, model, graph, front["from"], events):
			return events
	var guard: int = 0
	while remaining > 0.0 and front["phase"] == Phase.MOVE and guard < 8:
		guard += 1
		var route: PackedVector2Array = front["route"]
		var seg: int = front["seg"]
		var goal: Vector2 = route[seg + 1]
		var head: Vector2 = front["head"]
		var dist: float = head.distance_to(goal)
		var reach: float = float(params["tune_front_speed"]) * remaining
		if reach < dist:
			front["head"] = head + head.direction_to(goal) * reach
			front["travelled"] = float(front["travelled"]) + reach
			remaining = 0.0
			break
		front["head"] = goal
		front["travelled"] = float(front["travelled"]) + dist
		remaining -= dist / maxf(0.001, float(params["tune_front_speed"]))
		if seg == 0:
			front["seg"] = 1
			front["dir"] = goal.direction_to(route[2]) if goal != route[2] else front["dir"]
			if not front["entered"]:
				front["entered"] = true
				if Model.force_fall(model, front["to"]):
					events.append({"type": "entered", "from": front["from"], "to": front["to"]})
		else:
			front["from"] = front["to"]
			if not _start_leg(front, model, graph, front["from"], events):
				break
	return events


static func _start_leg(front: Dictionary, model: Dictionary, graph: Dictionary, from_id: StringName, events: Array) -> bool:
	var target := pick_target(graph, model, from_id)
	if target == &"":
		front["phase"] = Phase.DONE
		events.append({"type": "done", "from": from_id, "to": &""})
		return false
	front["phase"] = Phase.MOVE
	front["to"] = target
	front["route"] = build_route(graph, from_id, target)
	front["seg"] = 0
	front["entered"] = false
	front["head"] = front["route"][0]
	front["dir"] = front["route"][0].direction_to(front["route"][1])
	events.append({"type": "started", "from": from_id, "to": target})
	return true


## Průchod kolem hráče (pravidlo 57) ze vzdálenosti hlavy od hráče. Stav drží `model` (`at_street`, `passed`).
## Vrátí &"at_street" (poprvé ≤ `tune_front_pass_dist`), &"passed" (potom > pass_dist + 20 m, jednou za běh) nebo &"".
static func pass_event(model: Dictionary, dist: float, params: Dictionary) -> StringName:
	if bool(model.get("passed", false)):
		return &""
	var near: float = float(params["tune_front_pass_dist"])
	if not bool(model.get("at_street", false)):
		if dist <= near:
			model["at_street"] = true
			return &"at_street"
		return &""
	if dist > near + PASS_AWAY_EXTRA:
		model["passed"] = true
		return &"passed"
	return &""


## Hluk se zdrojem zombie (a vlastní) frontu nikdy nestrhne ani nepřidá členy (pravidla 33, 35).
static func noise_can_pull(source_kind: int) -> bool:
	return source_kind != SRC_ZOMBIE and source_kind != SRC_SELF


## Tlumení hluku po generacích (pravidlo 87): generace 0 = hluk hráče / světa, každá další zombie
## hlásí o `factor` menší poloměr. `factor` 0 = zombie nerozptyluje vůbec.
static func attenuate(radius: float, generation: int, factor: float) -> float:
	return radius * pow(clampf(factor, 0.0, 1.0), float(generation))


## Člen fronty, který odpadl, se vrátí, je-li hlava blíž než `tune_front_rejoin_dist` (pravidlo 34).
static func should_rejoin(dist_to_head: float, params: Dictionary) -> bool:
	return dist_to_head < float(params["tune_front_rejoin_dist"])


## Rezident, kterého hluk hráče dostal do INVESTIGATE, se k frontě přidá, skončil-li blíž než
## `tune_front_pull_radius` od hlavy a není plno (pravidlo 35).
static func should_pull(dist_to_head: float, members: int, max_members: int, params: Dictionary) -> bool:
	var radius: float = float(params["tune_front_pull_radius"])
	return radius > 0.0 and dist_to_head < radius and members < max_members


## Kolik členů fronta nechá v zóně, kterou projde (pravidlo 36).
static func drop_count(members: int, params: Dictionary) -> int:
	return int(roundf(float(members) * float(params["tune_front_drop_share"])))


## Osobní boční odsazení člena v šířce fronty, deterministické z indexu (zlatý řez), v m.
static func member_offset(index: int, width: float) -> float:
	return (fposmod(float(index) * 0.6180339887, 1.0) - 0.5) * width


## Osobní zpoždění za hlavou v m (0–width): členové netvoří řadu.
static func member_lag(index: int, width: float) -> float:
	return fposmod(float(index) * 0.3819660113 + 0.17, 1.0) * width


## Osobní rychlostní koeficient 0,95–1,05.
static func member_speed_factor(index: int) -> float:
	return 0.95 + 0.1 * fposmod(float(index) * 0.7548776662, 1.0)


## Cíl bloudění člena: hlava s odsazením kolmo na směr a zpožděním vzad.
static func member_target(head: Vector2, dir: Vector2, index: int, width: float) -> Vector2:
	var side := Vector2(-dir.y, dir.x)
	return head + side * member_offset(index, width) - dir * member_lag(index, width)


## Běžné doplňování se zastaví, je-li hlava blíž než `tune_front_warn_dist` (pravidlo 42).
static func warns(dist_to_head: float, params: Dictionary) -> bool:
	return dist_to_head < float(params["tune_front_warn_dist"])


## Slyší hráč zvuk fronty (pravidlo 37)?
static func audible(dist_to_centroid: float, params: Dictionary) -> bool:
	return dist_to_centroid <= float(params["tune_front_audio_radius"])


## Leží bod v některém z obdélníků (domov hráče, kam cíle bloudění nevedou)?
static func inside_any(p: Vector2, rects: Array) -> bool:
	for r: Rect2 in rects:
		if r.has_point(p):
			return true
	return false


## Cíl uvnitř obdélníku (bez dveří by tam fronta vešla) se přesune k nejbližší hraně venku, o `margin` m dál.
static func keep_out(p: Vector2, rects: Array, margin: float) -> Vector2:
	for r: Rect2 in rects:
		if not r.has_point(p):
			continue
		var left: float = p.x - r.position.x
		var right: float = r.end.x - p.x
		var up: float = p.y - r.position.y
		var down: float = r.end.y - p.y
		var m: float = minf(minf(left, right), minf(up, down))
		if m == left:
			return Vector2(r.position.x - margin, p.y)
		if m == right:
			return Vector2(r.end.x + margin, p.y)
		if m == up:
			return Vector2(p.x, r.position.y - margin)
		return Vector2(p.x, r.end.y + margin)
	return p

