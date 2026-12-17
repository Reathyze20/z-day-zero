extends "res://tests/test_case.gd"

const PlayerScript := preload("res://scenes/player/player.gd")
const StaminaScript := preload("res://scripts/player/stamina.gd")
const SprintInputScript := preload("res://scripts/player/sprint_input.gd")


func test_no_input_means_no_movement() -> void:
	assert_vec_almost_eq(PlayerScript.camera_relative(Vector2.ZERO, 0.7), Vector3.ZERO)


func test_forward_without_rotation_is_minus_z() -> void:
	assert_vec_almost_eq(PlayerScript.camera_relative(Vector2(0, -1), 0.0), Vector3(0, 0, -1))


func test_forward_follows_camera_yaw() -> void:
	# Kamera natočená o 90° doleva → „dopředu“ na obrazovce je -X ve světě.
	var dir := PlayerScript.camera_relative(Vector2(0, -1), deg_to_rad(90.0))
	assert_vec_almost_eq(dir, Vector3(-1, 0, 0), 0.001)


func test_move_hold_starts_on_rotation_with_same_keys() -> void:
	assert_true(PlayerScript.next_move_hold(1, 1, false, true))


func test_move_hold_persists_after_rotation_ends() -> void:
	assert_true(PlayerScript.next_move_hold(1, 1, true, false))


func test_move_hold_not_without_rotation() -> void:
	assert_true(not PlayerScript.next_move_hold(1, 1, false, false))


func test_move_hold_ends_when_keys_change_or_release() -> void:
	assert_true(not PlayerScript.next_move_hold(3, 1, true, true))
	assert_true(not PlayerScript.next_move_hold(0, 1, true, true))


func test_diagonal_is_not_faster() -> void:
	var dir := PlayerScript.camera_relative(Vector2(1, -1), 0.0)
	assert_true(dir.length() <= 1.0001, "délka %s" % dir.length())


func test_ground_point_hits_floor_under_ray() -> void:
	# Paprsek z výšky 10 šikmo dolů zasáhne rovinu y = 0 v bodě (5, 0, 0).
	var hit: Variant = PlayerScript.ground_point(Vector3(0, 10, 0), Vector3(1, -2, 0).normalized(), 0.0)
	assert_true(hit != null, "paprsek má trefit zem")
	assert_vec_almost_eq(hit, Vector3(5, 0, 0), 0.001)


func test_ground_point_respects_height() -> void:
	var hit: Variant = PlayerScript.ground_point(Vector3(0, 10, 0), Vector3(0, -1, 0), 1.5)
	assert_vec_almost_eq(hit, Vector3(0, 1.5, 0), 0.001)


func test_ground_point_misses_when_ray_points_up_or_flat() -> void:
	assert_true(PlayerScript.ground_point(Vector3(0, 10, 0), Vector3(0, 1, 0), 0.0) == null, "nahoru netrefí")
	assert_true(PlayerScript.ground_point(Vector3(0, 10, 0), Vector3(1, 0, 0), 0.0) == null, "vodorovně netrefí")


func test_yaw_towards_matches_model_facing_convention() -> void:
	# Model hledí při yaw 0 do -Z; cíl vpravo (+X) = -90°, cíl vzadu (+Z) = 180°, cíl vlevo (-X) = +90°.
	assert_almost_eq(PlayerScript.yaw_towards(Vector3.ZERO, Vector3(0, 0, -4)), 0.0, 0.001)
	assert_almost_eq(PlayerScript.yaw_towards(Vector3.ZERO, Vector3(4, 0, 0)), deg_to_rad(-90.0), 0.001)
	assert_almost_eq(absf(PlayerScript.yaw_towards(Vector3.ZERO, Vector3(0, 0, 4))), PI, 0.001)
	assert_almost_eq(PlayerScript.yaw_towards(Vector3.ZERO, Vector3(-4, 0, 0)), deg_to_rad(90.0), 0.001)


func test_yaw_towards_ignores_height_difference() -> void:
	assert_almost_eq(PlayerScript.yaw_towards(Vector3(0, 1, 0), Vector3(0, 9, -3)), 0.0, 0.001)


func test_grab_step_counts_down_and_stops_at_zero() -> void:
	assert_almost_eq(PlayerScript.grab_step(2.0, 0.5), 1.5)
	assert_almost_eq(PlayerScript.grab_step(0.3, 0.5), 0.0)
	assert_almost_eq(PlayerScript.grab_step(0.0, 0.5), 0.0)


