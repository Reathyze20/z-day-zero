class_name PickupItem
extends Node3D
## Předmět na zemi nebo v ruce (0.0.3d Obrana, docs/design/obrana.md, pravidla 4–8, 25–27).
## Greybox: kvádr (válec u skla a plastu) v rozměrech `data.size`, barva podle materiálu.
## Skupina `item`; kdo ho sebere, si ho přivěsí na ruku. F4 (`reset`) ho vrátí na místo.

const Item := preload("res://scripts/items/item_data.gd")
const Melee := preload("res://scripts/player/melee_logic.gd")

## Barva greyboxu podle materiálu (není to finální grafika, jen rozlišení).
const MATERIAL_COLORS: Dictionary = {
	Item.MaterialKind.WOOD: Color(0.55, 0.36, 0.2),
	Item.MaterialKind.STEEL: Color(0.62, 0.66, 0.72),
	Item.MaterialKind.CAST_IRON: Color(0.18, 0.18, 0.2),
	Item.MaterialKind.GLASS: Color(0.25, 0.55, 0.3),
	Item.MaterialKind.PLASTIC: Color(0.95, 0.75, 0.15),
}
const CRACK_COLOR: Color = Color(0.9, 0.12, 0.1)

@export var data: ItemData

## Kolik zásahů už předmět dostal (výdrž = vypočtená výdrž − zásahy). Přepočítá se živě s F1.
var hits: int = 0
## Kdo předmět drží (null = leží na zemi).
var holder: Node3D = null
var broken: bool = false

var _mesh: MeshInstance3D
var _material: StandardMaterial3D
var _label: Label3D
var _home_parent: Node
var _home_transform: Transform3D
## Hráči, kteří mají předmět právě jako kandidáta na sebrání (co-op: každý svůj).
var _prompted_by: Dictionary = {}
var _cracking: bool = false


func _ready() -> void:
	add_to_group("item")
	_home_parent = get_parent()
	_home_transform = transform
	_build()


func _build() -> void:
	_material = StandardMaterial3D.new()
	_mesh = MeshInstance3D.new()
	_mesh.name = "Mesh"
	_mesh.mesh = _make_mesh()
	_mesh.material_override = _material
	_mesh.position.y = data.size.y * 0.5 if data != null else 0.0
	add_child(_mesh)
	_label = Label3D.new()
	_label.name = "Prompt"
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 40
	_label.outline_size = 8
	_label.pixel_size = 0.005
	_label.text = "E: vzít %s" % (data.prompt_name if data != null else "?")
	_label.position.y = (data.size.y if data != null else 0.0) + 0.5
	_label.visible = false
	add_child(_label)
	_apply_color()


## Kvádr, u skla a plastu (láhev, kýbl) válec se stejnými rozměry.
func _make_mesh() -> Mesh:
	if data == null:
		return BoxMesh.new()
	if data.material == Item.MaterialKind.GLASS or data.material == Item.MaterialKind.PLASTIC:
		var cyl := CylinderMesh.new()
		cyl.top_radius = minf(data.size.x, data.size.z) * 0.5
		cyl.bottom_radius = cyl.top_radius
		cyl.height = data.size.y
		return cyl
	var box := BoxMesh.new()
	box.size = data.size
	return box


## Zbývající výdrž při vypočtené výdrži `full` (pravidlo 25).
func durability_left(full: int) -> int:
	return maxi(0, full - hits)


## Zásah ubere bod výdrže; vrací true, když se předmět právě rozbil.
func register_hit(full: int) -> bool:
	hits = full - Melee.wear(durability_left(full))
	update_cracking(full)
	return Melee.is_broken(durability_left(full))


## Varovné zčervenání „praská“ (výdrž ≤ 25 %, nejméně 1).
func update_cracking(full: int) -> void:
	var cracking := Melee.is_cracking(durability_left(full), full)
	if cracking != _cracking:
		_cracking = cracking
		_apply_color()


