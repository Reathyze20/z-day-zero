extends "res://tests/test_case.gd"
## Sluch po průchodech (zivy_svet, pravidla 35–37): vzdálenost po grafu prostorů, cíl = průchod,
## nedosažitelný průchod.

const Graph := preload("res://scripts/zombie/passage_graph.gd")
const Plan := preload("res://scripts/building/building_plan.gd")
const InteriorScript := preload("res://scenes/building/interior.gd")
const HearingScript := preload("res://scripts/zombie/passage_hearing.gd")


func _door(id: String, pos: Vector3, a: String, b: String, normal: Vector3 = Vector3(1, 0, 0)) -> Dictionary:
	return {"id": id, "pos": pos, "normal": normal, "a": a, "b": b}


## Pravidlo 35: zdroj a posluchač spojení otevřenými dveřmi, délka = zdroj → dveře → posluchač.
func test_route_through_open_door() -> void:
	var passages := [_door("d0", Vector3.ZERO, "a", Graph.OUTSIDE)]
	var r := Graph.route(passages, {}, "a", Vector3(-3, 0, 0), Graph.OUTSIDE, Vector3(4, 0, 0), 10.0, 0.6)
	assert_true(not r.is_empty(), "slyší")
	assert_eq(int(r["passage"]), 0, "přes dveře d0")
	assert_almost_eq(float(r["length"]), 7.0, 0.001, "délka po grafu")
	assert_almost_eq(float(r["air"]), 7.0, 0.001, "vzdušná vzdálenost")


## Pravidlo 35: zavřený průchod zkrátí dosah faktorem, hluk přejde otevřenou cestou, když je slyšitelnější.
func test_closed_passage_shortens_reach() -> void:
	var passages := [_door("d0", Vector3.ZERO, "a", Graph.OUTSIDE)]
	var closed := {"d0": true}
	var src := Vector3(-3, 0, 0)
	var dst := Vector3(4, 0, 0)
	assert_true(Graph.route(passages, closed, "a", src, Graph.OUTSIDE, dst, 10.0, 0.6).is_empty(), "7 > 10·0,6")
	var r := Graph.route(passages, closed, "a", src, Graph.OUTSIDE, dst, 12.0, 0.6)
	assert_eq(int(r["closed"]), 1, "jeden zavřený")
	assert_almost_eq(float(r["reach"]), 7.2, 0.001, "dosah 12·0,6")
	# Delší cesta otevřeným oknem je slyšitelnější než kratší zavřenými dveřmi.
	passages.append(_door("w0", Vector3(0, 0, 4), "a", Graph.OUTSIDE))
	r = Graph.route(passages, closed, "a", src, Graph.OUTSIDE, dst, 12.0, 0.6)
	assert_eq(int(r["passage"]), 1, "oknem")
	assert_eq(int(r["closed"]), 0, "bez zavřeného")


## Pravidlo 35: prostor bez průchodu ke zdroji neslyší; cesta přes víc místností sčítá úseky.
func test_route_needs_passage_chain() -> void:
	var passages := [_door("d0", Vector3(0, 0, 0), "a", "b"), _door("d1", Vector3(4, 0, 0), "b", Graph.OUTSIDE)]
	assert_true(Graph.route(passages, {}, "a", Vector3(-1, 0, 0), "c", Vector3(-2, 0, 0), 50.0, 0.6).is_empty(),
		"prostor c bez průchodu")
	var r := Graph.route(passages, {}, "a", Vector3(-1, 0, 0), Graph.OUTSIDE, Vector3(4, 0, 3), 50.0, 0.6)
	assert_eq(int(r["passage"]), 1, "do venku vešel dveřmi d1")
	assert_almost_eq(float(r["length"]), 1.0 + 4.0 + 3.0, 0.001, "součet úseků")
	assert_almost_eq(float(r["air"]), Vector3(-1, 0, 0).distance_to(Vector3(4, 0, 3)), 0.001, "vzdušná")


