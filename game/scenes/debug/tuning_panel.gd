extends Node
## Ladicí panel (F1, jen v debug buildu). Najde uzly ve skupině `tunable` a pro každou
## číselnou `@export var tune_*` ukáže posuvník. Tlačítko „Uložit“ zapíše preset;
## při startu se preset načte a použije.
##
## Preset: v editoru `res://presets/default.json` (je v gitu), v exportu `user://`.

const Tuning := preload("res://scripts/debug/tuning.gd")

## Soubor presetu; look-dev scéna si nastaví vlastní.
@export var preset_name: String = "default.json"
## Preset, jehož hodnoty už platí (prázdný = ještě žádný); čte ho záznam pokusů.
var applied_preset: String = ""

var _layer: CanvasLayer
var _list: VBoxContainer
var _status: Label
## klíč `<uzel>.<proměnná>` → [uzel, proměnná]
var _bindings: Dictionary = {}


func _enter_tree() -> void:
	# Záznam pokusů čte preset už v hlavičce (`RunRecorder._enter_tree`, A/B P1 a P2, pravidlo 97).
	add_to_group("tuning_panel")


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	_build_ui()
	# Uzly ve skupině se registrují v jejich _ready, proto čekáme na konec snímku.
	_apply_saved_preset.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_tuning"):
		_layer.visible = not _layer.visible
		if _layer.visible:
			_rebuild_sliders()


func _preset_path() -> String:
	if OS.has_feature("editor"):
		return "res://presets/" + preset_name
	return "user://tuning_" + preset_name


func _collect() -> void:
	_bindings.clear()
	for node: Node in get_tree().get_nodes_in_group("tunable"):
		for prop: Dictionary in Tuning.tunable_props(node.get_property_list()):
			_bindings["%s.%s" % [node.name, prop["name"]]] = [node, prop]


## Přepne preset za běhu (např. A/B `feel_p1.json` ↔ `feel_p2.json`) a použije jeho hodnoty.
func apply_preset(name: String) -> void:
	preset_name = name
	_apply_saved_preset()


func _apply_saved_preset() -> void:
	_collect()
	if not FileAccess.file_exists(_preset_path()):
		return
	var values := Tuning.parse_preset(FileAccess.get_file_as_string(_preset_path()))
	for key: String in values:
		if _bindings.has(key):
			var node: Node = _bindings[key][0]
			var prop: Dictionary = _bindings[key][1]
			node.set(prop["name"], values[key])
	applied_preset = preset_name
	Events.tuning_preset_applied.emit(preset_name)


func _save_preset() -> void:
	var values := {}
	for key: String in _bindings:
		var node: Node = _bindings[key][0]
		values[key] = node.get(_bindings[key][1]["name"])
	var file := FileAccess.open(_preset_path(), FileAccess.WRITE)
	if file == null:
		_status.text = "Uložení selhalo (%s)" % error_string(FileAccess.get_open_error())
		return
	file.store_string(Tuning.serialize_preset(values))
	_status.text = "Uloženo: " + _preset_path()


func _on_ab_pressed(preset: String, label: String) -> void:
	apply_preset(preset)
	_rebuild_sliders()
	_status.text = "Preset: " + label


func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 90
	add_child(_layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(12, 12)
	panel.custom_minimum_size = Vector2(340, 0)
	_layer.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var title := Label.new()
	title.text = "Ladění (F1)"
	box.add_child(title)
	# A/B naslepo (pravidlo 97): neutrální jména, co je co, ví jen `docs/playtests/ab_klic.md`.
	# Řádky: pocit (feel_p*) a viditelnost (viditelnost_p*, zivy_svet.md pravidlo 32). Preset viditelnosti
	# mění jen režim zobrazení, takže jde kombinovat s kterýmkoli presetem pocitu.
	for prefix: String in ["feel_", "viditelnost_"]:
		var ab := HBoxContainer.new()
		box.add_child(ab)
		if prefix != "feel_":
			var row_label := Label.new()
			row_label.text = prefix.trim_suffix("_").capitalize()
			ab.add_child(row_label)
		for preset: String in [prefix + "p1.json", prefix + "p2.json"]:
			var button := Button.new()
			button.text = preset.get_basename().trim_prefix(prefix).to_upper()
			var status := button.text if prefix == "feel_" else "%s %s" % [prefix.trim_suffix("_"), button.text]
			button.pressed.connect(_on_ab_pressed.bind(preset, status))
			ab.add_child(button)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(340, 700)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	var save := Button.new()
	save.text = "Uložit preset"
	save.pressed.connect(_save_preset)
	box.add_child(save)
	_status = Label.new()
	box.add_child(_status)
	_layer.visible = false


func _rebuild_sliders() -> void:
	for child in _list.get_children():
		child.queue_free()
	_collect()
	for key: String in _bindings:
		var node: Node = _bindings[key][0]
		var prop: Dictionary = _bindings[key][1]
		var current: float = float(node.get(prop["name"]))
		var r := Tuning.slider_range(prop, current)
		var label := Label.new()
		label.text = "%s = %s" % [key, str(snappedf(current, 0.001))]
		_list.add_child(label)
		var slider := HSlider.new()
		slider.min_value = r["min"]
		slider.max_value = maxf(r["max"], current)
		slider.step = r["step"] if r["step"] > 0.0 else (slider.max_value - slider.min_value) / 200.0
		slider.value = current
		slider.focus_mode = Control.FOCUS_NONE
		slider.value_changed.connect(func(v: float) -> void:
			node.set(prop["name"], int(v) if prop["type"] == TYPE_INT else v)
			label.text = "%s = %s" % [key, str(snappedf(v, 0.001))])
		_list.add_child(slider)
