extends "res://tests/test_case.gd"
## Hřiště (2026-12-16): náhodná místa zombie, dost daleko od hráče, od sebe a mimo překážky.

const Spawn := preload("res://scripts/level/playground_spawn.gd")
const ArenaScript := preload("res://scenes/level/zombie_arena.gd")
const InputActionsScript := preload("res://scripts/autoload/input_actions.gd")
const Floor := preload("res://scripts/level/floor_pattern.gd")

const PLAYER := Vector3(8.0, 0.1, 12.0)


func _pick(layout_seed: int, count: int = 3) -> Array[Vector3]:
	return Spawn.pick_spawn_points(layout_seed, count, PLAYER, 12.0, 4.0, ArenaScript.WALLS + ArenaScript.COVER,
		ArenaScript.HALF, 0.6)


func test_same_seed_gives_same_points() -> void:
	var a := _pick(42)
	var b := _pick(42)
	assert_eq(a.size(), 3)
	assert_eq(a, b)


func test_points_keep_distance_from_player_and_each_other() -> void:
	for layout_seed in range(1, 60):
		var pts := _pick(layout_seed)
		assert_eq(pts.size(), 3, "seed %d" % layout_seed)
		for i in pts.size():
			var p := pts[i]
			assert_true(Vector2(p.x - PLAYER.x, p.z - PLAYER.z).length() >= 12.0, "seed %d: blízko hráče %s" % [layout_seed, p])
			for j in range(i + 1, pts.size()):
				assert_true(Vector2(p.x - pts[j].x, p.z - pts[j].z).length() >= 4.0, "seed %d: blízko sebe" % layout_seed)


## Mimo zdi i greybox kryty hřiště (zídky, auta, plot).
func test_points_stay_in_arena_and_clear_of_walls_and_cover() -> void:
	for layout_seed in range(1, 60):
		for p in _pick(layout_seed):
			assert_true(absf(p.x) <= ArenaScript.HALF - 0.6 and absf(p.z) <= ArenaScript.HALF - 0.6, "v aréně %s" % p)
			for w: Array in ArenaScript.WALLS + ArenaScript.COVER:
				var inside: bool = absf(p.x - w[0]) < w[2] * 0.5 + 0.6 and absf(p.z - w[1]) < w[3] * 0.5 + 0.6
				assert_true(not inside, "seed %d: %s v překážce %s" % [layout_seed, p, w])


func test_different_seeds_give_different_points() -> void:
	assert_true(_pick(1) != _pick(2), "jiný seed, jiné rozestavení")


## Zombie stojí zády k hráči (odchylka do ±90°), ať ho v kuželu zraku hned nevidí.
func test_spawn_yaw_faces_away_from_player() -> void:
	var at := Vector3(-5.0, 0.0, -8.0)
	for t in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		var yaw := Spawn.spawn_yaw(at, PLAYER, t)
		var forward := Vector2(-sin(yaw), -cos(yaw))
		var to_player := Vector2(PLAYER.x - at.x, PLAYER.z - at.z).normalized()
		assert_true(forward.dot(to_player) <= 0.0001, "t %s: hráč za zády" % t)
	var away := Spawn.spawn_yaw(at, PLAYER, 0.0)
	assert_almost_eq(Vector2(-sin(away), -cos(away)).dot(Vector2(PLAYER.x - at.x, PLAYER.z - at.z).normalized()), -1.0, 0.001)


func test_is_spawn_ok_rejects_point_inside_cover() -> void:
	var c: Array = ArenaScript.COVER[0]
	var inside := Vector3(c[0], 0.0, c[1])
	var none: Array[Vector3] = []
	assert_true(not Spawn.is_spawn_ok(inside, none, Vector3(100, 0, 100), 12.0, 4.0, ArenaScript.COVER, 0.6),
		"střed krytu")
	assert_true(Spawn.is_spawn_ok(inside, none, Vector3(100, 0, 100), 12.0, 4.0, ArenaScript.WALLS, 0.6),
		"bez krytů je místo volné")


