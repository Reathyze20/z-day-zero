extends "res://tests/test_case.gd"

const Loco := preload("res://scripts/anim/locomotion_anim.gd")
const Stamina := preload("res://scripts/player/stamina.gd")
const Types := preload("res://scripts/zombie/zombie_types.gd")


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
	assert_almost_eq(Loco.ref_speed_zombie("run"), float(Types.profile(Types.DEFAULT)["burst_speed"]))
	zombie.free()


## Tripo klipy (retarget, větev exp/retarget-mixamo): rychlost klipu je jen v metadatech glb
## (`zdz_speed_<klip>` v extras), bere se jen u klipů `*_tripo`, které model opravdu má.
func test_tripo_speeds_come_from_model_extras() -> void:
	var extras := {"zdz_speed_shamble": 2.2, "zdz_speed_walk_tripo": 0.8495, "zdz_speed_run_tripo": 1.6024,
			"zdz_len_walk_tripo": 1.32, "zdz_speed_sprint_tripo": 5.0}
	var speeds: Dictionary = Loco.tripo_speeds(extras, PackedStringArray(["idle", "shamble", "walk_tripo", "run_tripo"]))
	assert_eq(speeds.size(), 2, "jen klipy *_tripo, které model má: %s" % speeds)
	assert_almost_eq(speeds.get("walk_tripo", 0.0), 0.8495)
	assert_almost_eq(speeds.get("run_tripo", 0.0), 1.6024)
	assert_eq(Loco.tripo_speeds({}, PackedStringArray(["walk_tripo"])).size(), 0, "bez rychlosti klip nejde použít")


## Zdroj Tripo: chůze `walk_tripo`, klus `run_tripo` do stropu, nad ním procedurální `run`
## (Tripo nemá sprint). Prahy: idle 0,2, procedurální běh 3,0, Tripo klus 1,5, strop Tripa 2,5.
func test_zombie_clip_with_tripo_source() -> void:
	var speeds := {"walk_tripo": 0.85, "run_tripo": 1.6}
	var tripo := Loco.SOURCE_TRIPO
	assert_eq(Loco.clip_for_zombie_source(0.1, tripo, speeds, 0.2, 3.0, 1.5, 2.5), "idle")
	assert_eq(Loco.clip_for_zombie_source(1.0, tripo, speeds, 0.2, 3.0, 1.5, 2.5), "walk_tripo")
	assert_eq(Loco.clip_for_zombie_source(1.5, tripo, speeds, 0.2, 3.0, 1.5, 2.5), "run_tripo")
	assert_eq(Loco.clip_for_zombie_source(2.2, tripo, speeds, 0.2, 3.0, 1.5, 2.5), "run_tripo")
	assert_eq(Loco.clip_for_zombie_source(2.5, tripo, speeds, 0.2, 3.0, 1.5, 2.5), "shamble")
	assert_eq(Loco.clip_for_zombie_source(4.5, tripo, speeds, 0.2, 3.0, 1.5, 2.5), "run")


## Procedurální zdroj a model bez Tripo klipů (zombie_zakladni) dávají totéž co dřív, bez chyby.
func test_zombie_clip_falls_back_to_procedural() -> void:
	var speeds := {"walk_tripo": 0.85, "run_tripo": 1.6}
	for speed: float in [0.1, 1.0, 2.2, 2.8, 4.5, 6.0]:
		var expected := Loco.clip_for_zombie(speed, 0.2, 3.0)
		assert_eq(Loco.clip_for_zombie_source(speed, Loco.SOURCE_PROCEDURAL, speeds, 0.2, 3.0, 1.5, 2.5), expected)
		assert_eq(Loco.clip_for_zombie_source(speed, Loco.SOURCE_TRIPO, {}, 0.2, 3.0, 1.5, 2.5), expected)
	# Chybí jen klus: chůze z Tripa, nad prahem klusu procedurální.
	var walk_only := {"walk_tripo": 0.85}
	assert_eq(Loco.clip_for_zombie_source(1.0, Loco.SOURCE_TRIPO, walk_only, 0.2, 3.0, 1.5, 2.5), "walk_tripo")
	assert_eq(Loco.clip_for_zombie_source(2.0, Loco.SOURCE_TRIPO, walk_only, 0.2, 3.0, 1.5, 2.5), "shamble")


## Tempo Tripo klipu = skutečná rychlost / rychlost klipu z metadat (nohy neklouzou),
## procedurální klipy dál podle konstant REF_ZOMBIE_*.
func test_zombie_ref_speed_uses_tripo_speed_from_metadata() -> void:
	var speeds := {"walk_tripo": 0.85, "run_tripo": 1.6}
	assert_almost_eq(Loco.ref_speed_zombie_clip("walk_tripo", speeds), 0.85)
	assert_almost_eq(Loco.ref_speed_zombie_clip("run_tripo", speeds), 1.6)
	assert_almost_eq(Loco.ref_speed_zombie_clip("shamble", speeds), Loco.REF_ZOMBIE_SHAMBLE)
	assert_almost_eq(Loco.ref_speed_zombie_clip("run", speeds), Loco.REF_ZOMBIE_RUN)
	assert_almost_eq(Loco.ref_speed_zombie_clip("idle", speeds), 0.0)
	var walk := Loco.play_scale(1.0, Loco.ref_speed_zombie_clip("walk_tripo", speeds), 0.3, 1.6)
	assert_almost_eq(walk, 1.0 / 0.85, 0.001)
	var trot := Loco.play_scale(2.2, Loco.ref_speed_zombie_clip("run_tripo", speeds), 0.3, 1.6)
	assert_almost_eq(trot, 2.2 / 1.6, 0.001)


## Tripo klipy mají vlastní strop tempa (`tune_tripo_max_scale`): `run_tripo` (1,6 m/s) pokrývá
## honičku stavbaře 3,0 m/s tempem ~1,9 bez klouzání; procedurální klipy drží `tune_anim_max_scale`.
func test_tripo_clip_has_own_max_scale() -> void:
	var speeds := {"walk_tripo": 0.8495, "run_tripo": 1.6024}
	assert_almost_eq(Loco.max_scale_for_zombie_clip("run_tripo", speeds, 1.6, 2.2), 2.2)
	assert_almost_eq(Loco.max_scale_for_zombie_clip("walk_tripo", speeds, 1.6, 2.2), 2.2)
	assert_almost_eq(Loco.max_scale_for_zombie_clip("run", speeds, 1.6, 2.2), 1.6)
	assert_almost_eq(Loco.max_scale_for_zombie_clip("run_tripo", {}, 1.6, 2.2), 1.6, 0.0001,
		"model bez Tripo klipu: běžný strop")