## Pravidlo 36: cíl je průchod posunutý na stranu posluchače, ve výšce posluchače.
func test_target_on_listener_side() -> void:
	var door := _door("d0", Vector3(2, 1, 0), "a", Graph.OUTSIDE, Vector3(1, 0, 0))
	assert_vec_almost_eq(Graph.target(door, Vector3(9, 0.07, 3), 0.6), Vector3(2.6, 0, 0), 0.001,
		"venku, výška zaokrouhlená")
	assert_vec_almost_eq(Graph.target(door, Vector3(-5, 3, 1), 0.6), Vector3(1.4, 3, 0), 0.001, "uvnitř")
	var stairs := _door("s0", Vector3(1, 4.5, 1), "a", "b", Vector3.ZERO)
	assert_vec_almost_eq(Graph.target(stairs, Vector3(5, 3, 5), 0.6), Vector3(1, 3, 1), 0.001, "schodiště")


func _box_plan(w: float, d: float, floors: int, seed_value: int = 1) -> Dictionary:
	var fp := PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, d), Vector2(0, d)])
	return Plan.make(fp, floors, [[Vector2(w * 0.5, d), Vector2(0, 1)]], "rodinny_dum", seed_value, "b")


## Pravidlo 38: průchody z plánu budovy (lokálně): dveře každého patra (vstupní jen v přízemí, ven), okna
## každého patra ven, schodiště mezi patry.
func test_plan_passages() -> void:
	var plan := _box_plan(12.0, 10.0, 2)
	var list := Graph.plan_passages(plan)
	var doors: Array = plan["doors"]
	var windows: Array = plan["windows"]
	var by_id := {}
	for p: Dictionary in list:
		by_id[String(p["id"])] = p
	for f in 2:
		for di in Plan.doors_on_floor(plan, f):
			var p: Dictionary = by_id.get(Plan.door_id(plan, f, di), {})
			assert_true(not p.is_empty(), "dveře %d na patře %d" % [di, f])
			var rooms: Array = doors[di]["rooms"]
			assert_eq(String(p["a"]), Plan.room_id(plan, f, int(rooms[0])), "strana a")
			var b := Graph.OUTSIDE if int(rooms[1]) < 0 else Plan.room_id(plan, f, int(rooms[1]))
			assert_eq(String(p["b"]), b, "strana b")
			var mid: Vector2 = (doors[di]["a"] + doors[di]["b"]) * 0.5
			assert_almost_eq(Vector2(p["pos"].x, p["pos"].z).distance_to(mid), 0.0, 0.001, "střed otvoru")
			assert_almost_eq(float(p["pos"].y), float(f) * Plan.FLOOR_H + Graph.PASSAGE_Y, 0.001, "výška")
		for wi in windows.size():
			var p: Dictionary = by_id.get(Plan.window_id(plan, f, wi), {})
			assert_eq(String(p.get("a", "")), Plan.room_id(plan, f, int(windows[wi]["room"])), "okno z místnosti")
			assert_eq(String(p.get("b", "")), Graph.OUTSIDE, "okno ven")
	var stairs: Dictionary = plan["stairs"]
	assert_true(not stairs.is_empty(), "plán má schodiště")
	var s: Dictionary = by_id.get(Graph.stairs_id(plan, 0), {})
	assert_eq(String(s.get("a", "")), Plan.room_id(plan, 0, int(stairs["room"])), "schody z přízemí")
	assert_eq(String(s.get("b", "")), Plan.room_id(plan, 1, int(stairs["room"])), "do patra")
	assert_eq(list.size(), by_id.size(), "id jsou jedinečná")
	assert_eq(by_id.has(Graph.stairs_id(plan, 1)), false, "nad posledním patrem schody nejsou")


## Prostor bodu (lokálně): venek, místnost patra, nebo "" (plná hmota, neznámý prostor).
func test_space_of() -> void:
	var plan := _box_plan(12.0, 10.0, 2)
	var r0: Rect2 = plan["rooms"][0]["rect"]
	var c := r0.get_center()
	assert_eq(Graph.space_of(plan, Vector3(-5, 0, -5)), Graph.OUTSIDE, "mimo půdorys")
	assert_eq(Graph.space_of(plan, Vector3(c.x, 0.0, c.y)), Plan.room_id(plan, 0, 0), "přízemí")
	assert_eq(Graph.space_of(plan, Vector3(c.x, Plan.FLOOR_H + 0.1, c.y)), Plan.room_id(plan, 1, 0), "patro")
	assert_eq(Graph.space_of(plan, Vector3(c.x, 2.0 * Plan.FLOOR_H + 1.0, c.y)), Graph.OUTSIDE, "na střeše")


