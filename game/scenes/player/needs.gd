class_name Needs
extends Node
## Potřeby hráče (0.0.6 Loot a potřeby, docs/design/loot.md, pravidla 23–30): žízeň se třemi pásmy, pití z předmětu
## nebo z kohoutku (F), kašel vyschlého. Dítě hráče, vytváří ho `Player._ready`. Čísla počítá `thirst.gd`.
## Žízeň nezabíjí a nezpožďuje vstupy (princip 6), jen snižuje obnovu a strop výdrže a vyschlého prozradí kašel.

const Thirst := preload("res://scripts/loot/thirst.gd")

## Za jak dlouho (s) vyroste žízeň z 0 na 100 (pravidlo 23): ~12 min, tedy bez pití vyschlý v ~9 min.
@export_range(60.0, 3000.0, 10.0) var tune_thirst_full_time: float = 720.0
@export_range(10.0, 90.0, 1.0) var tune_thirsty_at: float = 40.0
@export_range(30.0, 99.0, 1.0) var tune_parched_at: float = 75.0
## Obnova výdrže ve stavech žíznivý a vyschlý (pravidlo 25) a strop výdrže vyschlého (body).
@export_range(0.3, 1.0, 0.05) var tune_thirsty_regen_mult: float = 0.85
@export_range(0.3, 1.0, 0.05) var tune_parched_regen_mult: float = 0.7
@export_range(30.0, 100.0, 1.0) var tune_parched_stamina_cap: float = 70.0
## Kašel vyschlého: průměrný interval (s, ± 30 %) a hluk (m); 0 interval = kašel vypnut (pravidlo 26).
@export_range(0.0, 90.0, 1.0) var tune_cough_interval: float = 30.0
@export_range(0.0, 15.0, 0.5) var tune_cough_noise: float = 6.0
## Trvání napití (s) a dosah ke kohoutku (m).
@export_range(0.2, 3.0, 0.1) var tune_drink_time: float = 1.0
@export_range(0.5, 4.0, 0.1) var tune_tap_radius: float = 1.6

var thirst: Dictionary = Thirst.initial()
## Zbývá do dalšího kašle (s), počet kašlů od začátku pokusu a od posledního kašle.
var cough_left: float = 0.0
var coughs: int = 0
var drinks: int = 0
## Pití právě běží: zbývá (s), zdroj (`item` / `tap`).
var drink_left: float = 0.0
var drink_source: StringName = &""

var _player: Node3D
var _drink_item: Node3D = null
var _telegraph_left: float = 0.0
var _label: Label3D
var _icon: ColorRect
var _icon_label: Label
var _worst_band: int = Thirst.Band.FRESH
var _worst_at: float = -1.0
var _clock: float = 0.0


func _ready() -> void:
	add_to_group("tunable")
	_player = get_parent() as Node3D
	cough_left = _next_cough()
	if _player != null and _player.has_method("is_grabbed"):
		_build_visuals()
	Events.attempt_started.connect(_on_attempt_started)


func _build_visuals() -> void:
	_label = Label3D.new()
	_label.name = "Cough"
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 36
	_label.outline_size = 8
	_label.pixel_size = 0.005
	_label.position = Vector3(0.0, 2.0, 0.0)
	_label.text = "*khm*"
	_label.visible = false
	_player.add_child.call_deferred(_label)
	var hud := CanvasLayer.new()
	hud.name = "NeedsHud"
	hud.layer = 5
	add_child(hud)
	_icon = ColorRect.new()
	_icon.custom_minimum_size = Vector2(70.0, 28.0)
	_icon.size = Vector2(70.0, 28.0)
	_icon.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_icon.position = Vector2(-390.0, -60.0)
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_icon)
	_icon_label = Label.new()
	_icon_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_icon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_icon_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_icon_label.add_theme_font_size_override("font_size", 14)
	_icon_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.add_child(_icon_label)


func band() -> int:
	return int(thirst["band"])


## Násobič obnovy a strop výdrže pro `Player` (pravidlo 25).
func regen_mult() -> float:
	return Thirst.regen_mult(band(), tune_thirsty_regen_mult, tune_parched_regen_mult)


func stamina_cap() -> float:
	return Thirst.stamina_cap(band(), tune_parched_stamina_cap)


func is_drinking() -> bool:
	return drink_left > 0.0


## Reset pokusu (F4): žízeň 0, nic se nepije.
func reset() -> void:
	thirst = Thirst.initial()
	coughs = 0
	drinks = 0
	drink_left = 0.0
	_drink_item = null
	_telegraph_left = 0.0
	_worst_band = Thirst.Band.FRESH
	_worst_at = -1.0
	_clock = 0.0
	cough_left = _next_cough()


func _on_attempt_started(_index: int, _quick: bool) -> void:
	reset()


func _next_cough() -> float:
	var seed_value := 0
	var field := get_tree().get_first_node_in_group("loot_field") if is_inside_tree() else null
	if field != null:
		seed_value = int(field.get("loot_seed_used"))
	if tune_cough_interval <= 0.0:
		return INF
	return Thirst.cough_interval(seed_value, coughs, tune_cough_interval)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("use") and _player != null:
		start_drink()


