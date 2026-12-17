extends Node
## Panel „Co zkusit“ vpravo nahoře (jen debug build, jen ze zdrojového projektu).
## Ukáže se při startu, když existuje `docs/playtests/co_zkusit.md`; F8 skryje / ukáže.

const Checklist := preload("res://scripts/debug/checklist.gd")

@export var panel_width: float = 440.0

var _panel: PanelContainer


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	var path := ProjectSettings.globalize_path("res://").path_join(Checklist.PATH).simplify_path()
	if not FileAccess.file_exists(path):
		queue_free()
		return
	var parsed: Dictionary = Checklist.parse(FileAccess.get_file_as_string(path))
	if (parsed["items"] as PackedStringArray).is_empty():
		queue_free()
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.layer = 98
	_panel = PanelContainer.new()
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.offset_left = -panel_width - 12.0
	_panel.offset_right = -12.0
	_panel.offset_top = 12.0
	_panel.modulate = Color(1, 1, 1, 0.85)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := Label.new()
	label.text = Checklist.format(parsed)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = panel_width - 16.0
	_panel.add_child(label)
	layer.add_child(_panel)
	add_child(layer)


func _unhandled_input(event: InputEvent) -> void:
	if _panel and event.is_action_pressed("debug_checklist"):
		_panel.visible = not _panel.visible
		get_viewport().set_input_as_handled()
