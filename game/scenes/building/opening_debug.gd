extends Label3D
## F3 u otvoru (0.0.7 Domov, docs/design/domov.md pravidlo 35, jen debug build): výdrž se stupněm, obsazené
## sloty, držitel tokenu úzkého místa a důvod bouchání (řádek tabulky 22). Dítě `OpeningBarricade`, `top_level`,
## ukazuje se jen u otvorů blízko hráče, ať ulice s desítkami dveří nezaplní obraz.

## Do jaké vzdálenosti od hráče (m) se popisek ukazuje a jak často se přepisuje (s).
const SHOW_RANGE: float = 20.0
const REFRESH: float = 0.2

var _barricade: Node3D
var _enabled: bool = false
var _left: float = 0.0


func _ready() -> void:
	_barricade = get_parent() as Node3D
	visible = false
	if not OS.is_debug_build() or _barricade == null:
		set_process(false)
		set_process_unhandled_input(false)
		return
	top_level = true
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	no_depth_test = true
	font_size = 28
	outline_size = 8
	pixel_size = 0.004
	modulate = Color(1.0, 0.85, 0.5)
	# Otvor vzniklý při zapnutém F3 (interiér se načte za běhu) se připojí ke stavu overlaye.
	var overlay := get_tree().get_first_node_in_group("debug_overlay")
	_set_enabled(overlay != null and overlay.has_method("is_enabled") and bool(overlay.call("is_enabled")))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_overlay"):
		_set_enabled(not _enabled)


func _set_enabled(value: bool) -> void:
	_enabled = value
	_left = 0.0
	set_process(value)
	if not value:
		visible = false


func _process(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	_left = REFRESH
	if not is_instance_valid(_barricade) or not _barricade.is_inside_tree():
		visible = false
		return
	var at: Vector3 = _barricade.call("debug_anchor")
	visible = _near_player(at)
	if not visible:
		return
	global_position = at
	text = String(_barricade.call("debug_text"))


func _near_player(at: Vector3) -> bool:
	for p in get_tree().get_nodes_in_group("player"):
		var n := p as Node3D
		if n != null and n.global_position.distance_to(at) <= SHOW_RANGE:
			return true
	return false
