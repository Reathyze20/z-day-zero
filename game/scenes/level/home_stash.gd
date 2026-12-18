extends Node3D
## Police doma (docs/design/zivost_z_knih.md, bod 5, greybox): předmět, který hráč položí (G) do
## `tune_stash_home_radius` m od domova, se uloží na první volný slot mřížky a zůstane tam vidět jako
## svůj kvádr; zvednutí slot uvolní. Po `tune_stash_slots` slotech zůstanou další věci tam, kde leží,
## a počítají se jen v počtu. Nic nespotřebovává, nemění nosnost ani hluk.
## Trvalost přes `BuildingDiff` zatím není (jen za běhu scény).

const Stash := preload("res://scripts/home/stash_logic.gd")
const PickupItem := preload("res://scenes/items/pickup_item.gd")
## Rozměr police (šířka, –, hloubka) v metrech.
const SHELF_DIMS: Vector3 = Vector3(5.0, 0.0, 2.5)

@export_range(8, 48, 1) var tune_stash_slots: int = 24
@export_range(2.0, 8.0, 0.5) var tune_stash_home_radius: float = 5.0

## Obsazení slotů (PickupItem nebo null) a věci mimo police (jen v počtu).
var _slots: Array = []
var _extra: Array = []
var _label: Label3D


func _ready() -> void:
	add_to_group("tunable")
	add_to_group("home_stash")
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 48
	_label.pixel_size = 0.01
	_label.position = Vector3(0.0, 1.8, 0.0)
	add_child(_label)
	Events.item_dropped.connect(_on_dropped)
	_refresh()


## Počet věcí na polici.
func stored_count() -> int:
	return _slots.filter(func(i: Variant) -> bool: return i != null).size()


## Kolik věcí se nevešlo (jen počet).
func overflow_count() -> int:
	return _extra.size()


func _on_dropped(player: Node3D, item: Node3D) -> void:
	var pickup := item as PickupItem
	if pickup == null or player == null:
		return
	_refresh()
	if not Stash.near_home(player.global_position, global_position, tune_stash_home_radius):
		return
	var occupied: Array = _slots.map(func(i: Variant) -> bool: return i != null)
	var idx := Stash.next_free(occupied, tune_stash_slots)
	if idx < 0:
		if not _extra.has(pickup):
			_extra.append(pickup)
		_update_label()
		return
	while _slots.size() <= idx:
		_slots.append(null)
	_slots[idx] = pickup
	var origin := Vector3(global_position.x, pickup.global_position.y, global_position.z)
	pickup.drop_at(Stash.slot_pos(idx, tune_stash_slots, origin, SHELF_DIMS))
	_update_label()


## Uvolní sloty věcí, které hráč zvedl nebo které zmizely (F4 reset, rozbití).
func _refresh() -> void:
	for i in _slots.size():
		var it: Variant = _slots[i]
		if it != null and not _still_there(it as PickupItem):
			_slots[i] = null
	_extra = _extra.filter(func(i: Variant) -> bool: return _still_there(i as PickupItem))
	_update_label()


func _still_there(it: PickupItem) -> bool:
	return is_instance_valid(it) and it.holder == null and not it.broken


func _process(_delta: float) -> void:
	_refresh()


func _update_label() -> void:
	if _label == null:
		return
	var text := "Police %d/%d" % [stored_count(), tune_stash_slots]
	if _extra.size() > 0:
		text += " (+%d)" % _extra.size()
	_label.text = text