## Pravidlo 37: nedosažitelný průchod se nehledá `retry` s, nebo do změny světa či hluku z jiného průchodu.
func test_unreachable_memo() -> void:
	var memo := {}
	assert_eq(Graph.blocked(memo, "d0", 0.0, 1), false, "nic neoznačeno")
	Graph.mark_unreachable(memo, "d0", 10.0, 8.0, 1)
	assert_true(Graph.blocked(memo, "d0", 17.9, 1), "do 8 s blokovaný")
	assert_eq(Graph.blocked(memo, "d0", 18.0, 1), false, "po 8 s znovu")
	assert_eq(Graph.blocked(memo, "d0", 12.0, 2), false, "změna světa (síť se přestavěla)")
	assert_eq(Graph.blocked(memo, "w1", 12.0, 1), false, "jiný průchod")
	Graph.heard_via(memo, "d0")
	assert_true(Graph.blocked(memo, "d0", 12.0, 1), "hluk ze stejného průchodu blok nezruší")
	Graph.heard_via(memo, "w1")
	assert_eq(Graph.blocked(memo, "d0", 12.0, 1), false, "hluk z jiného průchodu blok zruší")


## Pravidla 35–36 a 39 ve scéně: interiér z plánu, hluk z místnosti, zombie venku před vstupem.
func test_hearing_through_interior() -> void:
	# Mimo strom scény (kořen v `_initialize` runneru ve stromu není): interiér postavený ručně.
	var plan := _box_plan(12.0, 10.0, 1)
	var it: Node3D = InteriorScript.new()
	it.call("setup", plan, 1)
	it.call("build")
	var zombie := Node3D.new()
	var entry: Dictionary = {}
	for d: Dictionary in plan["doors"]:
		if bool(d["entry"]):
			entry = d
	var room: Rect2 = plan["rooms"][int(entry["rooms"][0])]["rect"]
	var mid: Vector2 = (entry["a"] + entry["b"]) * 0.5
	var n: Vector2 = entry["normal"]
	var out_l := Vector3(mid.x, 0.0, mid.y) + Vector3(n.x, 0.0, n.y) * 3.0
	if Graph.space_of(plan, out_l) != Graph.OUTSIDE:
		out_l = Vector3(mid.x, 0.0, mid.y) - Vector3(n.x, 0.0, n.y) * 3.0
	var xf: Transform3D = it.transform
	var listener := xf * out_l
	var noise := xf * Vector3(room.get_center().x, 0.0, room.get_center().y)
	var emitted: Array[String] = []
	var on_via := func(_z: Node3D, pid: String, _l: float, _a: float) -> void: emitted.append(pid)
	Events.noise_via_passage.connect(on_via)
	var hearing := HearingScript.new()
	var r: Dictionary = hearing.hear_at(zombie, listener, [it], noise, 60.0, 0.6, 0.0)
	assert_true(bool(r.get("heard", false)), "slyší z místnosti")
	var target_l: Vector3 = xf.affine_inverse() * (r["target"] as Vector3)
	assert_eq(Graph.space_of(plan, target_l), Graph.OUTSIDE, "cíl před průchodem venku")
	assert_eq(emitted.size(), 1, "noise_via_passage jednou")
	hearing.hear_at(zombie, listener, [it], noise, 60.0, 0.6, 0.5)
	assert_eq(emitted.size(), 1, "stejný průchod do 1 s znovu neohlásí")
	assert_true(hearing.hear_at(zombie, listener, [it], xf * (out_l + Vector3(1, 0, 0)), 60.0, 0.6, 0.0).is_empty(),
		"oba venku = stará logika")
	Events.noise_via_passage.disconnect(on_via)
	zombie.free()
	it.free()
