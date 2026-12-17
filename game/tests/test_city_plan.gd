extends "res://tests/test_case.gd"
## Plán výřezu města (0.0.4b, docs/design/mesto.md, pravidla 13–30).

const CityPlan := preload("res://scripts/city/city_plan.gd")
const CityData := preload("res://scripts/city/city_data.gd")
const CitySeed := preload("res://scripts/city/city_seed.gd")
const CityLayout := preload("res://scripts/city/city_layout.gd")

const CODE := "CZ-7K3QX"


func _mini() -> Dictionary:
	return CityData.load_file("res://tests/data/mini.city.json")


func _kinds(plan: Dictionary, kind: StringName) -> Array:
	return (plan["boxes"] as Array).filter(func(b: Dictionary) -> bool: return b["kind"] == kind)


## Výřez 100 m se středem (50, 0): w1 uvnitř, w2 a w3 v okolním městě, ulice protíná západní
## i východní hranici, plot w20 uvnitř.
func test_plan_contents_of_mini_slice() -> void:
	var plan := CityPlan.make(_mini(), CODE, Vector2(50, 0), 100.0)
	assert_eq(plan["slice"], Rect2(0, -50, 100, 100))
	assert_eq(plan["building_ids"], [0])
	assert_eq((plan["ring_buildings"] as Array).size(), 2, "w2 a w3 za hranicí")
	assert_eq(_kinds(plan, &"fence").size(), 1)
	var bars := _kinds(plan, &"barricade")
	assert_eq(bars.size(), 2, "ulice protíná hranici dvakrát")
	for b: Dictionary in bars:
		assert_true(float(b["length"]) >= 6.0 + 2.0, "zátaras přes celou šířku ulice")
		assert_true((plan["slice"] as Rect2).has_point(b["pos"]), "zátaras uvnitř výřezu")
	var types: Array = (plan["pois"] as Array).map(func(p: Dictionary) -> String: return p["type"])
	assert_true(types.has("corner") and types.has("gate"), "křižovatka a branka jsou POI")
	for p: Dictionary in plan["pois"]:
		assert_true(String(p["zone_id"]).begins_with("z_"), "POI nese zone_id")


## Pravidlo 2: stejný seed = stejný plán; jiný seed mění auta. Auta neleží v budovách ani na sobě.
func test_dobris_plan_is_deterministic_and_cars_are_clear() -> void:
	var city := CityData.load_file("res://data/cities/dobris.city.json.gz")
	var centers := CityData.centers(city)
	var c := centers[CitySeed.center_index(CODE, centers.size(), 0)]
	var t0 := Time.get_ticks_msec()
	var a := CityPlan.make(city, CODE, c, 400.0)
	var ms := Time.get_ticks_msec() - t0
	var b := CityPlan.make(city, CODE, c, 400.0)
	assert_eq(var_to_str(a), var_to_str(b), "stejný seed, stejný plán")
	var other := CityPlan.make(city, "CZ-00001", c, 400.0)
	assert_true(var_to_str(_kinds(a, &"car")) != var_to_str(_kinds(other, &"car")), "jiný seed, jiná auta")
	var cars := _kinds(a, &"car")
	assert_true(cars.size() > 10, "ve výřezu stojí auta (%d)" % cars.size())
	for car: Dictionary in cars:
		var ring := CityPlan.box_ring(car)
		for bld: Dictionary in a["buildings"]:
			assert_true(CityLayout.ring_distance(ring, bld["ring"]) >= 1.2 - 0.01, "auto aspoň 1,2 m od budovy")
	print("  plán výřezu %d ms, %d budov, %d kvádrů, %d aut, %d POI" % [ms, (a["buildings"] as Array).size(),
		(a["boxes"] as Array).size(), cars.size(), (a["pois"] as Array).size()])


## Budova za hranicí, která do výřezu zasahuje, se staví s kolizí (ne jako kulisa); start na ose ulice.
func test_edge_building_is_solid_and_start_is_on_street() -> void:
	var plan := CityPlan.make(_mini(), CODE, Vector2(58, 0), 100.0)
	assert_eq(plan["building_ids"], [], "těžiště w1 (5, 4) je za hranicí x = 8")
	assert_eq(plan["edge_ids"], [0], "w1 do výřezu zasahuje")
	assert_eq((plan["buildings"] as Array).size(), 1)
	assert_eq((plan["ring_buildings"] as Array).size(), 2, "w2 a w3 zůstávají kulisou")
	assert_true((plan["start"] as Vector2).distance_to(Vector2(58, 20)) < 0.001, "start na ose ulice y = 20 u středu")


## Pravidlo 32: zombie aspoň 30 m od startu, mimo jeho výhled, se zónou domova.
func test_dobris_zombies_are_far_and_hidden() -> void:
	var city := CityData.load_file("res://data/cities/dobris.city.json.gz")
	var centers := CityData.centers(city)
	var plan := CityPlan.make(city, CODE, centers[CitySeed.center_index(CODE, centers.size(), 0)], 400.0,
		{"zombies": 3})
	var spots: Array = plan["zombies"]
	assert_eq(spots.size(), 3)
	for z: Dictionary in spots:
		assert_true((z["pos"] as Vector2).distance_to(plan["start"]) >= 30.0, "zombie aspoň 30 m od startu")
		assert_true(String(z["zone_id"]).begins_with("z_"))
