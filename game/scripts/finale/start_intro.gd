class_name StartIntro
extends CanvasLayer
## Start (0.0.10, start_a_finale.md A.3): po začátku pokusu titulek „Jdeš z práce domů.“ a potom
## nápověda „M – mapa“. Žádná šipka k domovu, žádný trest za cokoli (pravidlo 4).

@export_range(2.0, 8.0, 0.5) var tune_intro_caption_s: float = 4.0
@export_range(0.0, 10.0, 0.5) var tune_map_hint_s: float = 6.0

var _label: Label
var _t: float = -1.0


func _ready() -> void:
	add_to_group("tunable")
	_label = Label.new()
	_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.92))
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 6)
	_label.add_theme_font_size_override("font_size", 26)
	_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_label.position += Vector2(-200, -150)
	_label.custom_minimum_size = Vector2(400, 0)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.visible = false
	add_child(_label)
	Events.attempt_started.connect(_on_attempt_started)
	Events.finale_caption.connect(_on_caption)


func _on_attempt_started(_index: int, _quick: bool) -> void:
	_t = 0.0
	_apply()


func _on_caption(text: String, seconds: float) -> void:
	_label.text = text
	_label.visible = true
	_t = -1.0
	get_tree().create_timer(seconds).timeout.connect(func() -> void:
		if _t < 0.0 and is_instance_valid(_label):
			_label.visible = false)


func _process(delta: float) -> void:
	if _t < 0.0:
		return
	_t += delta
	_apply()


func _apply() -> void:
	match FinaleLogic.intro_phase(_t, tune_intro_caption_s, tune_map_hint_s):
		FinaleLogic.IntroPhase.CAPTION:
			_label.text = "Jdeš z práce domů."
			_label.visible = true
		FinaleLogic.IntroPhase.HINT:
			_label.text = "M – mapa"
			_label.visible = true
		_:
			_label.visible = false
			_t = -1.0
