extends "res://tests/test_case.gd"

const Capture := preload("res://scripts/debug/capture.gd")

const DT := {"year": 2026, "month": 12, "day": 6, "hour": 9, "minute": 5, "second": 3}


func test_stamp_is_zero_padded() -> void:
	assert_eq(Capture.stamp(DT), "20261206_090503")


func test_screenshot_name_has_version_scene_and_stamp() -> void:
	assert_eq(Capture.screenshot_name("0.0.3", "zombie arena/1", DT), "v0.0.3_zombie_arena_1_20261206_090503.png")


func test_safe_part_never_empty() -> void:
	assert_eq(Capture.safe_part(""), "scene")
	assert_eq(Capture.safe_part("../x"), "___x")


func test_frame_names_sort_in_order() -> void:
	assert_true(Capture.frame_name(9) < Capture.frame_name(10))


func test_max_frames_is_fps_times_seconds() -> void:
	assert_eq(Capture.max_frames(), 80)


func test_record_size_scales_down_keeps_ratio_never_up() -> void:
	assert_eq(Capture.record_size(Vector2i(1600, 900)), Vector2i(800, 450))
	assert_eq(Capture.record_size(Vector2i(640, 360)), Vector2i(640, 360))