## Obrana (0.0.3d): při sebrání jde hráč nejvýš plížením, při úderu × `tune_swing_move_slow`.
func test_melee_speed_limits() -> void:
	assert_almost_eq(PlayerScript.melee_speed(6.5, 1.6, false, false, 0.5), 6.5, 0.0001, "bez boje beze změny")
	assert_almost_eq(PlayerScript.melee_speed(6.5, 1.6, true, false, 0.5), 1.6, 0.0001, "sebrání = plížení")
	assert_almost_eq(PlayerScript.melee_speed(1.0, 1.6, true, false, 0.5), 1.0, 0.0001, "pomalejší zůstane")
	assert_almost_eq(PlayerScript.melee_speed(3.5, 1.6, false, true, 0.5), 1.75, 0.0001, "úder zpomalí")
	# Kolo 2B (pravidlo 46): míření zpomalí na × `tune_aim_move_slow`.
	assert_almost_eq(PlayerScript.melee_speed(3.5, 1.6, false, false, 0.5, true, 0.85), 2.975, 0.0001, "míření")


## BUG-16 kolo 2 (0.0.3d): hráč, který drží plížení a stojí, se pro blízký smysl zombie
## počítá jako plížící. Stání bez plížení, chůze a sprint ne. Hluk stání zůstává 0.
func test_standing_with_sneak_held_counts_as_sneaking() -> void:
	var Stamina := preload("res://scripts/player/stamina.gd")
	assert_true(PlayerScript.sneak_stance(Stamina.Mode.SNEAK, true), "plíží se")
	assert_true(PlayerScript.sneak_stance(Stamina.Mode.IDLE, true), "stojí a drží plížení")
	assert_true(not PlayerScript.sneak_stance(Stamina.Mode.IDLE, false), "jen stojí")
	assert_true(not PlayerScript.sneak_stance(Stamina.Mode.WALK, false), "chůze")
	assert_true(not PlayerScript.sneak_stance(Stamina.Mode.SPRINT, true), "sprint s Ctrl")


## Pravidla 58 a 61: unavený běh 4,0 m/s (mezi chůzí a zombie v CHASE), nové výchozí hodnoty výdrže.
func test_tired_run_speed_and_new_stamina_defaults() -> void:
	var player := PlayerScript.new()
	assert_almost_eq(player.speed_for(StaminaScript.Mode.TIRED_RUN), 4.0)
	assert_true(player.speed_for(StaminaScript.Mode.TIRED_RUN) > player.speed_for(StaminaScript.Mode.WALK))
	assert_true(player.speed_for(StaminaScript.Mode.TIRED_RUN) < player.speed_for(StaminaScript.Mode.RUN))
	assert_almost_eq(player.tune_sprint_drain, 15.0)
	assert_almost_eq(player.tune_unlock_at, 15.0)
	assert_almost_eq(player.tune_regen_delay, 0.5)
	# Pravidla 63 a 64: výchozí hodnoty ze specifikace.
	assert_almost_eq(player.tune_backpedal_factor, 0.75)
	assert_almost_eq(player.tune_lean_max, 8.0)
	assert_almost_eq(player.tune_lean_speed, 10.0)
	player.free()


## Pravidlo 62: v běhu, unaveném běhu a sprintu se postava natáčí po směru pohybu, ke kurzoru jen
## při úderu, nápřahu a kopu; v chůzi, plížení a ve stoje vždy ke kurzoru. Přepínač vrací staré chování.
func test_facing_follows_movement_when_running_and_cursor_otherwise() -> void:
	var M := StaminaScript.Mode
	var east := Vector3(1.0, 0.0, 0.0)  # yaw −π/2
	var move_yaw := -PI * 0.5
	var cursor := 0.3
	for mode in [M.RUN, M.TIRED_RUN, M.SPRINT]:
		assert_almost_eq(float(PlayerScript.facing_target(mode, true, false, cursor, east)), move_yaw, 0.0001,
			"běh po směru pohybu (%d)" % mode)
		assert_almost_eq(float(PlayerScript.facing_target(mode, true, true, cursor, east)), cursor, 0.0001,
			"úder ke kurzoru i v běhu (%d)" % mode)
		assert_almost_eq(float(PlayerScript.facing_target(mode, false, false, cursor, east)), cursor, 0.0001,
			"přepínač vypnutý: ke kurzoru (%d)" % mode)
	for mode in [M.WALK, M.SNEAK, M.IDLE]:
		assert_almost_eq(float(PlayerScript.facing_target(mode, true, false, cursor, east)), cursor, 0.0001,
			"chůze, plížení a stání ke kurzoru (%d)" % mode)
	# Bez kurzoru (headless, bot): po směru pohybu, ve stoje zůstává.
	assert_almost_eq(float(PlayerScript.facing_target(M.WALK, true, false, null, east)), move_yaw, 0.0001)
	assert_eq(PlayerScript.facing_target(M.IDLE, true, false, null, Vector3.ZERO), null)
	# Běh bez pohybového vstupu (dobíhá): ke kurzoru.
	assert_almost_eq(float(PlayerScript.facing_target(M.RUN, true, false, cursor, Vector3.ZERO)), cursor, 0.0001)


