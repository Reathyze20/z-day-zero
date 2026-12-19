extends "res://tests/test_case.gd"
## Životní cyklus interiérů ve městě (0.0.12 Pilot ve městě, pravidla 4 a 7; interiery.md 40–45).

const Life := preload("res://scripts/building/interior_lifecycle.gd")
const Brain := preload("res://scripts/zombie/zombie_brain.gd")
const CityPlan := preload("res://scripts/city/city_plan.gd")
const CityData := preload("res://scripts/city/city_data.gd")
const CitySeed := preload("res://scripts/city/city_seed.gd")
const Plan := preload("res://scripts/building/building_plan.gd")
const Build := preload("res://scripts/building/building_build.gd")
const DoorLogic := preload("res://scripts/building/door_logic.gd")

const CODE := "CZ-7K3QX"

static var _plan_cache: Dictionary = {}


func _city_plan() -> Dictionary:
	if _plan_cache.is_empty():
		var city := CityData.load_file("res://data/cities/dobris.city.json.gz")
		var centers := CityData.centers(city)
		_plan_cache = CityPlan.make(city, CODE, centers[CitySeed.center_index(CODE, centers.size(), 0)], 400.0)
	return _plan_cache


## Jeden krok cyklu nad plánem města: hráč v `p`, `alive` = id živých interiérů (mění se na místě).
func _step(buildings: Array, p: Vector2, alive: Dictionary, max_n: int) -> void:
	var entries := Life.entries(buildings, PackedVector2Array([p]), alive, {}, -1)
	var r := Life.step(entries, 25.0, 40.0, max_n)
	for id: int in r["drop"]:
		alive.erase(id)
	for id: int in r["spawn"]:
		alive[id] = true


## Pravidlo 4 (interiery.md 40): vznik blíž než 25 m od vstupních dveří, zánik až za 40 m (hystereze).
func test_city_spawn_and_drop_with_hysteresis() -> void:
	var buildings: Array = _city_plan()["buildings"]
	var b: Dictionary = buildings[0]
	var door: Vector2 = b["doors"][0][0]
	var n: Vector2 = b["doors"][0][1]
	var id := int(b["id"])
	var alive := {}
	var walk: Array = [[60.0, false], [26.0, false], [24.0, true], [10.0, true], [30.0, true], [39.0, true],
		[41.0, false], [30.0, false], [26.0, false], [24.5, true]]
	for step: Array in walk:
		_step(buildings, door + n * float(step[0]), alive, 10000)
		assert_eq(alive.has(id), bool(step[1]), "hráč %.1f m od dveří" % float(step[0]))


func _e(id: int, dist: float, alive: bool, busy: bool = false, home: bool = false) -> Dictionary:
	return {"id": id, "dist": dist, "alive": alive, "busy": busy, "home": home}


## Pravidla 41 a 45: nejvýš `max` živých mimo domov; bližší vytlačí nejvzdálenější neobsazený, obsazený
## (hráč nebo zombie uvnitř) a domov nezanikají a domov se do limitu nepočítá.
func test_limit_drops_farthest_free_and_keeps_home() -> void:
	var list: Array[Dictionary] = [_e(1, 20.0, true), _e(2, 24.0, true, true), _e(3, 30.0, true),
		_e(4, 5.0, false), _e(5, 50.0, true, false, true), _e(6, 8.0, false)]
	var r := Life.step(list, 25.0, 40.0, 3)
	assert_eq(r["spawn"], [4, 6] as Array[int], "bližší vzniknou")
	assert_eq(r["drop"], [3, 1] as Array[int], "zaniká nejvzdálenější neobsazený, obsazený 2 zůstane")
	var busy_only: Array[Dictionary] = [_e(1, 10.0, true, true), _e(2, 12.0, true, true), _e(3, 3.0, false)]
	var r2 := Life.step(busy_only, 25.0, 40.0, 2)
	assert_eq(r2["spawn"], [] as Array[int], "plno a nikdo nesmí zaniknout")
	assert_eq(r2["drop"], [] as Array[int])
	var shrink: Array[Dictionary] = [_e(1, 10.0, true), _e(2, 12.0, true), _e(3, 14.0, true)]
	assert_eq(Life.step(shrink, 25.0, 40.0, 1)["drop"], [3, 2] as Array[int], "po snížení limitu")
	var home: Array[Dictionary] = [_e(9, 20.0, false, false, true), _e(1, 10.0, true)]
	assert_eq(Life.step(home, 25.0, 40.0, 1)["spawn"], [9] as Array[int], "domov se do limitu nepočítá")


