class_name PauseMenu
extends CanvasLayer
## Minimální pauza na Esc (0.0.10, rozhodnutí 4): „Pokračovat“ a „Ukončit běh“. F1/F2 jsou jen v debug
## buildu a mají vlastní Esc, pauza se otevře jen když Esc nikdo jiný nezpracoval (uzel je v stromu první).

## Uzel úrovně s metodou `abandon_run()`.
var level: Node
var _panel: PanelContainer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 30
	_panel = PanelContainer.new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panel.visible = false
	var box := VBoxContainer.new()
	_panel.add_child(box)
	var title := Label.new()
	title.text = "Pauza"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var cont := Button.new()
	cont.text = "Pokračovat"
	cont.pressed.connect(func() -> void: set_open(false))
	box.add_child(cont)
	var quit := Button.new()
	quit.text = "Ukončit běh"
	quit.pressed.connect(_on_quit)
	box.add_child(quit)
	add_child(_panel)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_menu") or (_panel.visible and event.is_action_pressed("ui_cancel")):
		if not _panel.visible and get_tree().paused:
			return
		set_open(not _panel.visible)
		get_viewport().set_input_as_handled()


func set_open(open: bool) -> void:
	_panel.visible = open
	get_tree().paused = open
	if open:
		(_panel.get_child(0).get_child(1) as Button).grab_focus()


func _on_quit() -> void:
	set_open(false)
	if level != null and level.has_method("abandon_run"):
		level.call("abandon_run")
