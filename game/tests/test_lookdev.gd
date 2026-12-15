extends "res://tests/test_case.gd"
## Look-dev rig: čistá logika slunce, barev a hranic DOF.


func test_sun_points_downward_and_has_requested_elevation() -> void:
	var d := LookdevRig.sun_direction(20.0, 0.0)
	assert_true(d.y < 0.0)
	assert_almost_eq(asin(-d.y), deg_to_rad(20.0), 0.001)
	assert_almost_eq(d.length(), 1.0, 0.001)


func test_sun_azimuth_zero_shines_toward_plus_z() -> void:
	# Slunce je na azimutu 0° na straně -Z, takže svítí do +Z.
	assert_true(LookdevRig.sun_direction(30.0, 0.0).z > 0.0)


func test_warmth_is_clamped_and_interpolated() -> void:
	assert_eq(LookdevRig.sun_color(-1.0), LookdevRig.NEUTRAL_SUN)
	assert_eq(LookdevRig.sun_color(2.0), LookdevRig.WARM_SUN)
	assert_true(LookdevRig.sun_color(1.0).b < LookdevRig.sun_color(0.0).b)


func test_ambient_stays_cooler_than_warm_sun() -> void:
	assert_true(LookdevRig.ambient_color(0.25).b > LookdevRig.sun_color(0.75).b)


func test_dof_bounds_never_negative() -> void:
	var b := LookdevRig.dof_bounds(4.0, 6.0)
	assert_eq(b.x, 0.0)
	assert_eq(b.y, 10.0)
	assert_eq(LookdevRig.dof_bounds(18.0, 6.0), Vector2(12.0, 24.0))
