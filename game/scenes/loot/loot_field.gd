class_name LootField
extends Node
## Rozmístění kontejnerů a ladění loot systému (0.0.6, docs/design/loot.md, pravidla 16–21). Uzel „Loot“ ve skupině
## `tunable`: sem patří `tune_*` hledání a štědrosti, seed pokusu a domovský bod (`HomeAnchor`, skupina `home`).

const Rules := preload("res://scripts/loot/loot_rules.gd")
const LootState := preload("res://scripts/loot/loot_state.gd")
const WaterSupply := preload("res://scripts/loot/water_supply.gd")
const WATER_TAP_POSITION := Vector2(11.5, 13.5)

## Doba hledání základního kontejneru (s) a jeho hluk (m) při začátku a konci (pravidla 11, 12).
@export_range(0.5, 6.0, 0.1) var tune_search_time: float = 2.0
@export_range(0.0, 15.0, 0.5) var tune_search_noise: float = 5.0
## Pravděpodobnost plného místa a vliv vzdálenosti od domova (pravidlo 17).
@export_range(0.0, 1.0, 0.01) var tune_loot_fill: float = 0.45
@export_range(0.0, 2.0, 0.05) var tune_loot_distance_bonus: float = 0.5
## Násobiče štědrosti podle stavu zóny (pravidlo 18, háček pro 0.0.9a).
@export_range(0.0, 1.0, 0.05) var tune_zone_mult_nervous: float = 0.85
@export_range(0.0, 1.0, 0.05) var tune_zone_mult_chaos: float = 0.5
## Pevný seed obsahu (0 = nový náhodný při každém pokusu, pravidlo 21).
@export var loot_seed: int = 0
## Scéna bez šíření (aréna, bez `UtilityDirector`): true = kohoutek teče vždy, false = nikdy (0.0.9b).
@export var tap_always_on: bool = true

## Seed právě běžícího pokusu.
var loot_seed_used: int = 0
## Domovský bod (kde se začíná a skládá hromada) a nejvzdálenější bod výřezu.
var home_position: Vector3 = Vector3.ZERO
var max_distance: float = 30.0
## Stav zóny pro `zone_id` (háček: 0.0.9a nahradí voláním šíření). Výchozí klid.
var zone_state_provider: Callable = Callable()

## Čas od začátku pokusu (s), z něj se pozná, jestli teče kohoutek (`WaterSupply`).
var run_time: float = 0.0

var _containers: Array[LootContainer] = []
var _tap: Node3D
var _tap_label: Label3D
var _player_floor: int = 0
var _drip_in: float = 1.0


func _ready() -> void:
	add_to_group("tunable")
	add_to_group("loot_field")
	_new_seed()
	Events.attempt_started.connect(_on_attempt_started)
	Events.player_room_changed.connect(_on_player_room_changed)


## Postaví kontejnery z tabulky `[X, Z, id, druh]` pod `parent` a domovskou značku v `home`.
func build(parent: Node3D, entries: Array, home: Vector3, farthest: float) -> void:
	home_position = home
	max_distance = farthest
	var anchor := Marker3D.new()
	anchor.name = "HomeAnchor"
	anchor.position = home
	anchor.add_to_group("home")
	parent.add_child(anchor)
	_build_tap(parent)
	for entry: Array in entries:
		var container := LootContainer.new()
		container.setup(String(entry[2]), StringName(entry[3]), 0, self)
		container.position = Vector3(float(entry[0]), 0.0, float(entry[1]))
		parent.add_child(container)
		_containers.append(container)


## Kohoutek u domova (pravidlo 29): modrý sloupek ve skupině `interactable`.
func _build_tap(parent: Node3D) -> void:
	_tap = Node3D.new()
	_tap.name = "WaterTap"
	_tap.position = Vector3(WATER_TAP_POSITION.x, 0.0, WATER_TAP_POSITION.y)
	_tap.add_to_group("interactable")
	_tap.set_meta("water_tap", true)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.25, 1.0, 0.25)
	mesh.mesh = box
	mesh.position.y = 0.5
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.2, 0.45, 0.8)
	mesh.material_override = material
	_tap.add_child(mesh)
	_tap_label = Label3D.new()
	_tap_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tap_label.no_depth_test = true
	_tap_label.font_size = 40
	_tap_label.outline_size = 8
	_tap_label.pixel_size = 0.005
	_tap_label.position.y = 1.5
	_tap_label.visible = false
	_tap.add_child(_tap_label)
	parent.add_child(_tap)


## Teče kohoutek právě teď?
func tap_on() -> bool:
	var d := _utility()
	var zone: StringName = d.call("zone_at", _tap_world()) if d != null else &""
	return WaterSupply.is_on(zone, _player_floor, run_time, d.call("ctx") if d != null else {}, tap_always_on)


func _utility() -> Node:
	return get_tree().get_first_node_in_group("utility_director") if is_inside_tree() else null


func _tap_world() -> Vector3:
	return _tap.global_position if _tap != null else Vector3(WATER_TAP_POSITION.x, 0.0, WATER_TAP_POSITION.y)


## Patro hráče (venku −1 = přízemí) určuje, kterému patru patří kohoutek (pravidlo 14).
func _on_player_room_changed(_player: Node3D, _building_id: String, floor_index: int, _room_id: String) -> void:
	_player_floor = maxi(floor_index, 0)


## Kapání při vyschlém kohoutku a syčení v posledních vteřinách vody (pravidla 12, 13).
func _tap_sounds(delta: float) -> void:
	var d := _utility()
	if d == null or _tap == null:
		return
	var zone: StringName = d.call("zone_at", _tap_world())
	_drip_in -= delta
	if _drip_in > 0.0:
		return
	var interval: float = float(d.call("params").get("tune_drip_interval_s", 2.5))
	_drip_in = interval
	if bool(d.call("water_warning", zone, _player_floor)):
		Events.utility_cue.emit(&"sputter", _tap_world())
	elif not tap_on():
		Events.utility_cue.emit(&"drip", _tap_world())


func _physics_process(delta: float) -> void:
	run_time += delta
	_tap_sounds(delta)
	if _tap_label == null:
		return
	var near := false
	for node in get_tree().get_nodes_in_group("player"):
		var player := node as Node3D
		if player != null and Vector2(player.global_position.x - _tap.global_position.x,
				player.global_position.z - _tap.global_position.z).length() <= 3.0:
			near = true
	_tap_label.visible = near
	_tap_label.text = "F: napít se" if tap_on() else "nic neteče"


## Štědrost kontejneru na místě `at` v zóně `zone_id` (pravidla 17, 18).
func richness_at(at: Vector3, zone_id: int) -> float:
	var state := Rules.Zone.CALM
	if zone_state_provider.is_valid():
		state = int(zone_state_provider.call(zone_id))
	var d := Vector2(at.x - home_position.x, at.z - home_position.z).length()
	return Rules.richness(state, d, max_distance, tune_loot_distance_bonus, tune_zone_mult_nervous,
		tune_zone_mult_chaos)


func containers() -> Array[LootContainer]:
	return _containers


func _new_seed() -> void:
	loot_seed_used = loot_seed if loot_seed != 0 else maxi(int(Time.get_ticks_usec() % 2147483647), 1)


## Nový pokus (F4): nový seed, vysypané předměty pryč, stav kontejnerů zpět.
func _on_attempt_started(_index: int, _quick: bool) -> void:
	_new_seed()
	run_time = 0.0
	LootState.reset()
	for node in get_tree().get_nodes_in_group("item"):
		if node.has_meta("spilled"):
			node.remove_from_group("item")
			node.queue_free()
