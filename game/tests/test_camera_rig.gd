extends "res://tests/test_case.gd"

const CameraRigScript := preload("res://scenes/main/camera_rig.gd")


func test_r_turns_camera_90_degrees_clockwise_and_q_counter_clockwise() -> void:
	assert_almost_eq(CameraRigScript.next_yaw(45.0, 1), 135.0)
	assert_almost_eq(CameraRigScript.next_yaw(135.0, -1), 45.0)


func test_next_yaw_wraps_into_0_to_360() -> void:
	assert_almost_eq(CameraRigScript.next_yaw(315.0, 1), 45.0)
	assert_almost_eq(CameraRigScript.next_yaw(45.0, -1), 315.0)
