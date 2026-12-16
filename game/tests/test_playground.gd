extends "res://tests/test_case.gd"
## Hřiště (2026-12-16): náhodná místa zombie, dost daleko od hráče, od sebe a mimo překážky.

const Spawn := preload("res://scripts/level/playground_spawn.gd")
const ArenaScript := preload("res://scenes/level/zombie_arena.gd")

const PLAYER := Vector3(8.0, 0.1, 12.0)


func _pick(seed: int, count: int = 3) -> Array[Vector3]:
	return Spawn.pick_spawn_points(seed, count, PLAYER, 12.0, 4.0, ArenaScript.WALLS + ArenaScript.COVER,
		ArenaScript.HALF, 0.6)


func test_same_seed_gives_same_points() -> void:
	var a := _pick(42)
	var b := _pick(42)
	assert_eq(a.size(), 3)
	assert_eq(a, b)


func test_points_keep_distance_from_player_and_each_other() -> void:
	for seed in range(1, 60):
		var pts := _pick(seed)
		assert_eq(pts.size(), 3, "seed %d" % seed)
		for i in pts.size():
			var p := pts[i]
			assert_true(Vector2(p.x - PLAYER.x, p.z - PLAYER.z).length() >= 12.0, "seed %d: blízko hráče %s" % [seed, p])
			for j in range(i + 1, pts.size()):
				assert_true(Vector2(p.x - pts[j].x, p.z - pts[j].z).length() >= 4.0, "seed %d: blízko sebe" % seed)


## Mimo zdi i greybox kryty hřiště (zídky, auta, plot).
func test_points_stay_in_arena_and_clear_of_walls_and_cover() -> void:
	for seed in range(1, 60):
		for p in _pick(seed):
			assert_true(absf(p.x) <= ArenaScript.HALF - 0.6 and absf(p.z) <= ArenaScript.HALF - 0.6, "v aréně %s" % p)
			for w: Array in ArenaScript.WALLS + ArenaScript.COVER:
				var inside: bool = absf(p.x - w[0]) < w[2] * 0.5 + 0.6 and absf(p.z - w[1]) < w[3] * 0.5 + 0.6
				assert_true(not inside, "seed %d: %s v překážce %s" % [seed, p, w])


func test_different_seeds_give_different_points() -> void:
	assert_true(_pick(1) != _pick(2), "jiný seed, jiné rozestavení")


## Zombie stojí zády k hráči (odchylka do ±90°), ať ho v kuželu zraku hned nevidí.
func test_spawn_yaw_faces_away_from_player() -> void:
	var at := Vector3(-5.0, 0.0, -8.0)
	for t in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		var yaw := Spawn.spawn_yaw(at, PLAYER, t)
		var forward := Vector2(-sin(yaw), -cos(yaw))
		var to_player := Vector2(PLAYER.x - at.x, PLAYER.z - at.z).normalized()
		assert_true(forward.dot(to_player) <= 0.0001, "t %s: hráč za zády" % t)
	var away := Spawn.spawn_yaw(at, PLAYER, 0.0)
	assert_almost_eq(Vector2(-sin(away), -cos(away)).dot(Vector2(PLAYER.x - at.x, PLAYER.z - at.z).normalized()), -1.0, 0.001)


func test_is_spawn_ok_rejects_point_inside_cover() -> void:
	var c: Array = ArenaScript.COVER[0]
	var inside := Vector3(c[0], 0.0, c[1])
	var none: Array[Vector3] = []
	assert_true(not Spawn.is_spawn_ok(inside, none, Vector3(100, 0, 100), 12.0, 4.0, ArenaScript.COVER, 0.6),
		"střed krytu")
	assert_true(Spawn.is_spawn_ok(inside, none, Vector3(100, 0, 100), 12.0, 4.0, ArenaScript.WALLS, 0.6),
		"bez krytů je místo volné")
