extends "res://tests/test_case.gd"
## LOD AI zombií (BUG-37): vzdálené klidné zombie přemýšlejí jen každý N-tý fyzikální snímek.

const Lod := preload("res://scripts/zombie/ai_lod.gd")


func test_near_or_busy_zombie_thinks_every_frame() -> void:
	for frame in 6:
		assert_true(Lod.think_now(frame, 0, 3, 20.0, 35.0, true), "v dosahu hráče: každý snímek")
		assert_true(Lod.think_now(frame, 0, 3, 80.0, 35.0, false), "neklidná (hluk, honička): každý snímek")
		assert_true(Lod.think_now(frame, 0, 1, 80.0, 35.0, true), "LOD vypnuté (every 1)")


func test_far_calm_zombie_thinks_every_nth_frame_spread_by_slot() -> void:
	var a := 0
	var b := 0
	var both := 0
	for frame in 12:
		var ta := Lod.think_now(frame, 0, 3, 80.0, 35.0, true)
		var tb := Lod.think_now(frame, 1, 3, 80.0, 35.0, true)
		a += 1 if ta else 0
		b += 1 if tb else 0
		both += 1 if ta and tb else 0
	assert_eq(a, 4, "každý třetí snímek")
	assert_eq(b, 4, "každý třetí snímek")
	assert_eq(both, 0, "jiný slot = jiný snímek (rozložení zátěže)")


func test_calm_only_in_wander_without_stimulus() -> void:
	assert_true(Lod.calm(true, false, false), "bloudí bez podnětu")
	assert_true(not Lod.calm(false, false, false), "jiný stav než bloudění")
	assert_true(not Lod.calm(true, true, false), "čeká slyšený hluk nebo zahlédnutí")
	assert_true(not Lod.calm(true, false, true), "tělo zaneprázdněné (zásah, leží, přelézá, bouchá)")
