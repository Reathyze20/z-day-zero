extends "res://tests/test_case.gd"
## Plán budovy (docs/design/interiery.md, pravidla 1–16).

const Plan := preload("res://scripts/building/building_plan.gd")
const DoorLogic := preload("res://scripts/building/door_logic.gd")
const FIXTURE := "res://tests/fixtures/interiery_budovy.json.gz"


static func _box(w: float, h: float, at: Vector2 = Vector2.ZERO) -> PackedVector2Array:
	return PackedVector2Array([at, at + Vector2(w, 0), at + Vector2(w, h), at + Vector2(0, h)])


## Slot dveří ve světě uprostřed spodní hrany obdélníku (normála ven = +y).
static func _slot_bottom(w: float, h: float, at: Vector2 = Vector2.ZERO) -> Array:
	return [[at + Vector2(w * 0.5, h), Vector2(0, 1)]]


func test_frame_of_rotated_box_matches_size() -> void:
	var poly := PackedVector2Array()
	var rot := Transform2D(0.5, Vector2(10, -4))
	for p in _box(12.0, 8.0):
		poly.append(rot * p)
	var f := Plan.min_area_frame(poly)
	var s: Vector2 = f["size"]
	assert_almost_eq(maxf(s.x, s.y), 12.0, 0.01, "delší strana")
	assert_almost_eq(minf(s.x, s.y), 8.0, 0.01, "kratší strana")
	assert_almost_eq(Plan.to_world(f, Plan.to_local(f, Vector2(3, 7))).distance_to(Vector2(3, 7)), 0.0, 0.001, "rám tam a zpět")


func test_box_house_is_one_rect_with_entry() -> void:
	var p := Plan.make(_box(10.0, 8.0), 1, _slot_bottom(10.0, 8.0), "rodinny_dum", 1, "b1")
	assert_true(not bool(p["prop"]), "dům není kulisa")
	assert_eq((p["rects"] as Array).size(), 1, "kvádr = jeden obdélník")
	var entries: Array = (p["doors"] as Array).filter(func(d: Dictionary) -> bool: return bool(d["entry"]))
	assert_eq(entries.size(), 1, "jedny vstupní dveře")
	var c: Vector2 = Plan.to_world(p["frame"], ((entries[0]["a"] as Vector2) + (entries[0]["b"] as Vector2)) * 0.5)
	assert_true(c.distance_to(Vector2(5, 8)) < 0.6, "vstup u slotu z města: %s" % c)


func test_rooms_respect_min_side_and_cover_rects() -> void:
	var p := Plan.make(_box(12.0, 9.0), 1, _slot_bottom(12.0, 9.0), "rodinny_dum", 7, "b2")
	var area := 0.0
	for r: Dictionary in p["rooms"]:
		var rect: Rect2 = r["rect"]
		area += rect.get_area()
		if int(r["kind"]) == Plan.RoomKind.ROOM:
			assert_true(minf(rect.size.x, rect.size.y) >= 2.4 - 0.001, "strana místnosti ≥ 2,4: %s" % rect)
	assert_almost_eq(area, 108.0, 0.01, "místnosti vyplní kvádr")
	assert_true((p["rooms"] as Array).size() >= 3, "108 m² se dělí na pokoje")


func test_plan_is_deterministic() -> void:
	var a := Plan.make(_box(14.0, 10.0), 2, _slot_bottom(14.0, 10.0), "rodinny_dum", 42, "b3")
	var b := Plan.make(_box(14.0, 10.0), 2, _slot_bottom(14.0, 10.0), "rodinny_dum", 42, "b3")
	assert_eq(var_to_str(a), var_to_str(b), "stejný vstup = stejný plán")
	var c := Plan.make(_box(14.0, 10.0), 2, _slot_bottom(14.0, 10.0), "rodinny_dum", 43, "b3")
	assert_true(var_to_str(a) != var_to_str(c), "jiný seed = jiná dispozice")


func test_tiny_shed_is_prop() -> void:
	var p := Plan.make(_box(1.5, 1.5), 1, [], "garaz_vedlejsi", 1, "b4")
	assert_true(bool(p["prop"]), "kůlna 1,5 × 1,5 je kulisa")
	var g := Plan.make(_box(2.0, 2.0), 1, [], "garaz_vedlejsi", 1, "b5")
	assert_true(not bool(g["prop"]), "2 × 2 m jde dovnitř")


