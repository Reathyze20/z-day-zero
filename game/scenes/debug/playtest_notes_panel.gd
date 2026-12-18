extends Node
## Poznámky z hraní (F2, jen v debug buildu). Hra se na dobu psaní pozastaví.
## Enter poznámku uloží s časem, pozicí hráče a verzí do `user://playtest_notes.json`,
## Esc zavře panel bez uložení.

const PlaytestNotes := preload("res://scripts/debug/playtest_notes.gd")

var _layer: CanvasLayer
var _edit: LineEdit
var _status: Label


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_notes"):
		_open(not _layer.visible)
		get_viewport().set_input_as_handled()
	elif _layer.visible and event.is_action_pressed("ui_cancel"):
		_open(false)
		get_viewport().set_input_as_handled()


func _open(value: bool) -> void:
	_layer.visible = value
	get_tree().paused = value
	if value:
		_edit.clear()
		_status.text = ""
		_edit.grab_focus.call_deferred()


func _submit(text: String) -> void:
	text = text.strip_edges()
	if text.is_empty():
		return
	var player := Actors.first_player(get_tree())  # dočasně místní hráč (co-op), viz Actors.first_player
	var position := player.global_position if player else Vector3.ZERO
	var version: String = ProjectSettings.get_setting("application/config/version", "?")
	var note := PlaytestNotes.make_note(text, Time.get_ticks_msec() / 1000.0, position, version)
	var existing := ""
	if FileAccess.file_exists(PlaytestNotes.FILE):
		existing = FileAccess.get_file_as_string(PlaytestNotes.FILE)
	var file := FileAccess.open(PlaytestNotes.FILE, FileAccess.WRITE)
	if file == null:
		_status.text = "Uložení selhalo"
		return
	file.store_string(PlaytestNotes.append(existing, note))
	Events.playtest_note_added.emit(text)
	_edit.clear()
	_status.text = "Uloženo. Esc zavře, F2 také."


func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 95
	add_child(_layer)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	panel.custom_minimum_size = Vector2(560, 0)
	panel.position.y -= 60
	_layer.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var title := Label.new()
	title.text = "Poznámka z hraní (F2) – Enter uloží, Esc zavře"
	box.add_child(title)
	_edit = LineEdit.new()
	_edit.text_submitted.connect(_submit)
	box.add_child(_edit)
	_status = Label.new()
	box.add_child(_status)
	_layer.visible = false