## Hlavní scéna je hřiště: aréna s kryty, 3 zombie od 12 m, bez souseda a scénáře proměny.
func test_playground_scene_is_main_and_has_no_neighbour() -> void:
	assert_eq(ProjectSettings.get_setting("application/run/main_scene"), ArenaScript.PLAYGROUND_SCENE)
	var scene: Node = load(ArenaScript.PLAYGROUND_SCENE).instantiate()
	assert_true(scene.get_node("Arena").get("with_cover"), "aréna hřiště má kryty")
	var playground := scene.get_node("Playground")
	assert_eq(playground.get("tune_zombie_count"), 3)
	assert_almost_eq(float(playground.get("tune_spawn_min_distance")), 12.0)
	assert_true(scene.get_node_or_null("Neighbour") == null and scene.get_node_or_null("TurnScenario") == null,
		"bez proměny souseda")
	for node_name in ["RunRecorder", "TuningPanel", "PlaytestNotesPanel", "DebugOverlay", "CaptureHotkey", "HitFeel"]:
		assert_true(scene.get_node_or_null(node_name) != null, "%s na hřišti" % node_name)
	scene.free()
	var scenario: Node = load(ArenaScript.SCENARIO_SCENE).instantiate()
	assert_true(not scenario.get_node("Arena").get("with_cover"), "scénář proměny bez krytů (boti beze změny)")
	assert_true(scenario.get_node_or_null("Neighbour") != null, "scénář proměny zůstává")
	scenario.free()


## F7 přepíná hřiště ↔ scénář proměny (po merge 0.0.3c je F6 menu scénářů).
func test_f7_switches_between_playground_and_scenario() -> void:
	assert_eq(ArenaScript.other_mode_scene(ArenaScript.PLAYGROUND_SCENE), ArenaScript.SCENARIO_SCENE)
	assert_eq(ArenaScript.other_mode_scene(ArenaScript.SCENARIO_SCENE), ArenaScript.PLAYGROUND_SCENE)
	InputActionsScript.register()
	var f7 := InputEventKey.new()
	f7.physical_keycode = KEY_F7
	f7.pressed = true
	assert_true(InputMap.event_is_action(f7, "debug_switch_mode"), "F7 = debug_switch_mode")
	var f6 := InputEventKey.new()
	f6.physical_keycode = KEY_F6
	f6.pressed = true
	assert_true(InputMap.event_is_action(f6, "debug_scenarios"), "F6 = menu scénářů")
	assert_true(not InputMap.event_is_action(f6, "debug_switch_mode"), "F6 už nepřepíná")


## Pravidlo 74: dlaždice 1 × 1 m ze 2 × 2 px textury (šachovnice dvou šedých), opakování podle rozměru.
func test_floor_tiles_are_one_metre_checker_of_two_greys() -> void:
	var img := Floor.checker_image(Floor.BETON_SVETLY, Floor.BETON)
	assert_eq(img.get_width(), 2)
	assert_eq(img.get_height(), 2)
	assert_true(img.get_pixel(0, 0).is_equal_approx(Floor.BETON_SVETLY), "světlá vlevo nahoře")
	assert_true(img.get_pixel(1, 0).is_equal_approx(Floor.BETON), "tmavší vedle")
	assert_true(img.get_pixel(0, 1).is_equal_approx(Floor.BETON), "tmavší pod")
	assert_true(img.get_pixel(1, 1).is_equal_approx(Floor.BETON_SVETLY), "světlá na diagonále")
	assert_vec_almost_eq(Floor.uv_scale(Vector2(30.0, 20.0)), Vector3(15.0, 10.0, 1.0))


## Pravidlo 74: sloupky podél okrajů po 6 m, kousek od zdi.
func test_edge_posts_every_six_metres() -> void:
	var posts := Floor.post_positions(15.0, 6.0, 0.3)
	assert_eq(posts.size(), 20)
	for p in posts:
		var edge := maxf(absf(p.x), absf(p.z))
		assert_almost_eq(edge, 14.7, 0.0001)
		var along := p.z if absf(p.x) > absf(p.z) else p.x
		assert_almost_eq(fposmod(along, 6.0), 0.0, 0.0001)
