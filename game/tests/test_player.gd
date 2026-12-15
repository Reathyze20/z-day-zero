extends "res://tests/test_case.gd"

const PlayerScript := preload("res://scenes/player/player.gd")


func test_no_input_means_no_movement() -> void:
	assert_vec_almost_eq(PlayerScript.camera_relative(Vector2.ZERO, 0.7), Vector3.ZERO)


func test_forward_without_rotation_is_minus_z() -> void:
	assert_vec_almost_eq(PlayerScript.camera_relative(Vector2(0, -1), 0.0), Vector3(0, 0, -1))


func test_forward_follows_camera_yaw() -> void:
	# Kamera natočená o 90° doleva → „dopředu“ na obrazovce je -X ve světě.
	var dir := PlayerScript.camera_relative(Vector2(0, -1), deg_to_rad(90.0))
	assert_vec_almost_eq(dir, Vector3(-1, 0, 0), 0.001)


func test_diagonal_is_not_faster() -> void:
	var dir := PlayerScript.camera_relative(Vector2(1, -1), 0.0)
	assert_true(dir.length() <= 1.0001, "délka %s" % dir.length())
