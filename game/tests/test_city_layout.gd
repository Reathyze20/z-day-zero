extends "res://tests/test_case.gd"
## Rozvržení města (0.0.4b, docs/design/mesto.md, pravidla 18–23): třídy bariér, auta, skuliny.

const CityLayout := preload("res://scripts/city/city_layout.gd")
const CityMetrics := preload("res://scripts/city/city_metrics.gd")
const Vault := preload("res://scripts/level/vault_logic.gd")


func test_barrier_classes_by_type_and_one_look_each() -> void:
	var fence := CityLayout.barrier_class("fence")
	var gate := CityLayout.barrier_class("gate")
	var hedge := CityLayout.barrier_class("hedge")
	var wall := CityLayout.barrier_class("wall")
	assert_eq([fence["height"], gate["height"], hedge["height"], wall["height"]], [1.0, 1.2, 1.4, 1.8])
	for c: Dictionary in [fence, gate]:
		assert_true(c["vaultable"] and Vault.is_vaultable_size(Vector3(c["thickness"], c["height"], 3.0)), "plot a branka jdou přelézt")
		assert_true(not c["blocks_view"], "přes plot je vidět")
	for c: Dictionary in [hedge, wall]:
		assert_true(not c["vaultable"] and not Vault.is_vaultable_size(Vector3(c["thickness"], c["height"], 3.0)))
		assert_true(c["blocks_view"], "živý plot a zeď blokují zrak (> 1,2 m)")
	assert_eq(CityLayout.barrier_class("retaining_wall")["kind"], &"wall", "neznámý typ = zeď")
	var colors := {}
	for c: Dictionary in [fence, gate, hedge, wall, CityLayout.barrier_class("barricade")]:
		colors[c["color"]] = true
	assert_eq(colors.size(), 5, "každá třída má vlastní barvu (pravidlo 19)")


static func _rng(value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = value
	return rng


func test_street_cars_parallel_with_gaps_for_one_person() -> void:
	var street := PackedVector2Array([Vector2(0, 0), Vector2(100, 0)])
	var cars := CityLayout.street_cars(street, 6.0, 1.0, 1.2, 1.8, _rng(7))
	assert_true(cars.size() >= 28, "plná hustota: řada aut na obou stranách (%d)" % cars.size())
	var by_side := {}
	for car: Dictionary in cars:
		var pos: Vector2 = car["pos"]
		assert_almost_eq(absf(fmod(car["yaw"], PI)), 0.0, 0.001, "auto stojí podélně s ulicí")
		assert_true(absf(pos.y) + CityMetrics.CAR_WIDTH * 0.5 <= 3.0 + 0.001, "auto je ve vozovce")
		assert_true(absf(pos.y) >= 1.0, "a u kraje, ne uprostřed")
		(by_side.get_or_add(signf(pos.y), []) as Array).append(pos.x)
	for xs: Array in by_side.values():
		xs.sort()
		for i in xs.size() - 1:
			var gap: float = xs[i + 1] - xs[i] - CityMetrics.CAR_LENGTH
			assert_true(gap >= 1.2 - 0.001, "mezera aspoň PASS_1 (%.2f)" % gap)
	assert_eq(CityLayout.street_cars(street, 6.0, 0.0, 1.2, 1.8, _rng(7)).size(), 0, "hustota 0 = žádná auta")
	assert_eq(CityLayout.street_cars(street, 6.0, 0.5, 1.2, 1.8, _rng(3)),
		CityLayout.street_cars(street, 6.0, 0.5, 1.2, 1.8, _rng(3)), "stejná náhoda = stejná auta")
	assert_eq(CityLayout.street_cars(PackedVector2Array([Vector2(0, 0), Vector2(6, 0)]), 6.0, 1.0, 1.2, 1.8, _rng(1)).size(), 0,
		"krátký úsek bez aut (okraje u křižovatek)")


func test_parking_cars_in_rows_inside_area() -> void:
	var lot := PackedVector2Array([Vector2(0, 0), Vector2(30, 0), Vector2(30, 20), Vector2(0, 20)])
	var cars := CityLayout.parking_cars(lot, 1.0, 1.2, 1.8, _rng(5))
	assert_true(cars.size() >= 20, "plné parkoviště 30 × 20 m má aspoň dvě dvojřady (%d)" % cars.size())
	for car: Dictionary in cars:
		for corner in CityLayout.car_ring(car):
			assert_true(Geometry2D.is_point_in_polygon(corner, lot), "auto celé na ploše")
	for i in cars.size():
		for j in range(i + 1, cars.size()):
			var d := CityLayout.ring_distance(CityLayout.car_ring(cars[i]), CityLayout.car_ring(cars[j]))
			assert_true(d < 0.01 or d >= 1.2 - 0.01, "auta se dotýkají (dvojřada), nebo je mezi nimi aspoň PASS_1 (%.2f)" % d)
	assert_eq(CityLayout.parking_cars(lot, 0.0, 1.2, 1.8, _rng(5)).size(), 0)


func test_ring_distance() -> void:
	var a := PackedVector2Array([Vector2(0, 0), Vector2(2, 0), Vector2(2, 2), Vector2(0, 2)])
	var b := PackedVector2Array([Vector2(3, 0), Vector2(5, 0), Vector2(5, 2), Vector2(3, 2)])
	var c := PackedVector2Array([Vector2(1, 1), Vector2(4, 1), Vector2(4, 4), Vector2(1, 4)])
	assert_almost_eq(CityLayout.ring_distance(a, b), 1.0)
	assert_almost_eq(CityLayout.ring_distance(a, c), 0.0, 0.0001, "překryv = 0")


func test_gaps_narrower_than_pass_are_closed_at_both_ends() -> void:
	var a := PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 5), Vector2(0, 5)])
	var near := PackedVector2Array([Vector2(0, 5.8), Vector2(10, 5.8), Vector2(10, 9), Vector2(0, 9)])
	var far := PackedVector2Array([Vector2(0, 6.5), Vector2(10, 6.5), Vector2(10, 9), Vector2(0, 9)])
	var touching := PackedVector2Array([Vector2(0, 5), Vector2(10, 5), Vector2(10, 9), Vector2(0, 9)])
	var fillers := CityLayout.gap_fillers([a, near], CityMetrics.PASS_1)
	var xs: Array[float] = []
	for f: PackedVector2Array in fillers:
		assert_almost_eq(f[0].distance_to(f[1]), 0.8, 0.001, "výplň přes celou skulinu")
		xs.append(snappedf((f[0].x + f[1].x) * 0.5, 0.01))
	assert_true(xs.has(0.0) and xs.has(10.0), "skulina zavřená na obou koncích %s" % [xs])
	assert_eq(CityLayout.gap_fillers([a, far], CityMetrics.PASS_1).size(), 0, "1,5 m projde, nezavírá se")
	assert_eq(CityLayout.gap_fillers([a, touching], CityMetrics.PASS_1).size(), 0, "dotyk není skulina")
