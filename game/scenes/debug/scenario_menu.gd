extends Node
## Menu scénářů (F6, jen debug build): číslo 1–9 nebo klik spustí nový pokus rovnou v dané
## situaci (`scripts/debug/scenarios.gd`). F4 pak opakuje naposledy zvolený scénář, „1“ vrací
## běžný pokus od začátku. Hra se při otevřeném menu pozastaví.
## Uzel vytváří `TurnScenario`; s argumentem `-- --smoke` projede všechny scénáře a hru ukončí
## (kouřový test, `tools/smoke_test.py`).

const Scenarios := preload("res://scripts/debug/scenarios.gd")

## Kolik sekund běží každý scénář při kouřovém testu.
const SMOKE_SECONDS: float = 3.0

## Uzel s metodou `restart()` a slovníkem `current` (TurnScenario).
var turn_scenario: Node
## Naposledy zvolený scénář (F4 ho opakuje).
var last_index: int = 0

var _layer: CanvasLayer


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	if "--smoke" in OS.get_cmdline_user_args():
		_run_smoke.call_deferred()
	else:
		# Spuštění rovnou do scénáře: `python tools/run_godot.py --scenario pozorovani`.
		var start := Scenarios.index_from_args(OS.get_cmdline_user_args())
		if start >= 0:
			apply.call_deferred(start)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_scenarios"):
		_open(not _layer.visible)
		get_viewport().set_input_as_handled()
	elif _layer.visible:
		if event.is_action_pressed("ui_cancel"):
			_open(false)
			get_viewport().set_input_as_handled()
		elif event is InputEventKey and event.pressed and not event.echo:
			var index := Scenarios.index_for_key((event as InputEventKey).physical_keycode)
			if index >= 0:
				_choose(index)
				get_viewport().set_input_as_handled()


## Nový pokus v naposledy zvoleném scénáři (F4).
func replay() -> void:
	apply(last_index)


## Nový pokus rovnou ve scénáři `index`.
func apply(index: int) -> void:
	var sc: Dictionary = Scenarios.LIST[index]
	last_index = index
	turn_scenario.call("restart")
	var offset := 0.0
	for node in get_tree().get_nodes_in_group("player"):
		if node.has_method("reset_to"):
			# Víc hráčů (co-op) vedle sebe, stejně jako reset F4.
			node.call("reset_to", (sc["player"] as Vector3) + Vector3(offset, 0.0, 0.0))
			offset += 1.0
	var current: Dictionary = turn_scenario.get("current")
	current["scenario"] = String(sc["id"])
	var neighbour := get_tree().get_first_node_in_group("neighbour")
	if neighbour != null:
		match int(sc["mode"]):
			Scenarios.Mode.BITER_NOW:
				neighbour.call("trigger_now")
			Scenarios.Mode.PHASE:
				neighbour.call("skip_to", int(sc["phase"]), float(sc["time_left"]))
	# Pozorování: zombie navíc (restart výše odklidil ty z minulého scénáře).
	# Aréna poslouchá na `Events` (skript arény není na kořeni scény).
	if sc.has("crowd"):
		Events.scenario_crowd_requested.emit(sc["crowd"])
	print("[scénář %d] %s" % [index + 1, sc["name"]])


func _choose(index: int) -> void:
	_open(false)
	apply(index)


func _open(value: bool) -> void:
	_layer.visible = value
	get_tree().paused = value


func _run_smoke() -> void:
	# Ovládání jako hráč: F6 otevře menu a pozastaví hru, „2“ vybere scénář a menu zavře.
	await _smoke_key(KEY_F6)
	if not (_layer.visible and get_tree().paused):
		push_error("[smoke] F6 neotevřelo menu scénářů")
	await _smoke_key(KEY_2)
	if _layer.visible or get_tree().paused or last_index != 1:
		push_error("[smoke] klávesa 2 nespustila scénář 2")
	for i in Scenarios.LIST.size():
		apply(i)
		await get_tree().create_timer(SMOKE_SECONDS).timeout
		var sc: Dictionary = Scenarios.LIST[i]
		if sc.has("crowd"):
			var expected := (sc["crowd"] as Array).size()
			var crowd := 0
			for node in get_tree().get_nodes_in_group("zombie"):
				if String(node.name).begins_with("CrowdZombie"):
					crowd += 1
			if crowd != expected:
				push_error("[smoke] scénář %d: %d zombie navíc místo %d" % [i + 1, crowd, expected])
	print("[smoke] ok: %d scénářů" % Scenarios.LIST.size())
	get_tree().quit(0)


## Stisk a puštění fyzické klávesy přes vstup enginu, pak dva snímky na zpracování.
func _smoke_key(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = keycode
		ev.keycode = keycode
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await get_tree().process_frame
	await get_tree().process_frame


func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 96
	add_child(_layer)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(520, 0)
	_layer.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var title := Label.new()
	title.text = "Scénáře (F6) – číslo nebo klik spustí nový pokus, Esc zavře"
	box.add_child(title)
	for i in Scenarios.LIST.size():
		var button := Button.new()
		button.text = "%d   %s" % [i + 1, Scenarios.LIST[i]["name"]]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_choose.bind(i))
		box.add_child(button)
	var hint := Label.new()
	hint.text = "F4 pak opakuje zvolený scénář, 1 = zpět na běžný pokus."
	box.add_child(hint)
	_layer.visible = false
