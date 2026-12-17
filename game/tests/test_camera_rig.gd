extends "res://tests/test_case.gd"

const CameraRigScript := preload("res://scenes/main/camera_rig.gd")


func test_r_turns_camera_90_degrees_clockwise_and_q_counter_clockwise() -> void:
	assert_almost_eq(CameraRigScript.next_yaw(45.0, 1), 135.0)
	assert_almost_eq(CameraRigScript.next_yaw(135.0, -1), 45.0)


func test_next_yaw_wraps_into_0_to_360() -> void:
	assert_almost_eq(CameraRigScript.next_yaw(315.0, 1), 45.0)
	assert_almost_eq(CameraRigScript.next_yaw(45.0, -1), 315.0)


## Pravidlo 75: vzdálenost kamery je laditelná `tune_camera_distance`, výchozí 14 m.
func test_camera_distance_is_tunable_with_default_fourteen() -> void:
	var rig: Node = (load("res://scenes/main/camera_rig.gd") as GDScript).new()
	assert_true("tune_camera_distance" in rig, "laditelná vzdálenost")
	if "tune_camera_distance" in rig:
		assert_almost_eq(float(rig.get("tune_camera_distance")), 14.0, 0.0001)
	rig.free()
