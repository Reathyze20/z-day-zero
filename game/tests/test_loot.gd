extends "res://tests/test_case.gd"
## Loot a potřeby (0.0.6, docs/design/loot.md): třída nesení, obsah kontejnerů, rozmístění, pilíř 2 pro nové věci.

const Carry := preload("res://scripts/items/carry.gd")
const Rules := preload("res://scripts/loot/loot_rules.gd")
const Stats := preload("res://scripts/items/weapon_stats.gd")
const ItemTests := preload("res://tests/test_items.gd")
const ArenaScript := preload("res://scenes/level/zombie_arena.gd")
const ITEM_DIR := "res://data/items"


static func _all_items() -> Dictionary:
	var result := {}
	for f in DirAccess.get_files_at(ITEM_DIR):
		if f.ends_with(".tres"):
			var item := load("%s/%s" % [ITEM_DIR, f]) as ItemData
			if item != null:
				result[item.id] = item
	return result


func test_carry_class_by_size_and_mass() -> void:
	assert_eq(Carry.carry_class(Vector3(0.1, 0.1, 0.5), 1.0), Carry.Class.PACK)
	assert_eq(Carry.carry_class(Vector3(0.1, 0.1, 0.8), 4.0), Carry.Class.PACK, "hranice jsou včetně")
	assert_eq(Carry.carry_class(Vector3(0.1, 0.1, 0.81), 1.0), Carry.Class.HANDS, "dlouhé")
	assert_eq(Carry.carry_class(Vector3(0.1, 0.1, 0.3), 4.1), Carry.Class.HANDS, "těžké")
	assert_eq(Carry.carry_class(Vector3(0.1, 0.1, 0.3), 25.0), Carry.Class.HANDS, "hranice push")
	assert_eq(Carry.carry_class(Vector3(1.0, 1.0, 1.0), 25.1), Carry.Class.PUSH)
	var p := {"pack_max_length": 1.2, "pack_max_mass": 8.0, "push_only_mass": 10.0}
	assert_eq(Carry.carry_class(Vector3(0.1, 0.1, 1.2), 8.0, p), Carry.Class.PACK, "podle tune_*")


func test_new_items_carry_classes_and_cargo() -> void:
	var items := _all_items()
	assert_eq(items.size(), 13, "8 z obrany + 5 nových")
	for id: StringName in [&"voda", &"kompot", &"bateri"]:
		assert_eq(Carry.class_of(items[id]), Carry.Class.PACK, "%s do batohu" % id)
	for id: StringName in [&"prkna", &"kanystr"]:
		assert_eq(Carry.class_of(items[id]), Carry.Class.HANDS, "%s do rukou" % id)
		assert_true(Carry.is_cargo(items[id]), "%s je náklad" % id)
	# Lať a židle jsou dál zbraň (0.0.3d): nejsou náklad.
	for id: StringName in [&"lath", &"chair"]:
		assert_true(not Carry.is_cargo(items[id]), "%s není náklad" % id)
	assert_true(not Carry.is_cargo(items[&"crowbar"]))
	assert_true(items[&"voda"].hydration > 0.0 and items[&"kompot"].hydration > 0.0)
	assert_true(items[&"voda"].tags.has("drink"))


func test_cargo_speed_multiplier_and_floor() -> void:
	assert_almost_eq(Carry.speed_mult(false, 1.0, 0.85, 0.75), 1.0)
	assert_almost_eq(Carry.speed_mult(true, 1.0, 0.85, 0.75), 0.85)
	assert_almost_eq(Carry.speed_mult(false, 0.9, 0.85, 0.75), 0.9, 0.0001, "zranění bez nákladu")
	assert_almost_eq(Carry.speed_mult(true, 0.9, 0.85, 0.75), 0.9 * 0.85, 0.0001, "zranění × náklad")
	assert_almost_eq(Carry.speed_mult(true, 0.9, 0.7, 0.75), 0.75, 0.0001, "podlaha slow_floor")
	assert_almost_eq(Carry.speed_mult(true, 0.7, 0.7, 0.75), 0.7, 0.0001, "podlaha nezvedá rychlost zranění")


func test_roll_is_deterministic() -> void:
	for slot in 3:
		var a := Rules.roll(42, "garaz_1", slot, &"garaz_police", 1.5, 0.8)
		var b := Rules.roll(42, "garaz_1", slot, &"garaz_police", 1.5, 0.8)
		assert_eq(a, b, "stejný seed, id a slot")
	var differs := false
	for s in 40:
		if Rules.roll(s, "x", 0, &"kryt_co", 2.0, 1.0) != Rules.roll(s + 1000, "x", 0, &"kryt_co", 2.0, 1.0):
			differs = true
	assert_true(differs, "jiný seed dává jiný obsah")


