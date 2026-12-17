extends "res://tests/test_case.gd"
## Spawn a rozpočet zombií (0.0.9a, sireni.md pravidla 18–24).

const Budget := preload("res://scripts/spread/spawn_budget.gd")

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


func test_quota_never_exceeds_budget() -> void:
	assert_eq(Budget.zone_quota(10, 0.5), 5)
	assert_eq(Budget.zone_quota(10, 0.04), 0)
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
