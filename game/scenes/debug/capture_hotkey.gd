extends Node
## Snímání pro devlog (jen v debug buildu, jen když běží ze zdrojového projektu).
## F12 = screenshot (PNG), Shift+F12 = start/stop záznamu (snímky 10 fps, max 8 s).
## Soubory jdou do `docs/devlog/media/`; snímky na GIF převede `python tools/capture.py gif`.

const Capture := preload("res://scripts/debug/capture.gd")

var _media_dir: String = ""
var _recording_dir: String = ""
var _frame: int = 0
var _accum: float = 0.0
var _label: Label


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_media_dir = ProjectSettings.globalize_path("res://").path_join(Capture.MEDIA_DIR).simplify_path()
	if not DirAccess.dir_exists_absolute(_media_dir.get_base_dir()):
		queue_free()  # exportovaná hra nebo jiné umístění, nemáme kam psát
		return
	var layer := CanvasLayer.new()
	layer.layer = 99
	_label = Label.new()
	_label.position = Vector2(12, 40)
	_label.add_theme_color_override("font_color", Color(1, 0.3, 0.3))
	_label.visible = false
	layer.add_child(_label)
	add_child(layer)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("debug_capture"):
		return
	get_viewport().set_input_as_handled()
	if (event as InputEventKey).shift_pressed:
		_toggle_recording()
	else:
		_screenshot()


func _process(delta: float) -> void:
	if _recording_dir.is_empty():
		return
	_accum += delta
	var step := 1.0 / Capture.RECORD_FPS
	if _accum >= step:
		_accum -= step
		_save_frame()
	if _frame >= Capture.max_frames():
		_toggle_recording()


func _image() -> Image:
	return get_viewport().get_texture().get_image()


func _scene_name() -> String:
	var scene := get_tree().current_scene
	return String(scene.name) if scene else "scene"


func _screenshot() -> void:
	DirAccess.make_dir_recursive_absolute(_media_dir)
	var file := _media_dir.path_join(Capture.screenshot_name(
		ProjectSettings.get_setting("application/config/version"), _scene_name(), Time.get_datetime_dict_from_system()))
	var err := _image().save_png(file)
	print("[zdz-capture] screenshot %s (%s)" % [file, "OK" if err == OK else "CHYBA %d" % err])
	_flash("Screenshot uložen")


func _toggle_recording() -> void:
	if _recording_dir.is_empty():
		_recording_dir = _media_dir.path_join(Capture.FRAMES_DIR).path_join(Capture.recording_dir_name(
			ProjectSettings.get_setting("application/config/version"), _scene_name(), Time.get_datetime_dict_from_system()))
		DirAccess.make_dir_recursive_absolute(_recording_dir)
		_frame = 0
		_accum = 0.0
		_label.text = "● REC (Shift+F12 zastaví)"
		_label.visible = true
		print("[zdz-capture] záznam → ", _recording_dir)
	else:
		print("[zdz-capture] záznam hotov, %d snímků. Převeď: python tools/capture.py gif" % _frame)
		_recording_dir = ""
		_label.visible = false
		_flash("Záznam uložen (%d snímků)" % _frame)


func _save_frame() -> void:
	var img := _image()
	var size := Capture.record_size(img.get_size())
	if size != img.get_size():
		img.resize(size.x, size.y, Image.INTERPOLATE_BILINEAR)
	_frame += 1
	img.save_png(_recording_dir.path_join(Capture.frame_name(_frame)))


func _flash(text: String) -> void:
	_label.text = text
	_label.visible = true
	await get_tree().create_timer(1.5).timeout
	if _recording_dir.is_empty():
		_label.visible = false
