class_name LootContainer
extends Node3D
## Kontejner s obsahem (0.0.6 Loot a potřeby, docs/design/loot.md, pravidla 10–15). Greybox kvádr s barevnou horní
## plochou podle druhu (`LootRules.KINDS`). Hráč drží E v dosahu: pruh se plní, při začátku a konci vzniká hluk,
## po dokončení se obsah vysype jako obyčejné `pickup_item`. Obsah je čistá funkce seedu (`LootRules.roll`).

const Rules := preload("res://scripts/loot/loot_rules.gd")
const Search := preload("res://scripts/loot/search_logic.gd")
const LootState := preload("res://scripts/loot/loot_state.gd")
const PickupItemScene := preload("res://scenes/items/pickup_item.tscn")

const SPILL_RADIUS: float = 0.9
const PROMPT_RANGE_EXTRA: float = 1.5
const BAR_LENGTH: int = 10

## Identifikátor (stabilní, klíč stavu), druh a zóna šíření (háček pro 0.0.9a).
var container_id: String = ""
var kind: StringName = &"popelnice"
var zone_id: int = 0
## Pole s laděním a seedem (`LootField`, uzel „Loot“).
var field: Node = null

var progress: float = 0.0
var searched: bool = false
var searching_player: Node3D = null
## Pevný obsah (výdejní pult, `LootRules.FIXED`); neprázdný přebíjí losování.
var fixed_items: Array[StringName] = []

var _body: MeshInstance3D
var _top: MeshInstance3D
var _label: Label3D
var _material: StandardMaterial3D
var _top_material: StandardMaterial3D
var _started: bool = false
var _cancel_until_release: bool = false
var _size: Vector3 = Vector3.ONE
## Druhá strana pravidla 14: po prohledání se ukáže, co se našlo (nebo že je prázdno).
var _result_text: String = ""


## Vytvoří kontejner na místě; volá `LootField`.
func setup(id: String, kind_name: StringName, zone: int, owner_field: Node) -> void:
	container_id = id
	kind = kind_name
	zone_id = zone
	field = owner_field
	name = id


func _ready() -> void:
	add_to_group("container")
	add_to_group("bump_prop")
	var row := Rules.kind_row(kind)
	_size = row["size"] as Vector3
	_material = StandardMaterial3D.new()
	_material.albedo_color = (row["color"] as Color).darkened(0.35)
	_body = MeshInstance3D.new()
	_body.name = "Body"
	var box := BoxMesh.new()
	box.size = _size
	_body.mesh = box
	_body.material_override = _material
	_body.position.y = _size.y * 0.5
	add_child(_body)
	_top_material = StandardMaterial3D.new()
	_top_material.albedo_color = row["color"] as Color
	_top = MeshInstance3D.new()
	_top.name = "Top"
	var plate := BoxMesh.new()
	plate.size = Vector3(_size.x * 0.9, 0.04, _size.z * 0.9)
	_top.mesh = plate
	_top.material_override = _top_material
	_top.position.y = _size.y + 0.02
	add_child(_top)
	_label = Label3D.new()
	_label.name = "Prompt"
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 40
	_label.outline_size = 8
	_label.pixel_size = 0.005
	_label.position.y = _size.y + 0.6
	_label.visible = false
	add_child(_label)
	Events.attempt_started.connect(_on_attempt_started)


## Dosah hledání od `from` (vodorovně, od okraje kvádru, nejméně 0).
func edge_distance(from: Vector3) -> float:
	return maxf(Vector2(from.x - global_position.x, from.z - global_position.z).length()
		- maxf(_size.x, _size.z) * 0.5, 0.0)


## Jde tento kontejner ještě prohledat?
func is_searchable() -> bool:
	return not searched and not Rules.is_obvious_empty(kind)


## Nejbližší prohledatelný kontejner do `radius` od `from` ve stromu `tree`, null = žádný.
static func nearest(tree: SceneTree, from: Vector3, radius: float) -> LootContainer:
	var best: LootContainer = null
	var best_d := radius
	for node in tree.get_nodes_in_group("container"):
		var c := node as LootContainer
		if c == null or not c.is_searchable():
			continue
		var d := c.edge_distance(from)
		if d <= best_d:
			best_d = d
			best = c
	return best


func _physics_process(delta: float) -> void:
	var players := get_tree().get_nodes_in_group("player")
	var nearest_player: Node3D = null
	var near_d := INF
	for node in players:
		var player := node as Node3D
		if player == null:
			continue
		var melee: Node = player.get("melee")
		var radius := float(melee.get("tune_pickup_radius")) if melee != null else 1.5
		var d := edge_distance(player.global_position)
		if d <= radius + PROMPT_RANGE_EXTRA and d < near_d:
			near_d = d
			nearest_player = player
	_update_label(nearest_player, near_d)
	if not is_searchable():
		return
	_step_search(players, delta)


func _step_search(players: Array, delta: float) -> void:
	var searcher: Node3D = null
	var active := false
	for node in players:
		var player := node as Node3D
		if player == null:
			continue
		var melee: Node = player.get("melee")
		var radius := float(melee.get("tune_pickup_radius")) if melee != null else 1.5
		if edge_distance(player.global_position) > radius:
			continue
		# Hráč drží E; pozor, ať E nepatří zvednutí věci (`Melee` má přednost, když je blíž předmět).
		var holding := Input.is_action_pressed("interact")
		if not holding:
			_cancel_until_release = false
		if Input.is_action_just_pressed("attack"):
			# Útok hledání zruší a úder se provede (tabulka 34); postup zůstává.
			_cancel_until_release = true
		var blocked := _cancel_until_release or bool(player.call("is_grabbed")) or bool(player.call("is_recovering")) \
			or bool(player.call("is_vaulting")) or _player_busy(melee)
		var velocity: Vector3 = player.get("velocity")
		var moving := Search.moving(Vector2(velocity.x, velocity.z).length())
		var door := melee != null and melee.has_method("door_in_use") and bool(melee.call("door_in_use"))
		if Search.e_searches(holding, blocked, _item_nearer(player, melee, radius), door):
			searcher = player
			active = not moving
			break
	var total := Search.duration(_f("search_time", 2.0), float(Rules.kind_row(kind)["mult"]))
	var step := Search.step(progress, delta, active, total)
	progress = float(step["progress"])
	if searcher != null and searching_player != searcher:
		searching_player = searcher
	if searcher == null:
		searching_player = null
	if bool(step["started"]):
		_started = true
		_make_noise(searcher, &"began")
	if bool(step["done"]):
		_finish(searcher)