func test_garage_is_single_room() -> void:
	var p := Plan.make(_box(6.0, 9.0), 1, _slot_bottom(6.0, 9.0), "garaz_vedlejsi", 3, "b6")
	assert_eq((p["rooms"] as Array).size(), 1, "garáž je jedna místnost")


func test_large_flat_house_has_corridor() -> void:
	var p := Plan.make(_box(24.0, 10.0), 1, _slot_bottom(24.0, 10.0), "bytovy_dum", 3, "b7")
	var kinds: Array = (p["rooms"] as Array).map(func(r: Dictionary) -> int: return int(r["kind"]))
	assert_true(kinds.has(Plan.RoomKind.CORRIDOR), "nad 80 m² chodba")


func test_church_is_hall() -> void:
	var p := Plan.make(_box(30.0, 14.0), 1, _slot_bottom(30.0, 14.0), "kostel", 3, "b8")
	assert_eq((p["rooms"] as Array).size(), 1, "kostel = hala")
	assert_eq(int(p["rooms"][0]["kind"]), Plan.RoomKind.HALL, "druh hala")


func test_two_floor_house_has_stairs_with_alternating_ramps() -> void:
	var p := Plan.make(_box(12.0, 9.0), 3, _slot_bottom(12.0, 9.0), "bytovy_dum_maly", 5, "b9")
	var st: Dictionary = p["stairs"]
	assert_true(not st.is_empty(), "patrový dům má schodiště")
	var f0 := Plan.stair_parts(st, 0, 3)
	var f1 := Plan.stair_parts(st, 1, 3)
	var f2 := Plan.stair_parts(st, 2, 3)
	assert_true((f0["ramp"] as Rect2).has_area() and (f1["ramp"] as Rect2).has_area(), "rampy v 0. a 1. patře")
	assert_true(not (f2["ramp"] as Rect2).has_area(), "z nejvyššího patra rampa nevede")
	assert_eq(int(f0["ramp_dir"]), -int(f1["ramp_dir"]), "rampy se střídají")
	assert_almost_eq((f1["hole"] as Rect2).position.distance_to((f0["ramp"] as Rect2).position), 0.0, 0.001,
		"díra nad rampou")
	assert_true(not (f0["hole"] as Rect2).has_area(), "v přízemí díra není")
	var ramp: Rect2 = f0["ramp"]
	assert_almost_eq(maxf(ramp.size.x, ramp.size.y), 6.0, 0.01, "rampa dlouhá 6 m")
	assert_true(minf(ramp.size.x, ramp.size.y) >= 1.2 - 0.001, "rampa široká aspoň 1,2 m")


func test_stairs_cut_when_no_room() -> void:
	var p := Plan.make(_box(5.0, 5.0), 2, _slot_bottom(5.0, 5.0), "rodinny_dum", 5, "b10")
	assert_true((p["stairs"] as Dictionary).is_empty(), "5 × 5 m se schody nevejdou (řez b)")


func test_l_shape_gets_two_connected_rects() -> void:
	var l := PackedVector2Array([Vector2(0, 0), Vector2(12, 0), Vector2(12, 5), Vector2(5, 5), Vector2(5, 12),
		Vector2(0, 12)])
	var p := Plan.make(l, 1, [[Vector2(6, 0), Vector2(0, -1)]], "rodinny_dum", 2, "b11")
	assert_eq((p["rects"] as Array).size(), 2, "L = dva obdélníky")
	assert_eq(Plan.reachable_rooms(p, _entry_room(p)).size(), (p["rooms"] as Array).size(), "vše dosažitelné")


func test_door_state_matrix() -> void:
	var counts := {}
	for i in 400:
		var s := Plan.door_state(1, "b", "d%d" % i, DoorLogic.Kind.ENTRY, "rodinny_dum")
		counts[s] = int(counts.get(s, 0)) + 1
	assert_eq(int(counts.get(DoorLogic.State.LOCKED, 0)), 0, "vstup rodinného domu není zamčený")
	assert_true(int(counts.get(DoorLogic.State.OPEN, 0)) > 150, "polovina otevřených")
	var locked := 0
	for i in 400:
		if Plan.door_state(1, "b", "d%d" % i, DoorLogic.Kind.FLAT, "panelak") == DoorLogic.State.LOCKED:
			locked += 1
	assert_true(locked > 240 and locked < 320, "byty zamčené ~70 %%: %d" % locked)
	var inner_locked := 0
	for i in 400:
		if Plan.door_state(1, "b", "d%d" % i, DoorLogic.Kind.INNER, "jina") == DoorLogic.State.LOCKED:
			inner_locked += 1
	assert_eq(inner_locked, 0, "vnitřní dveře nejsou zamčené")
	var other := 0
	for i in 400:
		if Plan.door_state(1, "b", "d%d" % i, DoorLogic.Kind.ENTRY, "jina") == DoorLogic.State.LOCKED:
			other += 1
	assert_true(other > 160 and other < 240, "jiné budovy ~50 %%: %d" % other)
	assert_eq(Plan.door_state(9, "x", "d1", DoorLogic.Kind.FLAT, "panelak"),
		Plan.door_state(9, "x", "d1", DoorLogic.Kind.FLAT, "panelak"), "deterministické")


