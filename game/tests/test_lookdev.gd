extends "res://tests/test_case.gd"
## Look-dev rig: čistá logika slunce, barev a hranic DOF.
## Look-dev úroveň: logika shaderu „miniatura“ (zrcadlí miniature.gdshader).

const Level := preload("res://scenes/lookdev/lookdev_level.gd")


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


func test_shot_args_parse_path_preset_frames_and_overrides() -> void:
	var a := LookdevRig.parse_shot_args(PackedStringArray([
		"--lookdev-shot=C:/x/shot.png", "--lookdev-preset=lookdev_b.json", "--lookdev-frames=90",
		"--lookdev-cam=near", "--lookdev-set=tune_sun_energy=2.5", "--lookdev-fps=5", "--jiny=1"]))
	assert_eq(a["shot"], "C:/x/shot.png")
	assert_eq(a["preset"], "lookdev_b.json")
	assert_eq(a["frames"], 90)
	assert_eq(a["cam"], "near")
	assert_almost_eq(a["fps"], 5.0, 0.001)
	assert_almost_eq((a["set"] as Dictionary)["tune_sun_energy"], 2.5, 0.001)


func test_shot_args_defaults_when_missing() -> void:
	var a := LookdevRig.parse_shot_args(PackedStringArray())
	assert_eq(a["shot"], "")
	assert_eq(a["frames"], LookdevRig.SHOT_DEFAULT_FRAMES)
	assert_eq((a["set"] as Dictionary).size(), 0)
	assert_eq(a["fps"], 0.0)


func test_grade_with_neutral_params_is_identity() -> void:
	for c: Color in [Color(0.0, 0.0, 0.0), Color(0.2, 0.5, 0.8), Color(1.0, 1.0, 1.0)]:
		var g := LookdevRig.grade_color(c, 0.0, 0.0, 0.0)
		assert_vec_almost_eq(Vector3(g.r, g.g, g.b), Vector3(c.r, c.g, c.b), 0.0001)


func test_grade_cools_shadows_and_warms_highlights() -> void:
	var dark := LookdevRig.grade_color(Color(0.1, 0.1, 0.1), 0.0, 1.0, 1.0)
	var bright := LookdevRig.grade_color(Color(0.9, 0.9, 0.9), 0.0, 1.0, 1.0)
	assert_true(dark.b > dark.r, "stín má být chladnější")
	assert_true(bright.r > bright.b, "světlo má být teplejší")
	# Posun odstínu nemění jas tmavého tónu výrazně.
	assert_almost_eq(dark.get_luminance(), Color(0.1, 0.1, 0.1).get_luminance(), 0.03)


func test_grade_lift_raises_black() -> void:
	var g := LookdevRig.grade_color(Color(0.0, 0.0, 0.0), 0.05, 0.0, 0.0)
	assert_almost_eq(g.r, 0.05, 0.0001)
	assert_almost_eq(LookdevRig.grade_color(Color(1.0, 1.0, 1.0), 0.05, 0.0, 0.0).r, 1.0, 0.0001)


func test_lut_layers_map_corners_through_grade() -> void:
	var layers := LookdevRig.lut_images(4, 0.05, 0.3, 0.3)
	assert_eq(layers.size(), 4)
	assert_eq(layers[0].get_width(), 4)
	# Vrstva = modrý kanál, x = červený, y = zelený; rohy odpovídají grade_color(0) a grade_color(1).
	var black := LookdevRig.grade_color(Color(0, 0, 0), 0.05, 0.3, 0.3)
	var white := LookdevRig.grade_color(Color(1, 1, 1), 0.05, 0.3, 0.3)
	assert_almost_eq(layers[0].get_pixel(0, 0).b, black.b, 0.01)
	assert_almost_eq(layers[3].get_pixel(3, 3).r, white.r, 0.01)
	assert_almost_eq(layers[3].get_pixel(0, 0).b, LookdevRig.grade_color(Color(0, 0, 1), 0.05, 0.3, 0.3).b, 0.01)


func test_tilt_shift_band_is_sharp_and_edges_blur() -> void:
	# Pás kolem středu 0.5 s poloviční šířkou 0.1 je ostrý, horní okraj plně rozmazaný.
	assert_eq(LookdevRig.tilt_shift_amount(0.5, 0.5, 0.1, 0.3, 1.0), 0.0)
	assert_eq(LookdevRig.tilt_shift_amount(0.58, 0.5, 0.1, 0.3, 1.0), 0.0)
	assert_almost_eq(LookdevRig.tilt_shift_amount(0.0, 0.5, 0.1, 0.3, 1.0), 1.0, 0.0001)


func test_tilt_shift_bottom_is_weaker_and_ramp_is_monotonic() -> void:
	var top := LookdevRig.tilt_shift_amount(0.1, 0.5, 0.1, 0.3, 0.4)
	var bottom := LookdevRig.tilt_shift_amount(0.9, 0.5, 0.1, 0.3, 0.4)
	assert_almost_eq(bottom, top * 0.4, 0.0001)
	# Za pásem rozmazání nahoru plynule roste, nikde neskočí zpět.
	var prev := 0.0
	for i in range(6, -1, -1):
		var a := LookdevRig.tilt_shift_amount(i / 10.0, 0.5, 0.1, 0.3, 0.4)
		assert_true(a >= prev)
		prev = a


func test_triplanar_weights_sum_to_one_and_follow_normal() -> void:
	assert_vec_almost_eq(Level.triplanar_weights(Vector3.UP, 4.0), Vector3(0.0, 1.0, 0.0))
	var w := Level.triplanar_weights(Vector3(1.0, 1.0, 0.0).normalized(), 4.0)
	assert_almost_eq(w.x + w.y + w.z, 1.0, 0.0001)
	assert_almost_eq(w.x, w.y, 0.0001)


func test_ground_ao_darkens_wall_foot_but_not_the_ground() -> void:
	# Pata svislé stěny ztmavne o sílu AO, nad výškou AO nic; vodorovná plocha (zem, střecha) nikdy.
	assert_almost_eq(Level.ground_ao(0.0, 0.0, 1.0, 0.4), 0.6, 0.0001)
	assert_almost_eq(Level.ground_ao(1.5, 0.0, 1.0, 0.4), 1.0, 0.0001)
	assert_almost_eq(Level.ground_ao(0.0, 1.0, 1.0, 0.4), 1.0, 0.0001)
	assert_true(Level.ground_ao(0.3, 0.0, 1.0, 0.4) < Level.ground_ao(0.7, 0.0, 1.0, 0.4))


func test_instance_seed_is_stable_in_range_and_varies() -> void:
	assert_eq(Level.instance_seed(7), Level.instance_seed(7))
	var seen := {}
	for i in 20:
		var s := Level.instance_seed(i)
		assert_true(s >= -1.0 and s <= 1.0)
		seen[snappedf(s, 0.01)] = true
	# Sousední id nedávají stejné nebo skoro stejné odstíny.
	assert_true(seen.size() >= 15)
