extends "res://tests/test_case.gd"
## Poslední známá poloha (docs/design/smysly.md, pravidla 31–35): obrys z kuliček, který po jedné mizí.

const Memory := preload("res://scripts/player/view_memory.gd")

const HEIGHT: float = 1.8
const RADIUS: float = 0.35


func test_sample_points_count_and_inside_capsule() -> void:
	var pts := Memory.sample_points(123, 60, HEIGHT, RADIUS)
	assert_eq(pts.size(), 60)
	for p in pts:
		assert_true(p.y >= -0.001 and p.y <= HEIGHT + 0.001, "výška v rozsahu kapsle")
		# Vzdálenost od osy kapsle (úsečka mezi středy polokoulí) nesmí překročit poloměr.
		var y := clampf(p.y, RADIUS, HEIGHT - RADIUS)
		var d := Vector3(p.x, p.y - y, p.z).length()
		assert_almost_eq(d, RADIUS, 0.001, "bod leží na povrchu kapsle")


func test_sample_points_deterministic_by_seed() -> void:
	var a := Memory.sample_points(7, 40, HEIGHT, RADIUS)
	var b := Memory.sample_points(7, 40, HEIGHT, RADIUS)
	var c := Memory.sample_points(8, 40, HEIGHT, RADIUS)
	assert_eq(a, b, "stejný seed, stejné body")
	assert_true(a != c, "jiný seed, jiné body")


func test_sample_points_cover_whole_height() -> void:
	var pts := Memory.sample_points(5, 120, HEIGHT, RADIUS)
	var lo := INF
	var hi := -INF
	for p in pts:
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	assert_true(lo < 0.3 and hi > HEIGHT - 0.3, "obrys sahá od nohou k hlavě")


func test_fade_order_is_permutation() -> void:
	var order := Memory.fade_order(9, 30)
	assert_eq(order.size(), 30)
	var seen: Dictionary = {}
	for r in order:
		assert_true(r >= 0 and r < 30)
		seen[r] = true
	assert_eq(seen.size(), 30, "každé pořadí právě jednou")
	assert_eq(order, Memory.fade_order(9, 30), "deterministické")
	assert_true(order != Memory.fade_order(10, 30), "jiný seed, jiné pořadí")


func test_alpha_all_visible_at_start_none_at_end() -> void:
	for rank in 10:
		assert_almost_eq(Memory.dot_alpha(rank, 10, 0.0, 2.5, 0.3), 1.0, 0.0001, "na začátku vidět všechny")
		assert_almost_eq(Memory.dot_alpha(rank, 10, 2.5, 2.5, 0.3), 0.0, 0.0001, "na konci žádná")
	assert_almost_eq(Memory.dot_alpha(0, 10, 99.0, 2.5, 0.3), 0.0, 0.0001, "po konci nic")


func test_alpha_disappears_one_by_one() -> void:
	# Pořadí 0 zmizí první (v čase total/count), poslední (count-1) až na konci.
	assert_almost_eq(Memory.dot_alpha(0, 10, 0.25, 2.5, 0.0), 0.0, 0.0001, "první zmizela v 1/10 času")
	assert_almost_eq(Memory.dot_alpha(9, 10, 0.25, 2.5, 0.0), 1.0, 0.0001, "poslední ještě svítí")
	assert_almost_eq(Memory.dot_alpha(9, 10, 2.49, 2.5, 0.0), 1.0, 0.0001, "poslední drží skoro do konce")
	# S měkkým koncem: půl cesty k zmizení je půl průhlednosti.
	assert_almost_eq(Memory.dot_alpha(4, 10, 1.1, 2.5, 0.3), 0.5, 0.01, "mizí plynule 0,3 s před svým časem")


func test_alive_count_decreases_monotonically() -> void:
	var last := 999
	for step in 11:
		var t := 2.5 * float(step) / 10.0
		var n := Memory.alive_count(20, t, 2.5, 0.3)
		assert_true(n <= last, "počet kuliček neroste")
		last = n
	assert_eq(Memory.alive_count(20, 0.0, 2.5, 0.3), 20)
	assert_eq(Memory.alive_count(20, 2.5, 2.5, 0.3), 0)


func test_zero_time_means_no_outline() -> void:
	assert_almost_eq(Memory.dot_alpha(0, 10, 0.0, 0.0, 0.3), 0.0, 0.0001, "čas 0 = nic")
	assert_true(Memory.is_expired(0.0, 0.0))
	assert_true(Memory.is_expired(2.5, 2.5))
	assert_true(not Memory.is_expired(2.0, 2.5))
