class_name DebugOverlay
extends Node
## Ladicí overlay, přepíná se F3 (akce `debug_overlay`): prstenec hluku při
## každém kroku a pruh staminy. Ve vydané hře je vypnutý.
## Obrana (0.0.3d): řádek s drženým předmětem a jeho statistikami.

const Stamina := preload("res://scripts/player/stamina.gd")

@export var ring_lifetime: float = 0.6

var _enabled: bool = false
var _layer: CanvasLayer
var _bar: ProgressBar
var _label: Label


func _ready() -> void:
	add_to_group("debug_overlay")
	_build_ui()
	_set_enabled(false)
	Events.noise_emitted.connect(_on_noise)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_overlay"):
		_set_enabled(not _enabled)


func _process(_delta: float) -> void:
	if not _enabled:
		return
	var player := Actors.first_player(get_tree()) as Player  # dočasně místní hráč (co-op), viz Actors.first_player
	if player == null:
		return
	_bar.value = player.stamina_state["value"]
	var flag := " (vyčerpaný)" if player.stamina_state["exhausted"] else ""
	var mode: String = Stamina.Mode.keys()[player.current_mode]
	if player.is_vaulting():
		mode = "PŘESKOK"
	elif player.current_mode == Stamina.Mode.TIRED_RUN:
		mode = "UNAVENÝ BĚH"  # pravidlo 58
	if player.backpedaling:
		mode += " pozpátku"  # pravidlo 63
	_label.text = "%s%s  chycení: %d  přeskoky: %d" % [mode, flag, player.grab_count, player.vault_count]
	# Obrana (0.0.3d, pravidlo 33): držený předmět a jeho vypočtené statistiky.
	if player.melee != null:
		_label.text += "\n" + player.melee.debug_text()
		_label.text += "\n" + player.melee.loot_debug_text()
	if player.needs != null:
		_label.text += "\n" + player.needs.debug_text()
	# Den / noc (0.0.8, pravidlo 31): čas, fáze, daylight a skrytost hráče.
	var day_night := get_tree().get_first_node_in_group("day_night") as DayNight
	if day_night != null:
		_label.text += "\n" + day_night.debug_text(player)
	# Pilot ve městě (0.0.12, pravidlo 29): interiéry a budova pod kurzorem.
	var city_interiors := get_tree().get_first_node_in_group("city_interiors") as CityInteriors
	if city_interiors != null:
		_label.text += "\n" + city_interiors.debug_text()


## Je F3 zapnuté? Čte ho zorné pole (duchové skrytých postav).
func is_enabled() -> bool:
	return _enabled


func _set_enabled(value: bool) -> void:
	_enabled = value
	_layer.visible = value


func _build_ui() -> void:
	_layer = CanvasLayer.new()
	add_child(_layer)
	var box := VBoxContainer.new()
	box.position = Vector2(16, 800)
	box.custom_minimum_size = Vector2(240, 0)
	_layer.add_child(box)
	_label = Label.new()
	box.add_child(_label)
	_bar = ProgressBar.new()
	_bar.max_value = Stamina.MAX_VALUE
	_bar.custom_minimum_size = Vector2(240, 18)
	_bar.show_percentage = false
	box.add_child(_bar)


## Prstenec o poloměru hluku, který se rozšíří a zmizí.
func _on_noise(position: Vector3, radius: float, _source: Node) -> void:
	if not _enabled or radius <= 0.0:
		return
	var mesh := TorusMesh.new()
	mesh.inner_radius = maxf(radius - 0.1, 0.01)
	mesh.outer_radius = radius
	mesh.rings = 48
	mesh.ring_segments = 4
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.55, 0.1, 0.8)
	var ring := MeshInstance3D.new()
	ring.mesh = mesh
	ring.material_override = material
	get_tree().current_scene.add_child(ring)
	ring.global_position = position + Vector3(0.0, 0.05, 0.0)
	ring.scale = Vector3(0.1, 1.0, 0.1)
	var tween := ring.create_tween().set_parallel(true)
	tween.tween_property(ring, "scale", Vector3.ONE, ring_lifetime)
	tween.tween_property(material, "albedo_color:a", 0.0, ring_lifetime)
	tween.chain().tween_callback(ring.queue_free)
