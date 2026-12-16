extends Control
## Indikátor výšky rány (obrana kolo 2B, pravidla 41, 43, 44): svislý pruh vedle hráče se třemi
## zónami (dole nohy modře, uprostřed trup šedě, nahoře hlava červeně) a značkou včetně třesu.
## Jen zobrazení: stav míření drží `Melee` (11.10). Greybox, vidět i mimo debug build.

## Rozměr pruhu a značky na obrazovce (px) a odsazení vpravo od hráče.
const BAR_SIZE: Vector2 = Vector2(14.0, 96.0)
const MARKER_WIDTH: float = 26.0
const OFFSET: Vector2 = Vector2(36.0, -48.0)
## Výška bodu na hráči, ke kterému se pruh vztahuje (m nad zemí).
const ANCHOR_HEIGHT: float = 1.2
const COLOR_HEAD: Color = Color(0.85, 0.2, 0.2, 0.9)
const COLOR_TORSO: Color = Color(0.55, 0.55, 0.55, 0.9)
const COLOR_LEGS: Color = Color(0.25, 0.45, 0.9, 0.9)
const COLOR_FRAME: Color = Color(0.05, 0.05, 0.05, 0.9)
const COLOR_MARKER: Color = Color(1.0, 1.0, 1.0, 1.0)

## Uzel `Melee` hráče, jehož míření ukazuje (nastaví Melee).
var melee: Node = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = BAR_SIZE
	visible = false


func _process(_delta: float) -> void:
	var on: bool = melee != null and melee.call("aim_bar_visible")
	var camera := get_viewport().get_camera_3d()
	var player := melee.get_parent() as Node3D if melee != null else null
	if on and (camera == null or player == null):
		on = false
	if on:
		var anchor := player.global_position + Vector3(0.0, ANCHOR_HEIGHT, 0.0)
		if camera.is_position_behind(anchor):
			on = false
		else:
			position = camera.unproject_position(anchor) + OFFSET
	visible = on
	if on:
		queue_redraw()


func _draw() -> void:
	if melee == null:
		return
	var sizes: Vector3 = melee.call("aim_zone_sizes")
	var h := BAR_SIZE.y
	var w := BAR_SIZE.x
	# Pruh má 0 dole (nohy) a 1 nahoře (hlava), obrazovka má y dolů.
	draw_rect(Rect2(Vector2(-2.0, -2.0), BAR_SIZE + Vector2(4.0, 4.0)), COLOR_FRAME)
	draw_rect(Rect2(0.0, h * (1.0 - sizes.x), w, h * sizes.x), COLOR_LEGS)
	draw_rect(Rect2(0.0, h * sizes.z, w, h * sizes.y), COLOR_TORSO)
	draw_rect(Rect2(0.0, 0.0, w, h * sizes.z), COLOR_HEAD)
	var y := h * (1.0 - float(melee.call("aim_marker")))
	var x0 := (w - MARKER_WIDTH) * 0.5
	draw_rect(Rect2(x0 - 1.0, y - 3.0, MARKER_WIDTH + 2.0, 6.0), COLOR_FRAME)
	draw_rect(Rect2(x0, y - 2.0, MARKER_WIDTH, 4.0), COLOR_MARKER)
