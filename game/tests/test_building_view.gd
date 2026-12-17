extends "res://tests/test_case.gd"
## Průhled do budovy (Interiéry, pravidla 33–39): patro s hysterezí, části, kryty, zdi mezi kamerou a hráčem.

const Plan := preload("res://scripts/building/building_plan.gd")
const View := preload("res://scripts/building/building_view.gd")


func _box_plan(w: float, d: float, floors: int, seed_value: int = 1) -> Dictionary:
	var fp := PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, d), Vector2(0, d)])
	return Plan.make(fp, floors, [[Vector2(w * 0.5, d), Vector2(0, 1)]], "rodinny_dum", seed_value, "b")


## Pravidlo 35: přepnutí nahoru nad 1,5 m, dolů s hysterezí 0,3 m.
func test_floor_index_hysteresis() -> void:
	assert_eq(View.floor_index(0.0, 0, 3, 1.5), 0, "přízemí")
	assert_eq(View.floor_index(1.4, 0, 3, 1.5), 0, "pod hranou")
	assert_eq(View.floor_index(1.6, 0, 3, 1.5), 1, "nad hranou nahoru")
	assert_eq(View.floor_index(1.4, 1, 3, 1.5), 1, "v hysterezi zůstává nahoře")
	assert_eq(View.floor_index(1.1, 1, 3, 1.5), 0, "pod hysterezí dolů")
	assert_eq(View.floor_index(6.0, 0, 3, 1.5), 2, "skok o dvě patra")
	assert_eq(View.floor_index(9.0, 2, 3, 1.5), 2, "nejvýš poslední patro")
	assert_eq(View.floor_index(5.0, 0, 1, 1.5), 0, "jednopatrová")


## Pravidla 33–34: venku vše, uvnitř patra do hráčova, střecha skrytá.
func test_visible_parts() -> void:
	assert_eq(str(View.visible_parts(3, 0, false)), str([true, true, true, true]), "venku vše")
	assert_eq(str(View.visible_parts(3, 0, true)), str([true, false, false, false]), "přízemí")
	assert_eq(str(View.visible_parts(3, 1, true)), str([true, true, false, false]), "1. patro")
	assert_eq(str(View.visible_parts(3, 2, true)), str([true, true, true, false]), "nejvyšší, bez střechy")


## Pravidlo 37: hráčova místnost FULL, sousední otevřenými dveřmi v P2 PEEK (v P1 HIDDEN), ostatní HIDDEN.
func test_visible_rooms_p1_p2() -> void:
	var plan := _box_plan(12.0, 9.0, 1)
	var rooms: Array = plan["rooms"]
	assert_true(rooms.size() >= 3, "aspoň tři místnosti: %d" % rooms.size())
	var inner := -1
	for i in (plan["doors"] as Array).size():
		if int(plan["doors"][i]["rooms"][1]) >= 0:
			inner = i
			break
	assert_true(inner >= 0, "vnitřní dveře")
	var a := int(plan["doors"][inner]["rooms"][0])
	var b := int(plan["doors"][inner]["rooms"][1])
	var p1 := View.visible_rooms(plan, a, {inner: true}, false)
	var p2 := View.visible_rooms(plan, a, {inner: true}, true)
	var shut := View.visible_rooms(plan, a, {inner: false}, true)
	assert_eq(int(p1[a]), View.View.FULL, "hráčova FULL")
	assert_eq(int(p1[b]), View.View.HIDDEN, "P1 soused HIDDEN")
	assert_eq(int(p2[b]), View.View.PEEK, "P2 soused PEEK")
	assert_eq(int(shut[b]), View.View.HIDDEN, "zavřené dveře HIDDEN")
	for i in rooms.size():
		if i != a and i != b:
			assert_eq(int(p2[i]), View.View.HIDDEN, "ostatní HIDDEN %d" % i)
	var outside := View.visible_rooms(plan, -1, {inner: true}, true)
	for i in rooms.size():
		assert_eq(int(outside[i]), View.View.HIDDEN, "mimo místnost vše HIDDEN")
	assert_almost_eq(View.cover_alpha(View.View.FULL, 0.75, 0.4), 0.0)
	assert_almost_eq(View.cover_alpha(View.View.PEEK, 0.75, 0.4), 0.4)
	assert_almost_eq(View.cover_alpha(View.View.HIDDEN, 0.75, 0.4), 0.75)


func test_room_at_and_inside() -> void:
	var plan := _box_plan(10.0, 8.0, 1)
	var r0: Rect2 = plan["rooms"][0]["rect"]
	assert_eq(View.room_at(plan, r0.get_center()), 0, "střed první místnosti")
	assert_true(View.is_inside(plan, r0.get_center()), "uvnitř")
	assert_eq(View.room_at(plan, Vector2(-5, -5)), -1, "mimo")
	assert_true(not View.is_inside(plan, Vector2(-5, -5)), "venku")


## Pravidlo 36: zeď mezi kamerou a hráčem se najde na všech 4 úhlech kamery (Q/R), zeď za hráčem ne.
func test_walls_between_four_angles() -> void:
	var plan := _box_plan(10.0, 8.0, 1)
	var walls: Array = plan["walls"]
	var player := Vector2(5.0, 4.0)
	var exterior_hits := 0
	for k in 4:
		var yaw := deg_to_rad(45.0 + 90.0 * float(k))
		var cam := player + Vector2(sin(yaw), cos(yaw)) * 20.0
		var hit := View.walls_between(plan, cam, player)
		assert_true(not hit.is_empty(), "úhel %d: nějaká zeď" % k)
		for i in hit:
			var a: Vector2 = walls[i]["a"]
			var b: Vector2 = walls[i]["b"]
			var mid := (a + b) * 0.5
			# Každá nalezená zeď leží na straně kamery (ne za hráčem).
			assert_true((mid - player).dot(cam - player) > -0.6, "úhel %d: zeď %d na straně kamery" % [k, i])
			if int(walls[i]["kind"]) == Plan.WallKind.EXTERIOR:
				exterior_hits += 1
	assert_true(exterior_hits >= 4, "na každém úhlu aspoň jedna vnější zeď: %d" % exterior_hits)


func test_silhouette_only_when_seen() -> void:
	assert_true(View.silhouette(true, true), "vidí a zakrytá = obrys")
	assert_true(not View.silhouette(false, true), "nevidí = nic (ViewField)")
	assert_true(not View.silhouette(true, false), "nezakrytá = normálně")