func test_roll_unknown_kind_uses_default_row() -> void:
	var got := {}
	for s in 60:
		var id := Rules.roll(s, "neznamy", 0, &"nesmysl", 2.0, 1.0)
		got[id] = true
	assert_true(got.has(&"bucket") or got.has(&"bottle"), "výchozí řádka dává haraburdí")
	assert_true(not got.has(&"voda"), "ne jiné druhy")
	assert_eq(Rules.slot_count(&"nesmysl"), 1)


func test_obvious_empty_shelf_is_always_empty() -> void:
	assert_true(Rules.is_obvious_empty(&"obchod_police"))
	assert_true(not Rules.is_obvious_empty(&"skrinka"))
	for s in 30:
		assert_eq(Rules.roll(s, "police", 0, &"obchod_police", 3.0, 1.0), &"", "zjevné místo je prázdné")
	assert_eq(Rules.contents(7, "police", &"obchod_police", 3.0, 1.0).size(), 0)


func test_fill_and_richness_scale_probability() -> void:
	var low := 0
	var high := 0
	for s in 400:
		if Rules.roll(s, "k", 0, &"skrinka", 1.0, 0.2) != &"":
			low += 1
		if Rules.roll(s, "k", 0, &"skrinka", 1.0, 0.8) != &"":
			high += 1
	assert_true(low < high, "víc fill = víc plných míst (%d < %d)" % [low, high])
	assert_true(absf(float(low) / 400.0 - 0.2) < 0.08, "≈ 20 %% (%d)" % low)
	assert_eq(Rules.roll(1, "k", 0, &"skrinka", 0.0, 0.8), &"", "bohatost 0 (padlá zóna) = prázdno")


func test_zone_mult_and_richness() -> void:
	assert_almost_eq(Rules.zone_mult(Rules.Zone.CALM), 1.0)
	assert_almost_eq(Rules.zone_mult(Rules.Zone.NERVOUS), 0.85)
	assert_almost_eq(Rules.zone_mult(Rules.Zone.CHAOS), 0.5)
	assert_almost_eq(Rules.zone_mult(Rules.Zone.FALLEN), 0.0)
	assert_almost_eq(Rules.richness(Rules.Zone.CALM, 0.0, 30.0, 0.5), 1.0, 0.0001, "doma")
	assert_almost_eq(Rules.richness(Rules.Zone.CALM, 30.0, 30.0, 0.5), 1.5, 0.0001, "nejdál")
	assert_almost_eq(Rules.richness(Rules.Zone.CALM, 99.0, 30.0, 0.5), 1.5, 0.0001, "za okrajem")
	assert_almost_eq(Rules.richness(Rules.Zone.CHAOS, 15.0, 30.0, 0.5), 0.5 * 1.25, 0.0001)


func test_pick_weighted_and_spill() -> void:
	assert_eq(Rules.pick_weighted({"a": 1, "b": 3}, 0.0), &"a")
	assert_eq(Rules.pick_weighted({"a": 1, "b": 3}, 0.5), &"b")
	assert_eq(Rules.pick_weighted({}, 0.5), &"")
	var pts := Rules.spill_points(Vector3(2, 0, 3), 3, 0.5)
	assert_eq(pts.size(), 3)
	for p in pts:
		assert_almost_eq(Vector2(p.x - 2.0, p.z - 3.0).length(), 0.5, 0.0001, "kruh 0,5 m")


## Pravidlo 20: míst je víc než užitečných předmětů, přes sadu seedů, na rozmístění arény.
func test_more_places_than_useful_items() -> void:
	var useful := {}
	var items := _all_items()
	for id: StringName in items:
		var any := false
		for tag in Rules.USEFUL_TAGS:
			any = any or (items[id] as ItemData).tags.has(tag)
		useful[String(id)] = any
	var home: Vector3 = ArenaScript.HOME_POSITION
	var max_d := ArenaScript.loot_max_distance()
	var containers: Array = ArenaScript.LOOT_CONTAINERS
	var searchable := 0
	var expected := 0.0
	for c: Array in containers:
		var kind := StringName(c[3])
		if Rules.is_obvious_empty(kind):
			continue
		searchable += 1
		var d := Vector2(c[0] - home.x, c[1] - home.z).length()
		expected += Rules.expected_useful(kind, Rules.richness(Rules.Zone.CALM, d, max_d, 0.5), 0.45, useful)
	assert_eq(searchable, 6, "6 prohledávatelných kontejnerů")
	assert_true(expected <= 0.5 * searchable, "střední počet užitečných %.2f ≤ %.1f" % [expected, 0.5 * searchable])
	# Stejné i z vylosovaných obsahů přes seedy (s tolerancí na šum).
	var total := 0
	var runs := 300
	for s in runs:
		for c: Array in containers:
			var kind := StringName(c[3])
			var d := Vector2(c[0] - home.x, c[1] - home.z).length()
			for id in Rules.contents(s, String(c[2]), kind, Rules.richness(Rules.Zone.CALM, d, max_d, 0.5)):
				if bool(useful.get(String(id), false)):
					total += 1
	var mean := float(total) / float(runs)
	assert_true(mean <= 0.5 * searchable + 0.3, "empiricky %.2f užitečných na %d kontejnerů" % [mean, searchable])
	assert_true(mean > 0.8, "aspoň něco se najde (%.2f)" % mean)


