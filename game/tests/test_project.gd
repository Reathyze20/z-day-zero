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


## Obrana sekce 14 (pravidlo 109): kopnutí je pravé tlačítko myši, levé zůstává útok.
func test_kick_is_right_mouse() -> void:
	InputActionsScript.register()
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	assert_true(InputMap.event_is_action(right, "kick"), "RMB = kick")
	assert_true(not InputMap.event_is_action(right, "attack"), "RMB není útok")


## Tělo a útěk (spec kap. 10): přeskok je mezerník.
func test_vault_is_space() -> void:
	InputActionsScript.register()
	var space := InputEventKey.new()
	space.physical_keycode = KEY_SPACE
	space.pressed = true
	assert_true(InputMap.event_is_action(space, "vault"), "mezerník = vault")


## Rychlý reset do boje (0.0.3d): Shift+F4. Holé F4 ho nespustí, Shift+F4 je zároveň i F4
## (neprázdná shoda modifikátorů), proto ho scéna testuje jako první.
func test_quick_restart_is_shift_f4() -> void:
	InputActionsScript.register()
	var f4 := InputEventKey.new()
	f4.physical_keycode = KEY_F4
	f4.pressed = true
	assert_true(InputMap.event_is_action(f4, "scenario_restart"), "F4 = reset")
	assert_true(not InputMap.event_is_action(f4, "scenario_quick_restart"), "holé F4 není rychlý reset")
	var shift_f4 := InputEventKey.new()
	shift_f4.physical_keycode = KEY_F4
	shift_f4.shift_pressed = true
	shift_f4.pressed = true
	assert_true(InputMap.event_is_action(shift_f4, "scenario_quick_restart"), "Shift+F4 = rychlý reset")