## Procházka výřezem: nikdy víc než 8 živých interiérů.
func test_city_walk_never_exceeds_max() -> void:
	var buildings: Array = _city_plan()["buildings"]
	var alive := {}
	var peak := 0
	var slice: Rect2 = _city_plan()["slice"]
	for i in 81:
		var t := float(i) / 80.0
		_step(buildings, slice.position + slice.size * Vector2(t, 0.3 + 0.4 * t), alive, 8)
		peak = maxi(peak, alive.size())
	assert_true(alive.size() <= 8 and peak <= 8, "nejvýš 8 (špička %d)" % peak)
	assert_true(peak >= 4, "ve městě jich vznikne víc najednou (špička %d)" % peak)


## Simulace jednoho interiéru daleko od hráče se zombií uvnitř (pravidlo 7): vrátí čas zániku, −1 = drží.
func _evict_sim(state: int, seen: bool, evict_s: float, seconds: float) -> float:
	var inside := true
	var timer := 0.0
	var dt := 0.1
	var t := 0.0
	while t < seconds:
		t += dt
		if inside:
			timer = Life.evict_timer(timer, dt, true, Life.is_calm(state), seen)
			if Life.should_evict(timer, evict_s):
				inside = false
		var list: Array[Dictionary] = [_e(1, 60.0, true, inside)]
		if (Life.step(list, 25.0, 40.0, 8)["drop"] as Array).has(1):
			return t
	return -1.0


## Pravidlo 7: interiér se zombií ve WANDER, kterou hráč nevidí, zanikne do `tune_interior_evict_s` + 1 s.
## Zombie v CHASE nebo SEARCH a zombie, kterou hráč vidí, interiér drží (pravidlo 44).
func test_wander_zombie_is_evicted_and_interior_drops() -> void:
	var dropped := _evict_sim(Brain.State.WANDER, false, 5.0, 20.0)
	assert_true(dropped > 0.0 and dropped <= 6.0, "zánik do 6 s (%.1f s)" % dropped)
	assert_true(_evict_sim(Brain.State.INVESTIGATE, false, 2.0, 20.0) <= 3.0, "INVESTIGATE taky")
	assert_eq(_evict_sim(Brain.State.CHASE, false, 5.0, 20.0), -1.0, "CHASE drží")
	assert_eq(_evict_sim(Brain.State.SEARCH, false, 5.0, 20.0), -1.0, "SEARCH drží")
	assert_eq(_evict_sim(Brain.State.WANDER, true, 5.0, 20.0), -1.0, "viděná zombie drží")
	assert_almost_eq(Life.evict_timer(3.0, 0.1, false, true, false), 0.0, 0.0001, "blízko = od nuly")


## Pravidlo 7: před nejbližší vstupní dveře mimo dohled; když jsou všechny v dohledu, čeká se (−1).
func test_evict_exit_is_nearest_hidden() -> void:
	var exits := PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(20, 0)])
	assert_eq(Life.pick_exit(exits, Vector2(9, 1), [true, true, true]), 1, "nejbližší")
	assert_eq(Life.pick_exit(exits, Vector2(9, 1), [true, false, true]), 0, "nejbližší skrytý (shoda: dřívější)")
	assert_eq(Life.pick_exit(exits, Vector2(9, 1), [false, false, false]), -1, "všechny v dohledu")


## Pravidlo 42: stavba po krocích, jedno patro za krok, poslední krok střecha a navigace; fasáda má barvu
## budovy z města (pravidlo 43).
func test_stepwise_build_in_small_steps() -> void:
	var fp := PackedVector2Array([Vector2(0, 0), Vector2(12, 0), Vector2(12, 9), Vector2(0, 9)])
	var plan := Plan.make(fp, 2, [[Vector2(6, 9), Vector2(0, 1)]], "rodinny_dum", 3, "b")
	var it := Interior.new()
	it.setup(plan, 3, null)
	it.stepwise = true
	it.exterior_color = Color(0.9, 0.1, 0.1)
	assert_true(not it.build_step(), "uzel přízemí")
	assert_eq(it.floor_nodes.size(), 1, "jedno patro po prvním kroku")
	assert_true(not it.built, "ještě není hotový")
	var steps := 1
	while not it.build_step():
		steps += 1
		assert_true(it.roof == null, "střecha až v posledním kroku")
	steps += 1
	assert_eq(steps, Build.build_steps(plan).size(), "jeden krok seznamu za volání")
	assert_true(it.built and it.roof != null, "hotový se střechou")
	assert_eq(it.floor_nodes.size(), 2, "dvě patra")
	assert_true(it.build_step(), "hotový zůstane hotový")
	assert_true((it.get("_mats") as Dictionary).has(Color(0.9, 0.1, 0.1)), "fasáda v barvě budovy")
	it.free()


