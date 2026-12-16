extends SceneTree
## Smoke běh záznamu pokusů (není to unit test, runner ho nespouští: nezačíná `test_`).
## Pustí arénu headless, bot odehraje dva pokusy a skončí; vznikne soubor JSON Lines.
##   godot --headless --fixed-fps 60 --path game -s res://tests/run_recorder_smoke.gd -- --out=<složka>
## Bez `--out` píše do `user://runs_smoke` (ne do `user://runs`, ať se nemíchá s hraním režiséra).
## Bot: Shift+F4 (zombie hned honí), sebere židli, jde proti zombii a mlátí, pak běhá kolem
## „auta“ [9, 8], zapíše poznámku, F4 a chvíli stojí.

const SCENE := "res://scenes/level/zombie_arena.tscn"
const OBSTACLE := Vector3(9.0, 0.0, 8.0)
const DURATION := 30.0

var _scene: Node
## Bez typu `Player`: skript SceneTree se kompiluje dřív, než existují autoloady (`Events`).
var _player: Node3D
var _scenario: Node
var _t: float = 0.0
var _step: int = 0
var _swing_cooldown: float = 0.0


func _initialize() -> void:
	var out := "user://runs_smoke"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	_scene = (load(SCENE) as PackedScene).instantiate()
	_scene.get_node("RunRecorder").set("output_dir", out)
	root.add_child(_scene)
	current_scene = _scene
	_player = _scene.get_node("Player") as Node3D
	_scenario = _scene.get_node("TurnScenario")


func _physics_process(delta: float) -> bool:
	_t += delta
	_swing_cooldown -= delta
	match _step:
		0:
			if _t > 0.5:
				_scenario.call("restart", true)
				_step = 1
		1:
			# K židli [5, 12] a sebrat.
			if _steer_to(Vector3(5.0, 0.0, 12.0), 0.6, false):
				_press("interact")
				_step = 2
		2:
			# Proti zombii, údery z blízka.
			var z := _nearest_zombie()
			if z == null or _t > 14.0:
				_step = 3
			elif _steer_to(z.global_position, 1.4, false) and _swing_cooldown <= 0.0:
				# Headless nemá kurzor: úder míří ve směru natočení, tak se natočí na zombii.
				var d := z.global_position - _player.global_position
				_player.call("face_now", atan2(-d.x, -d.z))
				_press("attack")
				_swing_cooldown = 0.6
		3:
			# Sprint kolem „auta“ [9, 8] (2 × 4,4 m) po elipse.
			var ang := _t * 1.4
			_steer_to(OBSTACLE + Vector3(cos(ang) * 2.2, 0.0, sin(ang) * 3.4), 0.1, true)
			if _t > 22.0:
				root.get_node("Events").emit_signal("playtest_note_added", "smoke: kroužím kolem auta")
				_scenario.call("restart", false)
				_step = 4
		4:
			_release_moves()
	if _t > DURATION:
		_release_moves()
		print("[smoke] hotovo, pokus %d, záznam %s" % [int(_scenario.get("attempt_index")),
			ProjectSettings.globalize_path(String(_scene.get_node("RunRecorder").get("path")))])
		quit(0)
	return false


## Nastaví vstup pohybu ke `target` (vůči natočení kamery); vrací true, když je blíž než `stop`.
func _steer_to(target: Vector3, stop: float, sprint: bool) -> bool:
	var d := Vector3(target.x - _player.global_position.x, 0.0, target.z - _player.global_position.z)
	if d.length() <= stop:
		_release_moves()
		return true
	var local := d.normalized().rotated(Vector3.UP, -float(_player.get("camera_yaw")))
	_set_axis("move_right", "move_left", local.x)
	_set_axis("move_back", "move_forward", local.z)
	if sprint:
		Input.action_press("sprint")
	else:
		Input.action_release("sprint")
	return false


func _set_axis(positive: String, negative: String, value: float) -> void:
	if value > 0.0:
		Input.action_press(positive, value)
		Input.action_release(negative)
	else:
		Input.action_press(negative, -value)
		Input.action_release(positive)


func _release_moves() -> void:
	for a in ["move_left", "move_right", "move_forward", "move_back", "sprint"]:
		Input.action_release(a)


func _press(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)


func _nearest_zombie() -> Node3D:
	var best: Node3D = null
	for node in get_nodes_in_group("zombie"):
		var z := node as Node3D
		if best == null or z.global_position.distance_to(_player.global_position) < \
				best.global_position.distance_to(_player.global_position):
			best = z
	return best