## Je hráč zaneprázdněn úderem, sebráním nebo nápřahem (pak nehledá)?
func _player_busy(melee: Node) -> bool:
	if melee == null:
		return false
	return bool(melee.call("is_swinging")) or bool(melee.call("is_picking_up")) or bool(melee.call("is_aiming"))


## Leží blíž než tento kontejner nějaká věc k sebrání? Pak E patří jí.
func _item_nearer(player: Node3D, melee: Node, radius: float) -> bool:
	if melee == null:
		return false
	var own := edge_distance(player.global_position)
	for node in get_tree().get_nodes_in_group("item"):
		var item := node as Node3D
		if item == null or not item.has_method("is_available") or not item.call("is_available"):
			continue
		var d := Vector2(player.global_position.x - item.global_position.x,
			player.global_position.z - item.global_position.z).length()
		if d <= radius and d < own:
			return true
	return false


func _f(key: String, fallback: float) -> float:
	if field != null:
		var v: Variant = field.get("tune_" + key)
		if v != null:
			return float(v)
	return fallback


func _make_noise(source: Node3D, phase: StringName) -> void:
	var radius := Search.noise_radius(_f("search_noise", 5.0), float(Rules.kind_row(kind)["noise_mult"]))
	if radius > 0.0:
		Events.noise_emitted.emit(global_position, radius, source)
	Events.container_search.emit(source, container_id, kind, phase, radius)


## Dokončení (pravidla 12–14): hluk, vysypání obsahu, stav `searched`.
func _finish(by: Node3D) -> void:
	searched = true
	progress = 1.0
	_started = false
	searching_player = null
	_make_noise(by, &"done")
	var richness := 1.0
	var seed_value := 0
	var fill := 0.45
	if field != null and field.has_method("richness_at"):
		richness = float(field.call("richness_at", global_position, zone_id))
		seed_value = int(field.get("loot_seed_used"))
		fill = _f("loot_fill", 0.45)
	var ids: Array[StringName] = fixed_items if not fixed_items.is_empty() \
		else Rules.contents(seed_value, container_id, kind, richness, fill)
	var spilled: Array[String] = []
	var points := Rules.spill_points(global_position, ids.size(), SPILL_RADIUS, _spill_start())
	for i in ids.size():
		_spill(String(ids[i]), points[i])
		spilled.append(String(ids[i]))
	LootState.set_state(container_id, LootState.State.SEARCHED, spilled)
	Events.container_state_changed.emit(container_id, LootState.State.SEARCHED)
	Events.container_spilled.emit(by, container_id, kind, spilled)
	_result_text = "prázdné" if spilled.is_empty() else "nalezeno: %s" % ", ".join(_names(spilled))
	_apply_searched_look()


## Úhel, od kterého se předměty rozloží (stabilní podle id, ať se nepřekrývají mezi kontejnery).
func _spill_start() -> float:
	return float(absi(hash(container_id)) % 628) / 100.0


func _names(ids: Array[String]) -> Array[String]:
	var result: Array[String] = []
	for id in ids:
		var item := load("res://data/items/%s.tres" % id) as ItemData
		result.append(item.display_name if item != null else id)
	return result


func _spill(id: String, at: Vector3) -> void:
	var data := load("res://data/items/%s.tres" % id) as ItemData
	if data == null:
		push_warning("LootContainer: neznámý předmět %s" % id)
		return
	var item := PickupItemScene.instantiate()
	item.set("data", data)
	item.set_meta("spilled", true)
	get_parent().add_child(item)
	(item as Node3D).global_position = Vector3(at.x, 0.0, at.z)


func _apply_searched_look() -> void:
	_material.albedo_color = Color(0.3, 0.3, 0.3)
	_top_material.albedo_color = Color(0.4, 0.4, 0.4)


func _update_label(player: Node3D, distance: float) -> void:
	if player == null:
		_label.visible = false
		return
	var row := Rules.kind_row(kind)
	if Rules.is_obvious_empty(kind):
		_label.text = "prázdná police"
	elif searched:
		_label.text = _result_text
	elif progress > 0.0 and searching_player != null:
		var filled := int(round(progress * BAR_LENGTH))
		_label.text = "[%s%s]" % ["#".repeat(filled), "-".repeat(BAR_LENGTH - filled)]
	elif progress > 0.0:
		_label.text = "E: pokračovat (%s)" % row["label"]
	else:
		_label.text = "E (držet): prohledat %s" % row["label"]
	_label.visible = distance < INF


## Reset pokusu: kontejner je zase zavřený, spilled předměty uklidí `LootField`.
func reset() -> void:
	progress = 0.0
	searched = false
	searching_player = null
	_started = false
	_cancel_until_release = false
	_result_text = ""
	var row := Rules.kind_row(kind)
	_material.albedo_color = (row["color"] as Color).darkened(0.35)
	_top_material.albedo_color = row["color"] as Color


func _on_attempt_started(_index: int, _quick: bool) -> void:
	reset()
