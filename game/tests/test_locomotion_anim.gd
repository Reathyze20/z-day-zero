extends "res://tests/test_case.gd"

const Loco := preload("res://scripts/anim/locomotion_anim.gd")
const Stamina := preload("res://scripts/player/stamina.gd")


func test_player_clip_follows_mode() -> void:
	assert_eq(Loco.clip_for_player(0.0, Stamina.Mode.IDLE, 0.2), "idle")
	assert_eq(Loco.clip_for_player(1.6, Stamina.Mode.SNEAK, 0.2), "sneak")
	assert_eq(Loco.clip_for_player(3.5, Stamina.Mode.WALK, 0.2), "walk")
	assert_eq(Loco.clip_for_player(6.5, Stamina.Mode.SPRINT, 0.2), "run")


func test_player_below_threshold_is_idle_in_any_mode() -> void:
	assert_eq(Loco.clip_for_player(0.1, Stamina.Mode.SPRINT, 0.2), "idle")
	assert_eq(Loco.clip_for_player(0.19, Stamina.Mode.WALK, 0.2), "idle")
	assert_eq(Loco.clip_for_player(0.2, Stamina.Mode.WALK, 0.2), "walk")


func test_zombie_clip_by_speed() -> void:
	assert_eq(Loco.clip_for_zombie(0.0, 0.2, 3.0), "idle")
	assert_eq(Loco.clip_for_zombie(1.0, 0.2, 3.0), "shamble")
	assert_eq(Loco.clip_for_zombie(2.2, 0.2, 3.0), "shamble")
	assert_eq(Loco.clip_for_zombie(4.5, 0.2, 3.0), "run")
	assert_eq(Loco.clip_for_zombie(6.0, 0.2, 3.0), "run")


func test_play_scale_is_ratio_clamped() -> void:
	assert_almost_eq(Loco.play_scale(3.5, 3.5, 0.5, 1.6), 1.0)
	assert_almost_eq(Loco.play_scale(1.0, 3.5, 0.5, 1.6), 0.5)
	assert_almost_eq(Loco.play_scale(9.0, 3.5, 0.5, 1.6), 1.6)
	assert_almost_eq(Loco.play_scale(2.8, 3.5, 0.5, 1.6), 0.8)


func test_play_scale_with_zero_ref_speed_does_not_fail() -> void:
	assert_almost_eq(Loco.play_scale(2.0, 0.0, 0.5, 1.6), 1.0)


func test_ref_speeds_match_default_speeds() -> void:
	var player: Player = preload("res://scenes/player/player.gd").new()
	assert_almost_eq(Loco.ref_speed_player("sneak"), player.tune_sneak_speed)
	assert_almost_eq(Loco.ref_speed_player("walk"), player.tune_walk_speed)
	assert_almost_eq(Loco.ref_speed_player("run"), player.tune_sprint_speed)
	player.free()
	var zombie := preload("res://scenes/zombie/zombie.gd").new()
	assert_almost_eq(Loco.ref_speed_zombie("shamble"), zombie.tune_investigate_speed)
	assert_almost_eq(Loco.ref_speed_zombie("run"), zombie.tune_burst_speed)
	zombie.free()
