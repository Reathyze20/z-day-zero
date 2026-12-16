extends Node
## Registruje herní akce v kódu, aby nebylo nutné ručně editovat Input Map
## v project.godot. Přidání akce = jeden řádek v ACTIONS.

const ACTIONS: Dictionary = {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"sprint": [KEY_SHIFT],
	"sneak": [KEY_CTRL],
	"interact": [KEY_E],
	"camera_rotate_left": [KEY_Q],
	"camera_rotate_right": [KEY_R],
	"debug_tuning": [KEY_F1],
	"debug_notes": [KEY_F2],
	"debug_overlay": [KEY_F3],
	# Reset pokusu scénáře proměny (0.0.3c), funguje jen v debug buildu.
	"scenario_restart": [KEY_F4],
	# Menu scénářů pro hraní (skok rovnou do situace), jen debug build.
	"debug_scenarios": [KEY_F6],
	"debug_capture": [KEY_F12],
}


func _enter_tree() -> void:
	register()


## Statická, aby šla volat i z testů bez běžícího autoloadu.
static func register() -> void:
	for action: String in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for keycode: Key in ACTIONS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = keycode
			if not InputMap.action_has_event(action, ev):
				InputMap.action_add_event(action, ev)