## Pravidlo 63: chůze a plížení pozpátku (pohyb víc než 110° od natočení) × `backpedal`; do strany,
## dopředu a v běhu beze změny.
func test_backpedal_slows_walk_and_sneak_only_beyond_110_degrees() -> void:
	var M := StaminaScript.Mode
	var facing := 0.0  # hledí do −Z
	var back := Vector3(0.0, 0.0, 1.0)
	var side := Vector3(1.0, 0.0, 0.0)
	var back_120 := Vector3(sin(deg_to_rad(120.0)), 0.0, -cos(deg_to_rad(120.0)))
	var back_100 := Vector3(sin(deg_to_rad(100.0)), 0.0, -cos(deg_to_rad(100.0)))
	assert_almost_eq(PlayerScript.backpedal_factor(M.WALK, back, facing, 0.75), 0.75)
	assert_almost_eq(PlayerScript.backpedal_factor(M.SNEAK, back, facing, 0.75), 0.75)
	assert_almost_eq(PlayerScript.backpedal_factor(M.WALK, back_120, facing, 0.75), 0.75, 0.0001, "120° je pozpátku")
	assert_almost_eq(PlayerScript.backpedal_factor(M.WALK, back_100, facing, 0.75), 1.0, 0.0001, "100° je do strany")
	assert_almost_eq(PlayerScript.backpedal_factor(M.WALK, side, facing, 0.75), 1.0, 0.0001, "do strany")
	assert_almost_eq(PlayerScript.backpedal_factor(M.WALK, Vector3(0.0, 0.0, -1.0), facing, 0.75), 1.0)
	assert_almost_eq(PlayerScript.backpedal_factor(M.RUN, back, facing, 0.75), 1.0, 0.0001, "běh beze změny")
	assert_almost_eq(PlayerScript.backpedal_factor(M.WALK, Vector3.ZERO, facing, 0.75), 1.0, 0.0001, "stání")
	# Úhel přes ±π: hledí na yaw 3 (skoro +Z), jde do −Z = pozpátku.
	assert_almost_eq(PlayerScript.backpedal_factor(M.WALK, Vector3(0.0, 0.0, -1.0), 3.0, 0.75), 0.75)


var _noise_count: int = 0


func _count_noise(_pos: Vector3, _radius: float, _source: Node) -> void:
	_noise_count += 1


## Pravidlo 60: vyčerpaný hráč oddychuje (zástupný zvuk), odpočatý ne. Je to jen zvuk pro hráče,
## ne hluk pro zombie (`Events.noise_emitted` se nevysílá).
func test_breath_only_when_exhausted_and_is_not_noise() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var events: Node = tree.root.get_node_or_null("Events")
	assert_true(events != null, "autoload Events")
	if events == null:
		return
	# Mimo strom jen připraví zvuk a nehraje (jako hlas zombie).
	var breath: AudioStreamPlayer3D = load("res://scenes/player/player_breath.gd").new()
	_noise_count = 0
	events.connect("noise_emitted", _count_noise)
	assert_true(not breath.call("update", false), "odpočatý neoddychuje")
	assert_true(breath.call("update", true), "vyčerpaný oddychuje")
	assert_true(breath.stream != null, "má zvuk")
	events.disconnect("noise_emitted", _count_noise)
	assert_eq(_noise_count, 0, "žádný noise_emitted")
	breath.free()


## Pravidlo 69: unavený běh shrbí postavu dopředu o `tune_tired_hunch` (záporný předklon = dopředu),
## čárka před postavou jen se zapnutým přepínačem běhu ve variantě A.
func test_tired_run_hunches_forward_and_run_mark_follows_toggle() -> void:
	assert_almost_eq(PlayerScript.hunch(StaminaScript.Mode.TIRED_RUN, 10.0), -deg_to_rad(10.0), 0.0001)
	assert_almost_eq(PlayerScript.hunch(StaminaScript.Mode.RUN, 10.0), 0.0, 0.0001)
	var on := SprintInputScript.initial()
	on["toggle"] = true
	assert_true(PlayerScript.run_mark_visible(0, on), "A + zapnutý přepínač")
	assert_true(not PlayerScript.run_mark_visible(0, SprintInputScript.initial()), "vypnutý přepínač")
	assert_true(not PlayerScript.run_mark_visible(1, on), "varianta B přepínač nemá")
