class_name Inventory
extends Node
## Batoh hráče (0.0.6 Loot a potřeby, docs/design/loot.md, pravidla 3–7, 31). Dítě hráče, vytváří ho `Player._ready`.
## Drží uložené předměty (`PickupItem`), `tune_*` nesení a HUD (osm čtverců, ruka). Co udělá E, 1–8 a G, rozhoduje
## `Melee` podle `InventoryLogic`; tady je stav, zpomalení nákladem a vykreslení.

const Carry := preload("res://scripts/items/carry.gd")
const InvLogic := preload("res://scripts/loot/inventory_logic.gd")
const PickupItem := preload("res://scenes/items/pickup_item.gd")

const MAX_SLOTS: int = 8
const HUD_SLOT_SIZE: float = 54.0

## Počet míst batohu (pravidlo 3), váha se nesčítá.
@export_range(1, 8, 1) var tune_pack_slots: int = 8
## Nejdelší rozměr (m) a hmotnost (kg) předmětu, který ještě jde do batohu (pravidlo 2).
@export_range(0.2, 2.0, 0.05) var tune_pack_max_length: float = 0.8
@export_range(0.5, 20.0, 0.5) var tune_pack_max_mass: float = 4.0
## Od jaké hmotnosti (kg) se předmět už jen tlačí.
@export_range(5.0, 200.0, 1.0) var tune_push_only_mass: float = 25.0
## Násobič rychlosti s nákladem v rukou a podlaha násobiče se zraněním (pravidlo 6).
@export_range(0.5, 1.0, 0.01) var tune_hands_slow: float = 0.85
@export_range(0.5, 1.0, 0.01) var tune_slow_floor: float = 0.75
## Za jak dlouho je zbraň z batohu použitelná (pravidlo 5).
@export_range(0.0, 1.0, 0.05) var tune_draw_time: float = 0.3

## Uložené předměty (`PickupItem` nebo null), vždy MAX_SLOTS prvků; použitelných je prvních `tune_pack_slots`.
var slots: Array = InvLogic.empty_slots(MAX_SLOTS)
## Zbývající čas přebírání zbraně z batohu (s), úder v té době `Melee` zapamatuje.
var draw_left: float = 0.0

var _player: Node3D
var _hud: CanvasLayer
var _cells: Array[ColorRect] = []
var _cell_labels: Array[Label] = []
var _hand_cell: ColorRect
var _hand_label: Label
var _signature: String = ""
var _flash: Array[float] = []


func _ready() -> void:
	add_to_group("tunable")
	_player = get_parent() as Node3D
	_flash.resize(MAX_SLOTS)
	_flash.fill(0.0)
	if _player != null and _player.has_method("is_grabbed"):
		_build_hud()
	set_process_unhandled_input(true)


## Parametry třídy nesení z `tune_*` pro `Carry`.
func carry_params() -> Dictionary:
	return {"pack_max_length": tune_pack_max_length, "pack_max_mass": tune_pack_max_mass,
		"push_only_mass": tune_push_only_mass}


## Použitelná místa batohu (kopie prvních `tune_pack_slots`).
func view() -> Array:
	return slots.slice(0, clampi(tune_pack_slots, 1, MAX_SLOTS))


## Uloží `item` na místo `index` (skryje ho v batohu).
func stash(item: PickupItem, index: int) -> void:
	slots[index] = item
	item.stash(_player, self)
	_changed()


## Uvolní místo `index` (předmět si vzal někdo jiný, např. ruka).
func clear_slot(index: int) -> void:
	slots[index] = null
	_changed()


## Násobič rychlosti: zranění (`wounded`) a případně náklad v rukou.
func speed_mult(wounded: float, carrying_cargo: bool) -> float:
	return Carry.speed_mult(carrying_cargo, wounded, tune_hands_slow, tune_slow_floor)


## Reset pokusu (F4): batoh prázdný; předměty samotné vrací `reset` ve skupině `item`.
func reset() -> void:
	slots = InvLogic.empty_slots(MAX_SLOTS)
	draw_left = 0.0
	_changed()


func count() -> int:
	return InvLogic.count(view())


func _changed() -> void:
	Events.inventory_changed.emit(_player)


func _unhandled_input(event: InputEvent) -> void:
	if _player == null:
		return
	for i in MAX_SLOTS:
		if event.is_action_pressed("slot_%d" % (i + 1)):
			var melee: Node = _player.get("melee")
			if melee != null and melee.has_method("swap_slot"):
				if i < tune_pack_slots:
					_flash[i] = 0.15
					melee.call("swap_slot", i)
			return


func _process(delta: float) -> void:
	for i in MAX_SLOTS:
		_flash[i] = maxf(_flash[i] - delta, 0.0)
	_refresh_hud()


# --- HUD (pravidlo 31): greybox čtverce, žádné číslo váhy ani zdraví ----------------------------

func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.name = "InventoryHud"
	_hud.layer = 5
	add_child(_hud)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(root)
	var row := HBoxContainer.new()
	row.name = "Row"
	row.add_theme_constant_override("separation", 6)
	row.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	row.offset_top = -80.0
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(row)
	_hand_cell = _make_cell(row, Vector2(HUD_SLOT_SIZE * 1.3, HUD_SLOT_SIZE * 1.3))
	_hand_label = _hand_cell.get_child(0) as Label
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(14.0, 1.0)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(gap)
	for i in MAX_SLOTS:
		var cell := _make_cell(row, Vector2(HUD_SLOT_SIZE, HUD_SLOT_SIZE))
		_cells.append(cell)
		_cell_labels.append(cell.get_child(0) as Label)


func _make_cell(parent: Control, size: Vector2) -> ColorRect:
	var cell := ColorRect.new()
	cell.custom_minimum_size = size
	cell.color = Color(0.1, 0.1, 0.1, 0.55)
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := Label.new()
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 14)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(label)
	parent.add_child(cell)
	return cell


func _refresh_hud() -> void:
	if _hud == null:
		return
	var melee: Node = _player.get("melee")
	var hand: Variant = null
	if melee != null:
		hand = melee.get("carried")
		if hand == null:
			hand = melee.get("held")
	_paint(_hand_cell, _hand_label, hand as PickupItem, false, 0.0)
	for i in MAX_SLOTS:
		_cells[i].visible = i < tune_pack_slots
		_paint(_cells[i], _cell_labels[i], slots[i] as PickupItem, true, _flash[i], i + 1)


func _paint(cell: ColorRect, label: Label, item: PickupItem, numbered: bool, flash: float, number: int = 0) -> void:
	var base := Color(0.1, 0.1, 0.1, 0.55)
	var text := str(number) if numbered else "ruka"
	if item != null and is_instance_valid(item) and item.data != null:
		base = (PickupItem.MATERIAL_COLORS.get(item.data.material, Color.WHITE) as Color).darkened(0.25)
		base.a = 0.9
		text = ("%d\n%s" % [number, item.data.display_name.left(5)]) if numbered else item.data.display_name.left(6)
	cell.color = base.lightened(flash * 4.0) if flash > 0.0 else base
	label.text = text
