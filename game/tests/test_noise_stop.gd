extends "res://tests/test_case.gd"
## Hledání v okruhu kolem hluku (docs/design/zivost_z_knih.md, bod 3, pravidla 6-10).

const NoiseStop := preload("res://scripts/zombie/noise_stop_logic.gd")


func test_radius_shrinks_with_loudness_and_repeats_and_has_floor() -> void:
	assert_almost_eq(NoiseStop.radius(3.0, 4.0, 8.0, 0, 0.65, 0.6), 3.0, 0.0001, "slabý první hluk = plný okruh")
	assert_almost_eq(NoiseStop.radius(3.0, 16.0, 8.0, 0, 0.65, 0.6), 1.5, 0.0001, "dvojnásobný hluk = poloviční okruh")
	assert_almost_eq(NoiseStop.radius(3.0, 8.0, 8.0, 1, 0.65, 0.6), 1.95, 0.0001, "opakování zmenší okruh")
	assert_almost_eq(NoiseStop.radius(3.0, 40.0, 8.0, 3, 0.65, 0.6), 0.6, 0.0001, "nejmenší okruh")


func test_pick_is_uniform_in_disk_and_deterministic() -> void:
	var c := Vector3(5.0, 1.0, -2.0)
	assert_vec_almost_eq(NoiseStop.pick(c, 3.0, 0.0, 0.3), c, 0.0001, "u1 = 0 je střed")
	var p := NoiseStop.pick(c, 3.0, 1.0, 0.0)
	assert_vec_almost_eq(p, c + Vector3(3.0, 0.0, 0.0), 0.0001, "u1 = 1, úhel 0 = okraj na +X")
	var q := NoiseStop.pick(c, 2.0, 0.25, 0.25)
	assert_almost_eq(Vector2(q.x - c.x, q.z - c.z).length(), 1.0, 0.0001, "poloměr = r × sqrt(u1)")
	assert_almost_eq(q.y, c.y, 0.0001, "výška se nemění")
	assert_vec_almost_eq(NoiseStop.pick(c, 2.0, 0.25, 0.25), q, 0.0, "stejný vstup = stejný bod")


func test_repeats_counts_chain_of_close_recent_noises() -> void:
	var h: Array[Dictionary] = []
	assert_eq(NoiseStop.repeats(h, Vector3.ZERO, 10.0, 12.0), 0, "prázdná historie")
	NoiseStop.remember(h, Vector3(0.0, 0.0, 0.0), 0.0)
	assert_eq(NoiseStop.repeats(h, Vector3(2.0, 0.0, 0.0), 10.0, 12.0), 1, "blízko a v čase = 1")
	assert_eq(NoiseStop.repeats(h, Vector3(5.0, 0.0, 0.0), 10.0, 12.0), 0, "dál než 4 m")
	assert_eq(NoiseStop.repeats(h, Vector3(1.0, 0.0, 0.0), 13.0, 12.0), 0, "po oknu")
	NoiseStop.remember(h, Vector3(3.0, 0.0, 0.0), 10.0)
	assert_eq(NoiseStop.repeats(h, Vector3(4.0, 0.0, 0.0), 15.0, 12.0), 2, "řetěz dvou")
	assert_eq(NoiseStop.repeats(h, Vector3(4.0, 0.0, 0.0), 23.0, 12.0), 0, "poslední článek je mimo okno")
	for i in 20:
		NoiseStop.remember(h, Vector3.ZERO, 30.0 + i)
	assert_true(h.size() <= NoiseStop.HISTORY_MAX, "historie je omezená")


func test_fit_radius_keeps_total_deviation_under_cap() -> void:
	var noise := Vector3(0.0, 0.0, 0.0)
	var perceived := Vector3(1.5, 0.0, 0.0)
	assert_almost_eq(NoiseStop.fit_radius(3.0, noise, perceived), 2.5, 0.0001, "4 m − 1,5 m odchylky sluchu")
	assert_almost_eq(NoiseStop.fit_radius(1.0, noise, perceived), 1.0, 0.0001, "menší okruh se nemění")
	assert_almost_eq(NoiseStop.fit_radius(3.0, noise, Vector3(6.0, 0.0, 0.0)), 0.0, 0.0001, "nikdy záporný")
