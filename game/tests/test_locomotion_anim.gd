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


func test_head_turn_rotates_head_around_vertical_axis_in_parent_space() -> void:
	var Head := preload("res://scripts/anim/head_turn_modifier.gd")
	var q: Quaternion = Head.head_pose_rotation(Basis.IDENTITY, Basis.IDENTITY, Vector3.UP, 0.5)
	assert_true(q.is_equal_approx(Quaternion(Vector3.UP, 0.5)), "bez rodiče prosté otočení: %s" % q)
	# Hrudník předkloněný o 30° (zombie se hrbí): hlava se má otočit kolem svislé osy, ne kolem osy krku.
	var chest := Basis(Vector3.RIGHT, deg_to_rad(-30.0))
	var head_global := chest * Basis(Vector3.RIGHT, deg_to_rad(-10.0))
	var local: Quaternion = Head.head_pose_rotation(chest, head_global, Vector3.UP, 0.8)
	var result := chest * Basis(local)
	var expected := Basis(Vector3.UP, 0.8) * head_global
	for axis in 3:
		assert_vec_almost_eq(result[axis], expected[axis], 0.0001, "osa %d" % axis)
	var none: Quaternion = Head.head_pose_rotation(chest, head_global, Vector3.UP, 0.0)
	assert_true((chest * Basis(none)).is_equal_approx(head_global), "nulové natočení nic nemění")


## Procházení 0.0.3b, pravidlo 10: tempo úseku 0,7-1,3 m/s musí být vidět i na klipu shamble,
## takže nejpomalejší a nejrychlejší úsek nesmí spadnout do stejného spodního ořezu.
func test_zombie_wander_pace_range_shows_in_shamble_tempo() -> void:
	var visual := ZombieVisual.new()
	var slow := Loco.play_scale(0.7, Loco.REF_ZOMBIE_SHAMBLE, visual.tune_anim_min_scale, visual.tune_anim_max_scale)
	var fast := Loco.play_scale(1.3, Loco.REF_ZOMBIE_SHAMBLE, visual.tune_anim_min_scale, visual.tune_anim_max_scale)
	assert_true(fast - slow >= 0.2, "rozdíl tempa klipu %.2f-%.2f" % [slow, fast])
	visual.free()


func test_zombie_visual_without_model_has_no_head_and_ignores_head_yaw() -> void:
	var visual := ZombieVisual.new()
	visual.model_path = "res://assets/models/neexistuje.glb"
	assert_true(not visual.has_head(), "bez modelu není kost hlavy")
	visual.set_head_yaw(0.5)  # nesmí spadnout
	visual.free()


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


## Tělo a útěk: běh používá klip běhu (vlastní klip zatím není, greybox).
func test_run_mode_uses_run_clip() -> void:
	assert_eq(Loco.clip_for_player(4.5, Stamina.Mode.RUN, 0.2), "run")


## Pravidlo 58: unavený běh hraje klip běhu.
func test_player_tired_run_uses_run_clip() -> void:
	assert_eq(Loco.clip_for_player(4.0, Stamina.Mode.TIRED_RUN, 0.2), "run")


## Pravidlo 63: chůze pozpátku přehraje klip pozpátku (záporné tempo se stejnou velikostí).
func test_play_scale_backwards_is_negative() -> void:
	assert_almost_eq(Loco.directed_scale(0.8, true), -0.8)
	assert_almost_eq(Loco.directed_scale(0.8, false), 0.8)


## Pravidlo 64: náklon ve směru zrychlení v rámci těla (rozjezd dopředu, brzda dozadu, zatáčka do strany),
## nejvýš `max`, plné zrychlení `ref` dá plný náklon. x = předklon (záporný = dopředu, jako `rotation.x`),
## y = úklon (záporný = doprava, jako `rotation.z`).
func test_body_lean_target_follows_acceleration_in_body_frame() -> void:
	var Lean := preload("res://scripts/anim/body_lean.gd")
	var max_rad := deg_to_rad(8.0)
	# Hledí do −Z (yaw 0), zrychluje dopředu plným zrychlením.
	assert_vec_almost_eq(_v3(Lean.target(Vector3(0.0, 0.0, -65.0), 0.0, 65.0, max_rad)), Vector3(-max_rad, 0.0, 0.0))
	# Brzda: dozadu, poloviční zrychlení = poloviční náklon.
	assert_vec_almost_eq(_v3(Lean.target(Vector3(0.0, 0.0, 32.5), 0.0, 65.0, max_rad)), Vector3(max_rad * 0.5, 0.0, 0.0))
	# Zatáčka doprava (+X) = úklon doprava (záporný z).
	assert_vec_almost_eq(_v3(Lean.target(Vector3(65.0, 0.0, 0.0), 0.0, 65.0, max_rad)), Vector3(0.0, -max_rad, 0.0))
	# Hledí na východ (yaw −π/2): zrychlení na východ je pro tělo dopředu.
	assert_vec_almost_eq(_v3(Lean.target(Vector3(65.0, 0.0, 0.0), -PI * 0.5, 65.0, max_rad)), Vector3(-max_rad, 0.0, 0.0),
		0.0001, "v rámci těla")
	# Víc než plné zrychlení (náraz, skok rychlosti) nepřekročí max ani šikmo.
	var big: Vector2 = Lean.target(Vector3(500.0, 0.0, -500.0), 0.0, 65.0, max_rad)
	assert_almost_eq(big.length(), max_rad, 0.0001, "strop")
	# Svislá složka (gravitace) náklon nedělá.
	assert_vec_almost_eq(_v3(Lean.target(Vector3(0.0, -9.8, 0.0), 0.0, 65.0, max_rad)), Vector3.ZERO)


## Pravidlo 64: vyhlazení rychlostí `speed` (1/s), jeden snímek špičky skoro nic neudělá.
func test_body_lean_step_smooths_towards_target() -> void:
	var Lean := preload("res://scripts/anim/body_lean.gd")
	var target := Vector2(-0.14, 0.0)
	var one: Vector2 = Lean.step(Vector2.ZERO, target, 10.0, 1.0 / 60.0)
	assert_true(one.length() < target.length() * 0.2, "jeden snímek: %s" % one)
	var lean := Vector2.ZERO
	for i in 60:
		lean = Lean.step(lean, target, 10.0, 1.0 / 60.0)
	assert_vec_almost_eq(_v3(lean), _v3(target), 0.001, "za 1 s skoro u cíle")
	assert_vec_almost_eq(_v3(Lean.step(lean, Vector2.ZERO, 10.0, 0.0)), _v3(lean), 0.0001, "nulový krok nic nemění")


func _v3(v: Vector2) -> Vector3:
	return Vector3(v.x, v.y, 0.0)


## Pravidlo 73: pod skutečnou rychlostí `run_clip_min` hraje chůze i v běhu, sprintu a unaveném běhu.
func test_run_modes_play_walk_below_run_clip_min() -> void:
	assert_eq(Loco.clip_for_player(2.0, Stamina.Mode.SPRINT, 0.2, 3.0), "walk")
	assert_eq(Loco.clip_for_player(2.9, Stamina.Mode.RUN, 0.2, 3.0), "walk")
	assert_eq(Loco.clip_for_player(2.9, Stamina.Mode.TIRED_RUN, 0.2, 3.0), "walk")
	assert_eq(Loco.clip_for_player(3.0, Stamina.Mode.RUN, 0.2, 3.0), "run")
	assert_eq(Loco.clip_for_player(1.0, Stamina.Mode.SNEAK, 0.2, 3.0), "sneak")
