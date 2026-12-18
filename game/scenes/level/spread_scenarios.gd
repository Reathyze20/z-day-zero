extends Node
## Scénáře šíření na ploše i ve městě (F6, jen debug build): skok rovnou do situace bez čekání na celou osu.
## 1 = od začátku, 2 = fronta za 60 s, 3 = zóna hráče v chaosu, 4 = zóna hráče je padlá.
## F4 zopakuje naposledy zvolený scénář. Hra se při otevřeném menu pozastaví.

const Model := preload("res://scripts/spread/spread_model.gd")

## id, název, zdroj vypuknutí (prázdný = podle seedu).
const LIST: Array = [
	{"id": "start", "name": "Od začátku (náhodný seed)", "source": &""},
	{"id": "fronta60", "name": "Fronta za 60 s: přichází ze západu, hlava je 60 s chůze od tebe", "source": &"z_0_0"},
	{"id": "chaos", "name": "Zóna hráče je v chaosu (zombie v ulicích)", "source": &"z_0_0"},
	{"id": "padla", "name": "Zóna hráče je padlá (tichá, hluk je tu drahý)", "source": &"z_0_0"},
	# Den / noc (0.0.8, pravidlo 8): šíření i hodiny skočí na začátek fáze (hodiny dožene model, `daytime`).
	{"id": "soumrak", "name": "Soumrak (600 s): světlo mizí, fronta vyráží", "source": &"z_0_0", "daytime": DayClock.Phase.DUSK},
	{"id": "noc", "name": "Plná noc (720 s): fronta u hráče, výhled zkrácený", "source": &"z_0_0", "daytime": DayClock.Phase.NIGHT},
	{"id": "svitani", "name": "Svítání (960 s): noc končí", "source": &"z_0_0", "daytime": DayClock.Phase.DAWN},
]

@export var director_path: NodePath
@export var level_path: NodePath

var last_index: int = 0
var seed_override: int = 0

var _director: Node
var _level: Node
var _layer: CanvasLayer


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_director = get_node_or_null(director_path)
	_level = get_node_or_null(level_path)
	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_scenarios"):
		_open(not _layer.visible)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("scenario_restart") and not event.is_action_pressed("scenario_quick_restart"):
		apply(last_index)
	elif _layer.visible:
		if event.is_action_pressed("ui_cancel"):
			_open(false)
			get_viewport().set_input_as_handled()
		elif event is InputEventKey and event.pressed and not event.echo:
			var index := index_for_key((event as InputEventKey).physical_keycode)
			if index >= 0:
				_open(false)
				apply(index)
				get_viewport().set_input_as_handled()


static func index_for_key(keycode: int) -> int:
	var index := -1
	if keycode >= KEY_1 and keycode <= KEY_9:
		index = keycode - KEY_1
	elif keycode >= KEY_KP_1 and keycode <= KEY_KP_9:
		index = keycode - KEY_KP_1
	return index if index < LIST.size() else -1


## Nový běh šíření ve scénáři `index`; hráč se vrátí na start úrovně (plocha `PLAYER_START`, město
## `player_start()`, ve „fronta60“ domov `home_position()`). Zdroj `z_0_0` na městě může být zónou startu, ředitel ho pak nahradí (`fit_source`).
func apply(index: int) -> void:
	var sc: Dictionary = LIST[index]
	last_index = index
	var start: Vector3 = _level.call("player_start") if _level.has_method("player_start") else _level.get("PLAYER_START")
	# Fronta za 60 s: hráč doma, fronta jde kolem domova po ulici (sireni.md pravidla 54–55).
	if String(sc["id"]) == "fronta60" and _level.has_method("home_position"):
		var home: Vector3 = _level.call("home_position")
		if home != Vector3.INF:
			start = home
	for node in get_tree().get_nodes_in_group("player"):
		if node.has_method("reset_to"):
			node.call("reset_to", start)
	_director.call("restart", seed_override, sc["source"])
	match String(sc["id"]):
		"fronta60":
			_director.call("fast_forward_until_front", 60.0)
		"chaos":
			_director.call("fast_forward_until_state", _director.get("start_zone"), Model.ZoneState.CHAOS)
		"padla":
			_director.call("fast_forward_until_state", _director.get("start_zone"), Model.ZoneState.FALLEN)
	var day_night := get_tree().get_first_node_in_group("day_night")
	if day_night != null:
		if sc.has("daytime"):
			# Šíření se posune na stejný čas jako hodiny (model běží v reálných sekundách, hodiny × rychlost).
			var speed := float(_director.get("tune_spread_speed"))
			var target := DayClock.phase_start(int(sc["daytime"]), DayClock.default_params())
			if day_night.get("tune_clock_follows_spread") == 0:
				speed = 1.0
			_director.call("fast_forward", maxf(target / maxf(speed, 0.01) - float(_director.get("model").get("t", 0.0)), 0.0))
			day_night.call("jump_to", int(sc["daytime"]))
		else:
			day_night.call("reset_clock")
	print("[scénář %d] %s" % [index + 1, sc["name"]])


func _open(value: bool) -> void:
	_layer.visible = value
	get_tree().paused = value


func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 96
	_layer.visible = false
	add_child(_layer)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(560, 0)
	_layer.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var title := Label.new()
	title.text = "Scénáře šíření (F6) – číslo nebo klik, Esc zavře, F4 opakuje"
	box.add_child(title)
	for i in LIST.size():
		var button := Button.new()
		button.text = "%d   %s" % [i + 1, LIST[i]["name"]]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(func() -> void:
			_open(false)
			apply(i))
		box.add_child(button)
