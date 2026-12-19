extends "res://tests/test_case.gd"
## Spawn a rozpočet zombií (0.0.9a, sireni.md pravidla 18–24).

const Budget := preload("res://scripts/spread/spawn_budget.gd")
const Model := preload("res://scripts/spread/spread_model.gd")
const Graph := preload("res://scripts/spread/zone_graph.gd")
const ZoneTests := preload("res://tests/test_zone_graph.gd")

const P := {"tune_spawn_min_dist": 20.0, "tune_active_radius": 50.0, "tune_active_hysteresis": 10.0,
	"tune_slow_share": 0.2}
const VIEW := Vector3(0, 0, -1)


func test_spawn_rejected_in_view_in_sight_in_home_and_too_close() -> void:
	var player := Vector3.ZERO
	assert_true(not Budget.is_valid_spawn(Vector3(0, 0, -30), player, VIEW, 90.0, false, false, P), "v zorném poli")
	assert_true(not Budget.is_valid_spawn(Vector3(10, 0, -30), player, VIEW, 90.0, false, false, P), "na okraji výseče")
	assert_true(not Budget.is_valid_spawn(Vector3(0, 0, 30), player, VIEW, 90.0, true, false, P), "za zády, ale na dohled v okruhu")
	assert_true(not Budget.is_valid_spawn(Vector3(0, 0, 30), player, VIEW, 90.0, false, true, P), "uvnitř domova")
	assert_true(not Budget.is_valid_spawn(Vector3(0, 0, 10), player, VIEW, 90.0, false, false, P), "blíž než min vzdálenost")
	assert_true(Budget.is_valid_spawn(Vector3(0, 0, 30), player, VIEW, 90.0, false, false, P), "za zády bez výhledu")
	assert_true(Budget.is_valid_spawn(Vector3(0, 0, 70), player, VIEW, 90.0, true, false, P), "za okruhem smí být i na dohled")


## Kvóty kruhu kolem bodu v mřížce zón `size` m, všechny zóny ve stavu `state` s `dwellings_ha` byty na ha.
func _circle_sum(size: float, at: Vector2, state: int, dwellings_ha: float) -> int:
	var g := Graph.from_zones(ZoneTests.grid_zones(4, 4, size))
	var p := Model.default_params()
	p["tune_ref_dwellings_ha"] = 40.0
	var raw: Dictionary = {}
	for id: StringName in Graph.ids(g):
		var poly: PackedVector2Array = g["zones"][id]["polygon"]
		var area: float = Graph.polygon_area(poly)
		var dens: float = Model.zone_density(state, int(roundf(dwellings_ha * area / 10000.0)), area, p)
		raw[id] = dens * Graph.area_in_circle(poly, at, 50.0)
	var q: Dictionary = Budget.circle_quotas(raw)
	var total: int = 0
	for k: Variant in q:
		total += int(q[k])
	return total


func test_circle_count_does_not_depend_on_zone_size() -> void:
	# Pravidlo 49: stejné f = stejný počet v kruhu 50 m, ať jsou zóny 200 m (město) nebo 60 m (plocha).
	for at: Vector2 in [Vector2(100, 100), Vector2(120, 120), Vector2(181, 64)]:
		assert_eq(_circle_sum(200.0, at, Model.ZoneState.FALLEN, 40.0), 5, "zóny 200 m, bod %s" % at)
		assert_eq(_circle_sum(60.0, at, Model.ZoneState.FALLEN, 40.0), 5, "zóny 60 m, bod %s" % at)
		assert_eq(_circle_sum(60.0, at, Model.ZoneState.CHAOS, 40.0), 3)
		assert_eq(_circle_sum(200.0, at, Model.ZoneState.NERVOUS, 40.0), 1)
	assert_eq(_circle_sum(60.0, Vector2(120, 120), Model.ZoneState.FALLEN, 56.0), 7, "f 1,4 = 7")
	assert_eq(_circle_sum(200.0, Vector2(120, 120), Model.ZoneState.FALLEN, 56.0), 7, "f 1,4 = 7")


func test_circle_quotas_largest_remainder() -> void:
	# Součet = zaokrouhlený součet, zbytky rozhodnou, shodu rozhodne id zóny.
	var q := Budget.circle_quotas({&"a": 1.4, &"b": 1.4, &"c": 1.4, &"d": 0.8})
	assert_eq(q[&"a"] + q[&"b"] + q[&"c"] + q[&"d"], 5, "round(5,0)")
	assert_eq(q[&"d"], 1, "největší zbytek 0,8")
	assert_eq([q[&"a"], q[&"b"], q[&"c"]], [2, 1, 1], "shoda zbytků: rozhodne nižší id")
	var q2 := Budget.circle_quotas({&"z_1": 0.3, &"z_0": 0.3})
	assert_eq(q2[&"z_0"] + q2[&"z_1"], 1, "0,6 → 1")
	assert_eq(q2[&"z_0"], 1, "shoda: nižší id")
	assert_eq(Budget.circle_quotas({&"a": 0.2, &"b": 0.2})[&"a"], 0, "0,4 → 0")
	assert_eq(Budget.circle_quotas({}), {})


func test_quota_never_exceeds_budget() -> void:
	var big := Budget.fit_quotas(Budget.circle_quotas({&"a": 17.6, &"b": 12.7, &"c": 3.2}), 30)
	assert_eq(big[&"a"] + big[&"b"] + big[&"c"], 30, "34 se ořízne na rozpočet")
	var q := Budget.fit_quotas({"a": 20, "b": 15, "c": 8}, 30)
	var total: int = 0
	for k in q:
		total += q[k]
	assert_eq(total, 30)
	assert_true(q["a"] <= 20 and q["b"] <= 15 and q["c"] <= 8)
	assert_eq(Budget.fit_quotas({"a": 3}, 30)["a"], 3, "pod rozpočtem beze změny")
	assert_eq(Budget.fit_quotas({"a": 3, "b": 4}, 0)["b"], 0)
	for active in range(0, 40):
		assert_eq(Budget.can_spawn(active, 30), active < 30)


func test_despawn_hysteresis_and_eviction_order() -> void:
	assert_true(not Budget.should_despawn(55.0, false, false, P), "uvnitř hystereze")
	assert_true(Budget.should_despawn(61.0, false, false, P))
	assert_true(not Budget.should_despawn(61.0, true, false, P), "hráč ho vidí")
	assert_true(not Budget.should_despawn(61.0, false, true, P), "honí hráče")
	var nodes := [{"kind": Budget.Kind.FRONT, "dist": 90.0, "visible": false},
		{"kind": Budget.Kind.RESIDENT, "dist": 30.0, "visible": false},
		{"kind": Budget.Kind.RESIDENT, "dist": 45.0, "visible": true},
		{"kind": Budget.Kind.RESIDENT, "dist": 40.0, "visible": false},
		{"kind": Budget.Kind.HUNTING, "dist": 80.0, "visible": false}]
	assert_eq(Budget.eviction_index(nodes), 3, "nejvzdálenější neviditelný rezident")
	assert_eq(Budget.eviction_index([nodes[0], nodes[4]]), -1, "fronta a lovící zůstanou")


func test_slow_mix_share() -> void:
	var slow: int = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in 1000:
		if Budget.is_slow(rng.randf(), P):
			slow += 1
	assert_true(slow > 150 and slow < 250, "~20 %%: %d" % slow)