func test_kind_table_references_existing_items() -> void:
	var items := _all_items()
	for kind: StringName in Rules.KINDS:
		for id: String in (Rules.KINDS[kind]["table"] as Dictionary):
			assert_true(items.has(StringName(id)), "%s: předmět %s existuje" % [kind, id])
	for id: String in (Rules.DEFAULT_KIND["table"] as Dictionary):
		assert_true(items.has(StringName(id)), "výchozí řádka: %s" % id)


## Pravidlo 36: pilíř 2 (obrana.md 68–70) pro VŠECH 13 předmětů, nové věci nesmí z nic udělat rychlou zbraň.
func test_pillar_two_for_all_items() -> void:
	var p := ItemTests._pillar_params()
	var health := float(p["health"])
	var Logic := preload("res://scripts/player/melee_logic.gd")
	var items := _all_items()
	for id: StringName in items:
		var item: ItemData = items[id]
		var s := ItemTests._stats(item)
		for zone: int in [Logic.Zone.LEGS, Logic.Zone.TORSO, Logic.Zone.HEAD]:
			var aware := float(Logic.zone_hit(s, zone, item.sharpness, false, false, p)["damage"])
			var unaware := float(Logic.zone_hit(s, zone, item.sharpness, true, false, p)["damage"])
			assert_true(Stats.hits_to_kill(aware, health) >= 3, "pravidlo 68: %s zóna %d %.1f HP" % [id, zone, aware])
			assert_true(unaware < health, "pravidlo 69: %s zóna %d zezadu %.1f HP" % [id, zone, unaware])
		var t := Stats.min_kill_time(item, p)
		assert_true(t >= 2.0, "pravidlo 70: %s zabije za %.2f s" % [id, t])


## Veřejné `give_in_hand` (boti místo volání privátního `_equip`): null je bez účinku.
func test_give_in_hand_null_is_noop() -> void:
	var melee: Node = preload("res://scenes/player/melee.gd").new()
	melee.call("give_in_hand", null)
	assert_true(melee.call("hand_item") == null, "ruka zůstala prázdná")
	assert_true(melee.has_method("give_in_hand"), "veřejná metoda existuje")
	melee.free()


func test_e_searches_container_only_without_door_or_nearer_item() -> void:
	# E: dveře v dosahu a natočení > bližší předmět > kontejner (log 2026-12-17, sloučení interiérů a lootu).
	var Search := preload("res://scripts/loot/search_logic.gd")
	assert_true(Search.e_searches(true, false, false, false), "drží E, nic jiného: hledá")
	assert_true(not Search.e_searches(false, false, false, false), "nedrží E")
	assert_true(not Search.e_searches(true, true, false, false), "blokováno (útok, chycení, zaneprázdněn)")
	assert_true(not Search.e_searches(true, false, true, false), "bližší předmět má přednost")
	assert_true(not Search.e_searches(true, false, false, true), "dveře mají přednost")


func test_vydej_co_fixed_contents() -> void:
	assert_eq(Rules.slot_count(&"vydej_co"), 2)
	assert_almost_eq(float(Rules.kind_row(&"vydej_co")["mult"]), 1.0, 0.001)
	assert_almost_eq(float(Rules.kind_row(&"vydej_co")["noise_mult"]), 1.0, 0.001)
	var all: Array[String] = []
	for i in Rules.fixed_counter_count(&"vydej_co"):
		for id: StringName in Rules.fixed_contents(&"vydej_co", i):
			all.append(String(id))
	all.sort()
	var want: Array[String] = ["bateri", "hammer", "prkna", "prkna", "voda"]
	assert_eq(all, want, "pevný obsah z pravidla 22")
	assert_eq(Rules.fixed_contents(&"popelnice", 0).size(), 0, "ostatní druhy se losují")