func _apply_color() -> void:
	if _material == null or data == null:
		return
	_material.albedo_color = CRACK_COLOR if _cracking else MATERIAL_COLORS.get(data.material, Color.WHITE)


## Popisek „E: vzít …“ nad předmětem v dosahu (pravidlo 8). Svítí, dokud ho chce aspoň jeden hráč.
func set_prompt(by: Node, on: bool) -> void:
	if on and holder == null and not broken:
		_prompted_by[by] = true
	else:
		_prompted_by.erase(by)
	if _label != null:
		_label.visible = not _prompted_by.is_empty()


## Leží na zemi a jde sebrat?
func is_available() -> bool:
	return holder == null and not broken and is_inside_tree() and visible


## Vezme do ruky: přivěsí na `hand`, nejdelší rozměr míří dopředu (-Z) od ruky.
func attach_to(hand: Node3D, by: Node3D) -> void:
	holder = by
	visible = true
	_prompted_by.clear()
	_label.visible = false
	reparent(hand, false)
	transform = Transform3D(_hold_basis(), Vector3.ZERO)
	# Mesh je vycentrovaný ve výšce size.y/2 nad počátkem; v ruce se posune tak, aby držadlo
	# bylo v ruce a zbytek mířil dopředu.
	var length := data.length() if data != null else 0.0
	_mesh.position = _hold_basis().inverse() * Vector3(0.0, 0.0, -length * 0.4)


## Uloží do batohu (0.0.6): skryté pod `parent`, drží se, nerozbíjí se a nejde ho sebrat ze země.
func stash(by: Node3D, parent: Node) -> void:
	holder = by
	visible = false
	_prompted_by.clear()
	if _label != null:
		_label.visible = false
	if get_parent() != parent:
		reparent(parent, false)


## Položí k nohám: zpět pod původního rodiče na `at` (výška země), ve výchozím natočení.
func drop_at(at: Vector3) -> void:
	holder = null
	reparent(_home_parent, false)
	transform = Transform3D(_home_transform.basis, Vector3.ZERO)
	global_position = at
	_mesh.position = Vector3(0.0, data.size.y * 0.5 if data != null else 0.0, 0.0)


## Kde by předmět ležel po `drop_at(at)`: střed kvádru `size` ve výchozím natočení (BUG-18,
## dotaz na překryv se zdí).
func ground_transform(at: Vector3) -> Transform3D:
	var rest_basis := _home_transform.basis
	var parent_3d := _home_parent as Node3D
	if parent_3d != null:
		rest_basis = parent_3d.global_basis * rest_basis
	var height := data.size.y * 0.5 if data != null else 0.0
	return Transform3D(rest_basis, Vector3(at.x, at.y + height, at.z))


## Rozbití (pravidlo 25): zmizí z ruky; vrátí se až s resetem F4.
func break_apart() -> void:
	broken = true
	holder = null
	visible = false
	reparent(_home_parent, false)
	_prompted_by.clear()
	_label.visible = false


## Reset pokusu (F4, pravidlo 27): zpět na výchozí místo s plnou výdrží.
func reset() -> void:
	holder = null
	broken = false
	hits = 0
	_cracking = false
	_prompted_by.clear()
	if get_parent() != _home_parent:
		reparent(_home_parent, false)
	transform = _home_transform
	visible = true
	if _mesh != null:
		_mesh.position = Vector3(0.0, data.size.y * 0.5 if data != null else 0.0, 0.0)
	if _label != null:
		_label.visible = false
	_apply_color()


## Natočení v ruce: nejdelší osa `size` míří do -Z.
func _hold_basis() -> Basis:
	if data == null:
		return Basis.IDENTITY
	var s := data.size
	if s.y >= s.x and s.y >= s.z:
		return Basis(Vector3.RIGHT, -PI * 0.5)  # +Y → -Z
	if s.x >= s.z:
		return Basis(Vector3.UP, PI * 0.5)  # +X → -Z
	return Basis.IDENTITY
