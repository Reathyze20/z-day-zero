extends "res://tests/test_case.gd"

const InputActionsScript := preload("res://scripts/autoload/input_actions.gd")


func test_version_matches_version_file() -> void:
	var path := ProjectSettings.globalize_path("res://").path_join("../VERSION")
	var file := FileAccess.open(path, FileAccess.READ)
	assert_true(file != null, "soubor VERSION nenalezen: %s" % path)
	if file:
		var expected := file.get_as_text().strip_edges()
		assert_eq(ProjectSettings.get_setting("application/config/version"), expected,
			"spusť python tools/bump_version.py")


func test_main_scene_exists() -> void:
	var main: String = ProjectSettings.get_setting("application/run/main_scene")
	assert_true(ResourceLoader.exists(main), main)


func test_input_actions_registered() -> void:
	InputActionsScript.register()
	for action: String in InputActionsScript.ACTIONS:
		assert_true(InputMap.has_action(action), action)


## Obrana (0.0.3d): útok je levé tlačítko myši, upuštění G.
func test_attack_is_left_mouse_and_drop_is_g() -> void:
	InputActionsScript.register()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	assert_true(InputMap.event_is_action(click, "attack"), "LMB = attack")
	assert_true(not InputMap.event_is_action(click, "interact"), "LMB není E")
	var g := InputEventKey.new()
	g.physical_keycode = KEY_G
	g.pressed = true
	assert_true(InputMap.event_is_action(g, "drop"), "G = drop")
