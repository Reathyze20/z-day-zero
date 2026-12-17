class_name LootField
extends Node
## Rozmístění kontejnerů a ladění loot systému (0.0.6, docs/design/loot.md, pravidla 16–21). Uzel „Loot“ ve skupině
## `tunable`: sem patří `tune_*` hledání a štědrosti, seed pokusu a domovský bod (`HomeAnchor`, skupina `home`).

const Rules := preload("res://scripts/loot/loot_rules.gd")
const LootState := preload("res://scripts/loot/loot_state.gd")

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

## Seed právě běžícího pokusu.
var loot_seed_used: int = 0
## Domovský bod (kde se začíná a skládá hromada) a nejvzdálenější bod výřezu.
var home_position: Vector3 = Vector3.ZERO
var max_distance: float = 30.0
## Stav zóny pro `zone_id` (háček: 0.0.9a nahradí voláním šíření). Výchozí klid.
var zone_state_provider: Callable = Callable()

var _containers: Array[LootContainer] = []


func _ready() -> void:
	add_to_group("tunable")
	_new_seed()
	Events.attempt_started.connect(_on_attempt_started)


## Postaví kontejnery z tabulky `[X, Z, id, druh]` pod `parent` a domovskou značku v `home`.
func build(parent: Node3D, entries: Array, home: Vector3, farthest: float) -> void:
	home_position = home
	max_distance = farthest
	var anchor := Marker3D.new()
	anchor.name = "HomeAnchor"
	anchor.position = home
	anchor.add_to_group("home")
	parent.add_child(anchor)
	for entry: Array in entries:
		var container := LootContainer.new()
		container.setup(String(entry[2]), StringName(entry[3]), 0, self)
		container.position = Vector3(float(entry[0]), 0.0, float(entry[1]))
		parent.add_child(container)
		_containers.append(container)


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
	LootState.reset()
	for node in get_tree().get_nodes_in_group("item"):
		if node.has_meta("spilled"):
			node.remove_from_group("item")
			node.queue_free()
