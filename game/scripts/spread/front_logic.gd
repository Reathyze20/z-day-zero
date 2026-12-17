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
## Kotva na ulici jen do této vzdálenosti od hráče, jinak poloha hráče (pravidlo 54), m.
const ANCHOR_STREET_MAX: float = 30.0
## Odstup bodů trasy od obdélníku domova, m.
const HOME_MARGIN: float = 2.0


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


## Nejbližší bod os ulic k `p`: `{point, street, seg, dist}`, prázdný slovník bez ulic.
static func nearest_on_streets(streets: Array, p: Vector2) -> Dictionary:
	var best := {}
	var best_d: float = INF
	for si in streets.size():
		var pts: PackedVector2Array = streets[si]
		for i in pts.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])
			var d: float = q.distance_to(p)
			if d < best_d - 0.000001:
				best_d = d
				best = {"point": q, "street": si, "seg": i, "dist": d}
	return best


## Kotva (pravidlo 54). `homes` = [{rect: Rect2, door: Vector2}]: hráč v obdélníku domova → bod ulice nejbližší
## dveřím; jinak bod ulice nejbližší hráči do `ANCHOR_STREET_MAX` m, jinak poloha hráče. Nikdy v domově.
static func anchor(streets: Array, player: Vector2, homes: Array) -> Vector2:
	var rects: Array = []
	var from: Vector2 = player
	var any_dist: bool = false
	for h: Dictionary in homes:
		rects.append(h["rect"])
		if (h["rect"] as Rect2).has_point(player):
			from = h["door"]
			any_dist = true
	var near := nearest_on_streets(streets, from)
	var result: Vector2 = player
	if not near.is_empty() and (any_dist or float(near["dist"]) <= ANCHOR_STREET_MAX):
		result = near["point"]
	return keep_out(result, rects, HOME_MARGIN)


## Přechod mezi zónami (pravidlo 56): průsečík osy ulice se sdílenou hranou nejbližší úsečce `from_pt` → `toward`;
## když hranu žádná ulice neprotíná, střed sdílené hrany.
static func crossing(graph: Dictionary, a: StringName, b: StringName, from_pt: Vector2, toward: Vector2) -> Vector2:
	var edge := ZoneGraph.shared_edge(graph, a, b)
	if edge.size() < 2:
		return ZoneGraph.shared_edge_mid(graph, a, b)
	var best: Vector2 = ZoneGraph.shared_edge_mid(graph, a, b)
	var best_d: float = INF
	for raw: Variant in graph.get("streets", []):
		var pts: PackedVector2Array = raw
		for i in pts.size() - 1:
			var hit: Variant = Geometry2D.segment_intersects_segment(pts[i], pts[i + 1], edge[0], edge[1])
			if hit == null:
				continue
			var q: Vector2 = hit
			var d: float = q.distance_to(Geometry2D.get_closest_point_to_segment(q, from_pt, toward))
			if d < best_d - 0.000001:
				best_d = d
				best = q
	return best


## Bod `dist` m po téže ulici od bodu `near` (výsledek `nearest_on_streets`) směrem, který se vzdaluje od `away_from`.
## Na konci ulice se zastaví.
static func along_street(streets: Array, near: Dictionary, away_from: Vector2, dist: float) -> Vector2:
	var pts: PackedVector2Array = streets[int(near["street"])]
	var seg: int = near["seg"]
	var at: Vector2 = near["point"]
	# Směr dopředu = k bodu seg + 1, dozadu = k bodu seg; vybere ten, který vede dál od vstupu.
	var fwd_dir := at.direction_to(pts[seg + 1]) if at != pts[seg + 1] else pts[seg].direction_to(pts[seg + 1])
	var forward: bool = (at + fwd_dir).distance_to(away_from) >= (at - fwd_dir).distance_to(away_from)
	var left: float = dist
	var idx: int = seg + 1 if forward else seg
	var step: int = 1 if forward else -1
	while left > 0.0 and idx >= 0 and idx < pts.size():
		var d: float = at.distance_to(pts[idx])
		if d >= left:
			return at + at.direction_to(pts[idx]) * left
		left -= d
		at = pts[idx]
		idx += step
	return at


## Body trasy v cílové zóně (pravidla 55–56): s kotvou kotva a bod `tune_front_overshoot` m dál po téže ulici
## (od vstupu `entry`), jinak bod ulice nejbližší `center` (leží-li v zóně), jinak `center`.
static func zone_waypoints(graph: Dictionary, to_id: StringName, entry: Vector2, anchor_pt: Vector2, params: Dictionary) -> PackedVector2Array:
	var streets: Array = graph.get("streets", [])
	var out := PackedVector2Array()
	if anchor_pt != Vector2.INF:
		out.append(anchor_pt)
		var near := nearest_on_streets(streets, anchor_pt)
		var over: float = float(params.get("tune_front_overshoot", 0.0))
		if not near.is_empty() and float(near["dist"]) <= 0.5 and over > 0.0:
			out.append(along_street(streets, near, entry, over))
		return out
	var c := ZoneGraph.center(graph, to_id)
	var near_c := nearest_on_streets(streets, c)
	if not near_c.is_empty() and Geometry2D.is_point_in_polygon(near_c["point"], graph["zones"][to_id]["polygon"]):
		out.append(near_c["point"])
	else:
		out.append(c)
	return out