func test_flat_doors_in_apartment_block() -> void:
	var p := Plan.make(_box(24.0, 10.0), 3, _slot_bottom(24.0, 10.0), "panelak", 3, "b12")
	var flats: Array = (p["doors"] as Array).filter(func(d: Dictionary) -> bool:
		return int(d["kind"]) == DoorLogic.Kind.FLAT)
	assert_true(not flats.is_empty(), "panelák má dveře bytů")


func test_ids_are_stable_strings() -> void:
	var p := Plan.make(_box(10.0, 8.0), 1, _slot_bottom(10.0, 8.0), "rodinny_dum", 1, "123")
	assert_eq(Plan.room_id(p, 1, 2), "123:1:r2", "id místnosti")
	assert_eq(Plan.door_id(p, 0, 0), "123:0:d0", "id dveří")
	assert_eq(Plan.window_id(p, 2, 3), "123:2:w3", "id okna")


## Pravidla 8, 10 a 13 na všech budovách tří výřezů Dobříše a třech seedech.
func test_city_fixture_all_buildings() -> void:
	var raw := FileAccess.get_file_as_bytes(FIXTURE)
	assert_true(raw.size() > 0, "fixture existuje")
	var data: Dictionary = JSON.parse_string(raw.decompress_dynamic(16 * 1024 * 1024,
		FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
	var total := 0
	var props := 0
	var bad: Array[String] = []
	for seed_value in [1, 2, 3]:
		for sl: Dictionary in data["slices"]:
			for b: Dictionary in sl["buildings"]:
				var ring := PackedVector2Array()
				var flat: Array = b["ring"]
				for i in range(0, flat.size(), 2):
					ring.append(Vector2(flat[i], flat[i + 1]))
				var slots: Array = []
				var df: Array = b["doors"]
				for i in range(0, df.size(), 4):
					slots.append([Vector2(df[i], df[i + 1]), Vector2(df[i + 2], df[i + 3])])
				var p := Plan.make(ring, int(b["floors"]), slots, str(b["type"]), seed_value, str(b["id"]))
				total += 1
				if bool(p["prop"]):
					props += 1
					continue
				var err := _check(p)
				if err != "" and bad.size() < 5:
					bad.append("%s/%s s%d: %s" % [b["id"], b["type"], seed_value, err])
	assert_eq(bad, [] as Array[String], "pravidla 8, 10, 13 (%d budov, kulis %d)" % [total, props])
	assert_true(props * 100 <= total, "kulis nejvýš 1 %% (pravidlo 10): %d / %d" % [props, total])


static func _entry_room(p: Dictionary) -> int:
	for d: Dictionary in p["doors"]:
		if bool(d["entry"]):
			return int(d["rooms"][0])
	return -1


## Prázdný řetězec = plán splňuje pravidla 8, 10 a 13; jinak popis chyby.
static func _check(p: Dictionary) -> String:
	var rooms: Array = p["rooms"]
	var entry := _entry_room(p)
	if entry < 0:
		return "bez vstupu"
	if Plan.reachable_rooms(p, entry).size() != rooms.size():
		return "nedosažitelná místnost"
	for ri in rooms.size():
		var r: Dictionary = rooms[ri]
		var rect: Rect2 = r["rect"]
		if minf(rect.size.x, rect.size.y) < 1.0 - 0.001:
			return "místnost užší než 1 m"
		var k := int(r["kind"])
		if k != Plan.RoomKind.STAIRS and k != Plan.RoomKind.CORRIDOR and (r["windows"] as Array).is_empty():
			if _has_exterior(p, ri):
				return "místnost %d bez okna" % ri
	return ""


static func _has_exterior(p: Dictionary, ri: int) -> bool:
	for w: Dictionary in p["walls"]:
		if int(w["room"]) == ri and int(w["kind"]) == Plan.WallKind.EXTERIOR:
			if (w["a"] as Vector2).distance_to(w["b"]) >= 4.0:
				return true
	return false
