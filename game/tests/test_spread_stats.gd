extends "res://tests/test_case.gd"
## Záznam šíření pro F3, záznam pokusů a boty (sireni.md pravidlo 58).

const Stats := preload("res://scripts/spread/spread_stats.gd")


func test_residents_average_by_player_zone_state() -> void:
	var s := Stats.new_stats()
	Stats.add_circle(s, 2, 3)
	Stats.add_circle(s, 2, 4)
	Stats.add_circle(s, 3, 5)
	var avg := Stats.averages(s)
	assert_almost_eq(float(avg[2]), 3.5, 0.0001, "chaos: (3 + 4) / 2")
	assert_almost_eq(float(avg[3]), 5.0, 0.0001, "padlá")
	assert_true(not avg.has(1), "stav bez vzorků v průměrech není")


func test_closest_head_and_member_keep_minimum() -> void:
	var s := Stats.new_stats()
	Stats.add_closest(s, 40.0, INF)
	Stats.add_closest(s, 25.0, 30.0)
	Stats.add_closest(s, 35.0, 18.0)
	assert_almost_eq(float(s["head_min"]), 25.0, 0.0001)
	assert_almost_eq(float(s["member_min"]), 18.0, 0.0001)


func test_residents_in_circle_counts_flat_distance() -> void:
	var pts := PackedVector2Array([Vector2(0, 0), Vector2(49.9, 0), Vector2(30, 40.1), Vector2(-50, 0.5)])
	assert_eq(Stats.count_in_circle(pts, Vector2.ZERO, 50.0), 2, "50 m včetně hranice, (30, 40.1) a (-50, 0.5) venku")