## Trasa etapy z `from_id` do `to_id` od hlavy: hlava → přechod → body v cílové zóně (pravidla 55–56).
## Kotva `Vector2.INF` = bez kotvy. Žádný bod neleží v obdélníku domova (35a).
static func route_waypoints(graph: Dictionary, from_id: StringName, to_id: StringName, head: Vector2,
		anchor_pt: Vector2, params: Dictionary) -> PackedVector2Array:
	var toward: Vector2 = anchor_pt if anchor_pt != Vector2.INF else ZoneGraph.center(graph, to_id)
	var entry := crossing(graph, from_id, to_id, head, toward)
	var route := PackedVector2Array([head, entry])
	route.append_array(zone_waypoints(graph, to_id, entry, anchor_pt, params))
	return _keep_route_out(graph, route)


static func _keep_route_out(graph: Dictionary, route: PackedVector2Array) -> PackedVector2Array:
	var rects: Array = []
	for h: Dictionary in graph.get("homes", []):
		rects.append(h["rect"])
	if rects.is_empty():
		return route
	for i in route.size():
		route[i] = keep_out(route[i], rects, HOME_MARGIN)
	return route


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
		if not _start_leg(front, model, graph, front["from"], events, params):
			return events
	var guard: int = 0
	while remaining > 0.0 and front["phase"] == Phase.MOVE and guard < 16:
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
		if seg == 0 and not front["entered"]:
			front["entered"] = true
			if Model.force_fall(model, front["to"]):
				events.append({"type": "entered", "from": front["from"], "to": front["to"]})
			if _fix_anchor(front, model, graph, goal, params):
				continue  # nová trasa začíná přechodem, na kterém hlava stojí: další cíl je kotva
		if seg + 2 < route.size():
			front["seg"] = seg + 1
			var nxt: Vector2 = route[seg + 2]
			front["dir"] = route[seg + 1].direction_to(nxt) if route[seg + 1] != nxt else front["dir"]
		else:
			front["from"] = front["to"]
			if not _start_leg(front, model, graph, front["from"], events, params):
				break
	return events


## Kotva při vstupu do zóny hráče (pravidlo 54): jednou, z `model.player_pos`; trasa se přestaví od přechodu
## (`seg` 0, hlava stojí na prvním bodu). Vrátí true, když kotvu určila.
static func _fix_anchor(front: Dictionary, model: Dictionary, graph: Dictionary, entry: Vector2, params: Dictionary) -> bool:
	if bool(model.get("passed", false)) or model.has("anchor") or not model.has("player_pos"):
		return false
	if front["to"] != StringName(model.get("player_zone", &"")):
		return false
	var a := anchor(graph.get("streets", []), model["player_pos"], graph.get("homes", []))
	model["anchor"] = a
	var route := PackedVector2Array([entry])
	route.append_array(zone_waypoints(graph, front["to"], entry, a, params))
	front["route"] = _keep_route_out(graph, route)
	front["seg"] = 0
	return true


## Kam míří přechod do `target`: k (předběžné) kotvě v zóně hráče, jinak k `center` cíle (pravidlo 56).
static func _toward(model: Dictionary, graph: Dictionary, target: StringName) -> Vector2:
	if model.has("anchor"):
		return model["anchor"]
	if not bool(model.get("passed", false)) and target == StringName(model.get("player_zone", &"")) and model.has("player_pos"):
		return anchor(graph.get("streets", []), model["player_pos"], graph.get("homes", []))
	return ZoneGraph.center(graph, target)


static func _start_leg(front: Dictionary, model: Dictionary, graph: Dictionary, from_id: StringName, events: Array,
		params: Dictionary) -> bool:
	var target := pick_target(graph, model, from_id)
	if target == &"":
		front["phase"] = Phase.DONE
		events.append({"type": "done", "from": from_id, "to": &""})
		return false
	front["phase"] = Phase.MOVE
	front["to"] = target
	var head: Vector2 = front["head"]
	var entry := crossing(graph, from_id, target, head, _toward(model, graph, target))
	var route := PackedVector2Array([head, entry])
	route.append_array(zone_waypoints(graph, target, entry, Vector2.INF, params))
	front["route"] = _keep_route_out(graph, route)
	front["seg"] = 0
	front["entered"] = false
	front["head"] = front["route"][0]
	if front["route"][0] != front["route"][1]:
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
		model.erase("anchor")  # po průchodu fronta hráče nehledá a kotvu nemá
		return &"passed"
	return &""


## Zůstane člen, kterého fronta nechá, rezidentem? Jen když má zóna méně rezidentů (uzlů) než kvótu;
## přebytek jde dál trasou a mizí mimo dohled (rozhodnutí producenta, kolo 2 šíření ve městě).
static func stays_resident(zone_residents: int, zone_quota: int) -> bool:
	return zone_residents < zone_quota


## Bonus zóny po přidání `add` čísel (virtuálních členů): nejvýš číslo z hustoty `base` zaokrouhlené nahoru,
## dřívější vyšší bonus se nesnižuje. Číslo zóny = max(hustota, bonus) tak přes hustotu nepřeroste.
static func capped_bonus(bonus: int, add: int, base: float) -> int:
	return mini(bonus + add, maxi(bonus, ceili(base - 0.0001)))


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

