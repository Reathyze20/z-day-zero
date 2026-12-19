extends "res://tests/test_case.gd"
## Životní cyklus interiérů ve městě (0.0.12 Pilot ve městě, pravidla 4 a 7; interiery.md 40–45).

const Life := preload("res://scripts/building/interior_lifecycle.gd")
const Brain := preload("res://scripts/zombie/zombie_brain.gd")
const CityPlan := preload("res://scripts/city/city_plan.gd")
const CityData := preload("res://scripts/city/city_data.gd")
const CitySeed := preload("res://scripts/city/city_seed.gd")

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