## Pomocná „uvnitř budovy“ pro položené předměty a obsazenost: půdorys a výška pater ve světě.
func test_contains_inside_footprint_and_floors() -> void:
	var fp := PackedVector2Array([Vector2(0, 0), Vector2(12, 0), Vector2(12, 9), Vector2(0, 9)])
	var plan := Plan.make(fp, 2, [[Vector2(6, 9), Vector2(0, 1)]], "rodinny_dum", 3, "b")
	var xf := Interior.frame_transform(plan["frame"])
	assert_true(Life.contains(plan, xf, Vector3(6, 1, 4.5)), "uprostřed přízemí")
	assert_true(not Life.contains(plan, xf, Vector3(6, 1, 12)), "před dveřmi")
	assert_true(not Life.contains(plan, xf, Vector3(6, 7, 4.5)), "nad střechou (2 patra = 6 m)")
	assert_true(Life.contains(plan, xf, Vector3(6, 4, 4.5)), "v patře")


## Pravidlo 7: kam přestěhovat zombii – venkovní body vstupních dveří ve světě, natočené ven od budovy.
func test_entry_exits_outside_doors_facing_out() -> void:
	var fp := PackedVector2Array([Vector2(0, 0), Vector2(12, 0), Vector2(12, 9), Vector2(0, 9)])
	var plan := Plan.make(fp, 1, [[Vector2(6, 9), Vector2(0, 1)]], "rodinny_dum", 3, "b")
	var exits := Life.entry_exits(plan, Interior.frame_transform(plan["frame"]))
	assert_eq(exits.size(), 1, "jedny vstupní dveře")
	var pos: Vector3 = exits[0]["pos"]
	assert_almost_eq(pos.x, 6.0, 1.5, "u dveří podél zdi (plán dveře posune k místnosti)")
	assert_true(pos.z > 9.5 and pos.z < 10.5, "venku před dveřmi (z %.2f)" % pos.z)
	var yaw: float = exits[0]["yaw"]
	assert_vec_almost_eq(Vector3(-sin(yaw), 0.0, -cos(yaw)), Vector3(0, 0, 1), 0.01, "dopředu (−Z) = ven")


## Pravidlo 9: každá budova města, která není kulisa, má aspoň jedny vstupní dveře, které jdou otevřít nebo
## vypáčit (zamčené = páčení, `DoorLogic.press_action`); otevřené nebo rozbité jsou průchozí rovnou.
func test_every_city_building_has_usable_entry() -> void:
	var seed_value := absi(hash(CODE)) % 2147483647
	var bad: Array[int] = []
	var checked := 0
	for b: Dictionary in _city_plan()["buildings"]:
		var floors := maxi(1, int(round(float(b["height"]) / 3.0)))
		var plan := Plan.make(b["ring"], floors, b["doors"], String(b["type"]), seed_value, str(b["id"]))
		if bool(plan["prop"]):
			continue
		checked += 1
		var ok := false
		var doors: Array = plan["doors"]
		for di in doors.size():
			var d: Dictionary = doors[di]
			if not bool(d["entry"]):
				continue
			var st := Plan.door_state(seed_value, str(b["id"]), Plan.door_id(plan, 0, di), int(d["kind"]),
				String(plan["type"]))
			if st == DoorLogic.State.OPEN or st == DoorLogic.State.BROKEN \
					or DoorLogic.press_action(st) != DoorLogic.Action.NONE:
				ok = true
		if not ok:
			bad.append(int(b["id"]))
	assert_true(checked > 100, "budov s interiérem: %d" % checked)
	assert_eq(bad, [] as Array[int], "budovy bez použitelných vstupních dveří")


## F3 (pravidlo 29): budova pod kurzorem = první střecha na paprsku kamery, jinak půdorys na zemi.
func test_building_under_ray_prefers_roof_hit() -> void:
	var low := {"id": 1, "height": 3.0, "ring": PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10),
		Vector2(0, 10)])}
	var tall := {"id": 2, "height": 12.0, "ring": PackedVector2Array([Vector2(0, 12), Vector2(10, 12),
		Vector2(10, 22), Vector2(0, 22)])}
	var list := [low, tall]
	assert_eq(Life.building_under_ray(list, Vector3(5, 30, 5), Vector3.DOWN), 1, "svisle nad nízkou")
	# Šikmý paprsek: na zemi by dopadl do nízké budovy, ale nejdřív trefí střechu vysoké.
	var origin := Vector3(5, 30, 30)
	var target := Vector3(5, 0, 5)
	assert_eq(Life.building_under_ray(list, origin, (target - origin).normalized()), 2, "střecha vysoké blíž")
	assert_eq(Life.building_under_ray(list, Vector3(30, 30, 30), Vector3.DOWN), -1, "ulice")
