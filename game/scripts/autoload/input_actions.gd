extends Node
## Registruje herní akce v kódu, aby nebylo nutné ručně editovat Input Map
## v project.godot. Přidání akce = jeden řádek v ACTIONS.

## Značka tlačítka myši v ACTIONS: `MOUSE | MOUSE_BUTTON_LEFT` (0.0.3d). Bit je nad všemi
## kódy kláves i modifikátory, takže se s klávesou nesplete.
const MOUSE: int = 1 << 40

const ACTIONS: Dictionary = {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"sprint": [KEY_SHIFT],
	"sneak": [KEY_CTRL],
	"interact": [KEY_E],
	# Obrana (0.0.3d): úder ve směru natočení, upuštění drženého předmětu.
	"attack": [MOUSE | MOUSE_BUTTON_LEFT],
	# Obrana sekce 14 (pravidlo 109): kopnutí do nohou.
	"kick": [MOUSE | MOUSE_BUTTON_RIGHT],
	"drop": [KEY_G],
	# Tělo a útěk (0.0.3e): přeskok přelezitelné překážky.
	"vault": [KEY_SPACE],
	"camera_rotate_left": [KEY_Q],
	"camera_rotate_right": [KEY_R],
	# Den / noc (0.0.8): baterka z opasku. T, protože E (interakce), F (loot), G (upustit), 1–8 (loot, scénáře)
	# a Q / R (kamera) jsou obsazené.
	"light_toggle": [KEY_T],
	# Start a finále (0.0.10): papírová mapa výřezu a pauza s ukončením běhu.
	"map": [KEY_M],
	"pause_menu": [KEY_ESCAPE],
	"debug_tuning": [KEY_F1],
	"debug_notes": [KEY_F2],
	"debug_overlay": [KEY_F3],
	# Seznam „Co zkusit“ od producenta (2026-12-17), jen debug build.
	"debug_checklist": [KEY_F8],
	# Reset pokusu scénáře proměny (0.0.3c), funguje jen v debug buildu.
	"scenario_restart": [KEY_F4],
	# Menu scénářů pro hraní (skok rovnou do situace), jen debug build.
	"debug_scenarios": [KEY_F6],
	# Rychlý reset do boje (0.0.3d): jako F4, ale zombie je hned proměněná a honí. Jen debug build.
	"scenario_quick_restart": [KEY_F4 | KEY_MASK_SHIFT],
	# Ladicí druhá zombie (0.0.3d, P2), funguje jen v debug buildu.
	"debug_spawn_zombie": [KEY_F5],
	# Přepnutí hřiště ↔ scénář proměny (2026-12-16), funguje jen v debug buildu.
	# F7, protože F6 je menu scénářů z 0.0.3c (merge 2026-12-17).
	"debug_switch_mode": [KEY_F7],
	"debug_capture": [KEY_F12],
	# Město (0.0.4b, pravidlo 8): ladicí pole seedu, jen debug build.
	"debug_city_seed": [KEY_F9],
	# Loot (0.0.6): místa batohu 1–8, použití (napít se) F.
	"slot_1": [KEY_1], "slot_2": [KEY_2], "slot_3": [KEY_3], "slot_4": [KEY_4],
	"slot_5": [KEY_5], "slot_6": [KEY_6], "slot_7": [KEY_7], "slot_8": [KEY_8],
	"use": [KEY_F],
}


func _enter_tree() -> void:
	register()


## Statická, aby šla volat i z testů bez běžícího autoloadu.
static func register() -> void:
	for action: String in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for code: int in ACTIONS[action]:
			var ev := event_for(code)
			if not InputMap.action_has_event(action, ev):
				InputMap.action_add_event(action, ev)


## Položka ACTIONS → událost: klávesa (fyzický kód, s modifikátorem `KEY_MASK_SHIFT` /
## `KEY_MASK_CTRL` / `KEY_MASK_ALT`), nebo tlačítko myši se značkou MOUSE.
static func event_for(code: int) -> InputEvent:
	if code & MOUSE:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = (code & ~MOUSE) as MouseButton
		return mouse
	var key := InputEventKey.new()
	key.physical_keycode = (code & KEY_CODE_MASK) as Key
	key.shift_pressed = (code & KEY_MASK_SHIFT) != 0
	key.ctrl_pressed = (code & KEY_MASK_CTRL) != 0
	key.alt_pressed = (code & KEY_MASK_ALT) != 0
	return key