func _physics_process(delta: float) -> void:
	if _player == null:
		return
	_clock += delta
	var before := band()
	thirst = Thirst.step(thirst, delta, tune_thirst_full_time, tune_thirsty_at, tune_parched_at)
	if band() != before:
		Events.thirst_band_changed.emit(_player, band())
		if band() > _worst_band:
			_worst_band = band()
			_worst_at = _clock
	_step_cough(delta)
	_step_drink(delta)
	_update_icon()


func _step_cough(delta: float) -> void:
	if tune_cough_interval <= 0.0:
		return
	var r := Thirst.cough_step(cough_left, delta, band())
	cough_left = float(r["left"])
	if bool(r["telegraph"]):
		_telegraph_left = Thirst.COUGH_TELEGRAPH + 0.3
		Events.player_cough_telegraphed.emit(_player)
	if bool(r["cough"]):
		coughs += 1
		Events.player_coughed.emit(_player, tune_cough_noise)
		if tune_cough_noise > 0.0:
			Events.noise_emitted.emit(_player.global_position, tune_cough_noise, _player)
		cough_left = _next_cough()
	_telegraph_left = maxf(_telegraph_left - delta, 0.0)
	if _label != null and is_instance_valid(_label):
		_label.visible = _telegraph_left > 0.0


## Začne pít (F): předmět v ruce s `hydration` > 0, jinak kohoutek v dosahu; jinak gesto „nejde“ (pravidlo 28).
func start_drink() -> bool:
	if is_drinking() or _blocked():
		return false
	var melee: Node = _player.get("melee")
	var item: Node3D = melee.call("hand_item") if melee != null and melee.has_method("hand_item") else null
	if item != null and item.get("data") != null and float((item.get("data") as ItemData).hydration) > 0.0:
		_begin(&"item", item)
		return true
	if _tap_near() != null and _tap_on():
		_begin(&"tap", null)
		return true
	_player.call("deny", 3)
	return false


func _blocked() -> bool:
	if bool(_player.call("is_grabbed")) or bool(_player.call("is_recovering")) or bool(_player.call("is_vaulting")):
		return true
	var melee: Node = _player.get("melee")
	return melee != null and (bool(melee.call("is_swinging")) or bool(melee.call("is_picking_up")))


func _begin(source: StringName, item: Node3D) -> void:
	drink_left = tune_drink_time
	drink_source = source
	_drink_item = item


func _step_drink(delta: float) -> void:
	if not is_drinking():
		return
	var velocity: Vector3 = _player.get("velocity")
	var fast := Vector2(velocity.x, velocity.z).length() > float(_player.get("tune_sneak_speed")) + 0.3
	var melee: Node = _player.get("melee")
	var changed: bool = drink_source == &"item" and (melee == null or melee.call("hand_item") != _drink_item)
	if _blocked() or fast or changed or (drink_source == &"tap" and not (_tap_near() != null and _tap_on())):
		# Zrušeno bez ztráty předmětu (tabulka 34).
		drink_left = 0.0
		_drink_item = null
		return
	drink_left = maxf(drink_left - delta, 0.0)
	if drink_left > 0.0:
		return
	var before := float(thirst["value"])
	if drink_source == &"item":
		var data := _drink_item.get("data") as ItemData
		thirst = Thirst.drink(thirst, data.hydration, tune_thirsty_at, tune_parched_at)
		melee.call("consume_hand")
	else:
		thirst = Thirst.drink_all(thirst, tune_thirsty_at, tune_parched_at)
	drinks += 1
	_drink_item = null
	cough_left = _next_cough()
	Events.player_drank.emit(_player, drink_source, before - float(thirst["value"]))
	Events.thirst_band_changed.emit(_player, band())


func _tap_near() -> Node3D:
	for node in get_tree().get_nodes_in_group("interactable"):
		var tap := node as Node3D
		if tap != null and tap.has_meta("water_tap"):
			if Vector2(tap.global_position.x - _player.global_position.x,
					tap.global_position.z - _player.global_position.z).length() <= tune_tap_radius:
				return tap
	return null


func _tap_on() -> bool:
	var field := get_tree().get_first_node_in_group("loot_field")
	return field != null and bool(field.call("tap_on"))


func _update_icon() -> void:
	if _icon == null:
		return
	match band():
		Thirst.Band.THIRSTY:
			_icon.color = Color(0.85, 0.7, 0.2, 0.9)
			_icon_label.text = "žízeň"
		Thirst.Band.PARCHED:
			_icon.color = Color(0.8, 0.2, 0.15, 0.95)
			_icon_label.text = "VYSCHLÝ"
		_:
			_icon.color = Color(0.2, 0.4, 0.6, 0.35)
			_icon_label.text = "voda"
	if is_drinking():
		_icon_label.text = "pije…"


## Řádek pro F3 (pravidlo 33).
func debug_text() -> String:
	return "žízeň %.0f (%s) kašel za %s s, kašlů %d, napití %d%s" % [float(thirst["value"]),
		Thirst.band_name(band()), "–" if band() != Thirst.Band.PARCHED else "%.0f" % cough_left, coughs, drinks,
		" [pije]" if is_drinking() else ""]


## Pro záznam pokusu: nejhorší pásmo a kdy (s od začátku) hráč poprvé dosáhl.
func record() -> Dictionary:
	return {"band": band(), "value": snappedf(float(thirst["value"]), 0.1), "worst": _worst_band,
		"worst_at": snappedf(_worst_at, 0.1), "coughs": coughs, "drinks": drinks}
