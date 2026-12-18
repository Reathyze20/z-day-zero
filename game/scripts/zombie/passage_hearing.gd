extends RefCounted
## Sluch po průchodech jedné zombie (zivy_svet, pravidla 35–39): scénová část nad `passage_graph.gd`.
##
## Prostor zdroje a posluchače najde přes interiéry (skupina `interior`), průchody bere předpočítané
## z `Interior.passages`, stav zavřeno z `Interior.passage_closed`. Žádný dotaz na navmesh. Drží blok
## nedosažitelných průchodů (pravidlo 37) a počítá opakovaná hledání nedosažitelného cíle.

const Graph := preload("res://scripts/zombie/passage_graph.gd")

## Cíl INVESTIGATE leží tolik před průchodem na straně zombie, m.
const TARGET_OFFSET: float = 0.6
## Cesta „dojde“ k cíli, když její konec leží nejvýš tolik od cíle, m.
const REACH_TOLERANCE: float = 1.0
## Stejný cíl pro opakované hledání: nejvýš tolik od cíle, ke kterému cesta před chvílí nevedla, m.
const SAME_TARGET: float = 1.0
## Událost `noise_via_passage` pro stejný průchod nejvýš jednou za tolik s (kroky jsou časté).
const EMIT_GAP: float = 1.0

## Nedosažitelné průchody (pravidlo 37): id → {until, world}.
var memo: Dictionary = {}
## Cíle z průchodů: id → poslední cíl (Vector3), ať jde poznat, že zombie míří k průchodu.
var _targets: Dictionary = {}
var _last_id: String = ""
var _last_emit: float = -INF
var _fail_pos: Vector3 = Vector3.ZERO
var _fail_t: float = -INF
var _fail_world: int = -1


## Hluk z `noise_pos` s dosahem `reach` (už vynásobeným sluchem zombie). Prázdný slovník = platí stará
## logika (stejný prostor, oba venku nebo neznámý prostor). Jinak `heard` a při slyšení `target`
## (cíl INVESTIGATE u průchodu), `reach` (dosah po zavřených průchodech) a `id` průchodu.
func hear(zombie: Node3D, noise_pos: Vector3, reach: float, closed_factor: float, now: float) -> Dictionary:
	return hear_at(zombie, zombie.global_position, zombie.get_tree().get_nodes_in_group("interior"), noise_pos,
		reach, closed_factor, now)


## `hear` s posluchačem v `listener` a danými interiéry (šev pro test mimo strom scény).
func hear_at(zombie: Node3D, listener: Vector3, interiors_in: Array, noise_pos: Vector3, reach: float,
		closed_factor: float, now: float) -> Dictionary:
	var src := _locate(interiors_in, noise_pos)
	var dst := _locate(interiors_in, listener)
	if src.is_empty() or dst.is_empty():
		return {}
	var src_space := String(src["space"])
	var dst_space := String(dst["space"])
	if src_space == dst_space:
		return {}
	var interiors: Array[Interior] = []
	for it: Interior in [src["interior"], dst["interior"]]:
		if it != null and not interiors.has(it):
			interiors.append(it)
	var passages: Array = []
	var closed := {}
	for it in interiors:
		var xf := _xf(it)
		for p: Dictionary in it.passages:
			passages.append({"id": p["id"], "pos": xf * (p["pos"] as Vector3),
				"normal": xf.basis * (p["normal"] as Vector3), "a": p["a"], "b": p["b"]})
			if it.passage_closed(String(p["id"])):
				closed[p["id"]] = true
	var r := Graph.route(passages, closed, src_space, noise_pos, dst_space, listener, reach,
		closed_factor)
	if r.is_empty():
		return {"heard": false}
	var passage: Dictionary = passages[int(r["passage"])]
	var id := String(passage["id"])
	var target := Graph.target(passage, listener, TARGET_OFFSET)
	Graph.heard_via(memo, id)
	_targets[id] = target
	if id != _last_id or now - _last_emit >= EMIT_GAP:
		_last_id = id
		_last_emit = now
		Events.noise_via_passage.emit(zombie, id, float(r["length"]), float(r["air"]))
	return {"heard": true, "target": target, "reach": float(r["reach"]), "id": id}


## Pravidlo 37: cíl `target` je průchod, který je pro zombii teď nedosažitelný → cestu nehledat.
func skip_path(target: Vector3, now: float, world: int) -> bool:
	var id := _target_id(target)
	return id != "" and Graph.blocked(memo, id, now, world)


## Výsledek hledání cesty k `target` (konec `path`). Nedosažitelný průchod zablokuje; opakované hledání
## stejného nedosažitelného cíle ve stejné síti do `retry` s ohlásí `Events.zombie_unreachable_repeated`.
func path_result(zombie: Node3D, target: Vector3, path: PackedVector3Array, now: float, retry: float,
		world: int) -> void:
	var end := path[path.size() - 1] if not path.is_empty() else Vector3(INF, 0.0, INF)
	if Vector2(end.x - target.x, end.z - target.z).length() <= REACH_TOLERANCE:
		return
	if world == _fail_world and now - _fail_t < retry \
			and Vector2(_fail_pos.x - target.x, _fail_pos.z - target.z).length() <= SAME_TARGET:
		Events.zombie_unreachable_repeated.emit(zombie, target)
	_fail_pos = target
	_fail_t = now
	_fail_world = world
	var id := _target_id(target)
	if id != "":
		Graph.mark_unreachable(memo, id, now, retry, world)


func _target_id(target: Vector3) -> String:
	for id: String in _targets:
		if (_targets[id] as Vector3).distance_squared_to(target) < 0.0001:
			return id
	return ""


## Prostor bodu: {"space", "interior"} (interior null = venek); prázdný slovník = neznámý prostor.
static func _locate(interiors: Array, pos: Vector3) -> Dictionary:
	for node in interiors:
		var it := node as Interior
		if it == null or it.floor_nodes.is_empty():
			continue
		var space := Graph.space_of(it.plan, _xf(it).affine_inverse() * pos)
		if space == "":
			return {}
		if space != Graph.OUTSIDE:
			return {"space": space, "interior": it}
	return {"space": Graph.OUTSIDE, "interior": null}


## Transformace interiéru do světa (mimo strom scény jen vlastní, pro test).
static func _xf(it: Interior) -> Transform3D:
	return it.global_transform if it.is_inside_tree() else it.transform
