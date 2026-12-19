extends "res://tests/test_case.gd"
## Typy zombie (rozhodnutí 2026-12-19): rychlost honičky a výpadu je podle typu, ne jedna pro všechny.

const Types := preload("res://scripts/zombie/zombie_types.gd")
const TypeTuning := preload("res://scenes/zombie/zombie_type_tuning.gd")
const ZombieScript := preload("res://scenes/zombie/zombie.gd")


func test_stavbar_chases_slower_with_proportional_burst() -> void:
	var stavbar: Dictionary = Types.profile(&"stavbar")
	assert_almost_eq(float(stavbar["chase_speed"]), 3.0, 0.0001, "stavbař honí kolem 3 m/s")
	assert_almost_eq(float(stavbar["burst_speed"]), 4.0, 0.0001, "výpad 3,0 × 6,0 / 4,5")


func test_unknown_type_falls_back_to_default() -> void:
	assert_eq(Types.profile(&"neexistuje"), Types.profile(Types.DEFAULT))
	assert_almost_eq(float(Types.profile(&"zakladni")["chase_speed"]), 4.5, 0.0001, "základní beze změny")
	assert_almost_eq(float(Types.profile(&"zakladni")["burst_speed"]), 6.0, 0.0001, "základní beze změny")


func test_every_type_bursts_faster_than_it_chases() -> void:
	for type_id: StringName in Types.TYPES:
		var p: Dictionary = Types.TYPES[type_id]
		assert_true(float(p["burst_speed"]) > float(p["chase_speed"]), "%s: výpad > honička" % type_id)


## Uzel ladění typu se jmenuje podle typu: panel F1 klíčuje podle jména uzlu, takže všechny zombie
## stejného typu sdílí jeden posuvník a jiný typ má vlastní.
func test_type_tuning_node_named_by_type_with_profile_speeds() -> void:
	var node: Node = TypeTuning.new()
	node.setup(&"stavbar", null)
	assert_eq(String(node.name), "Type_stavbar")
	assert_almost_eq(node.tune_chase_speed, 3.0, 0.0001)
	assert_almost_eq(node.tune_burst_speed, 4.0, 0.0001)
	assert_true(node.is_in_group("tunable"), "panel F1 ho najde")
	node.free()


## Ladicí zombie (F5) nebo další zombie stejného typu převezme hodnoty naladěné v F1, ne výchozí.
func test_type_tuning_takes_tuned_values_from_peer_of_same_type() -> void:
	var tuned: Node = TypeTuning.new()
	tuned.setup(&"stavbar", null)
	tuned.tune_chase_speed = 3.4
	var other: Node = TypeTuning.new()
	other.setup(&"zakladni", null)
	var nodes: Array = [other, tuned]
	assert_eq(TypeTuning.find_peer(nodes, &"stavbar"), tuned)
	assert_eq(TypeTuning.find_peer(nodes, &"neznamy"), null)
	var fresh: Node = TypeTuning.new()
	fresh.setup(&"stavbar", TypeTuning.find_peer(nodes, &"stavbar"))
	assert_almost_eq(fresh.tune_chase_speed, 3.4, 0.0001, "převzato od stejného typu")
	assert_almost_eq(fresh.tune_burst_speed, 4.0, 0.0001)
	for n: Node in [tuned, other, fresh]:
		n.free()


## Výběr typu v inspektoru (`@export_enum`) nabízí přesně typy z `ZombieTypes.TYPES`.
func test_zombie_type_enum_lists_all_types() -> void:
	var zombie: Node = ZombieScript.new()
	var hint := ""
	for prop: Dictionary in zombie.get_property_list():
		if prop["name"] == "zombie_type":
			hint = prop["hint_string"]
	var listed: Array = Array(hint.split(","))
	listed.sort()
	var known: Array = []
	for type_id: StringName in Types.TYPES:
		known.append(String(type_id))
	known.sort()
	assert_eq(listed, known)
	assert_eq(String(zombie.zombie_type), String(Types.DEFAULT), "výchozí typ je základní")
	zombie.free()


## Zombie si podle typu vytvoří uzel ladění a honí jeho rychlostmi.
func test_zombie_uses_speeds_of_its_type() -> void:
	var zombie: Node = ZombieScript.new()
	zombie.zombie_type = "stavbar"
	zombie._setup_type()
	var node: Node = zombie.get_node_or_null("Type_stavbar")
	assert_true(node != null, "uzel Type_stavbar pod zombie")
	assert_almost_eq(zombie.chase_speed_now(), 3.0, 0.0001, "honička bez výpadu")
	zombie._burst_elapsed = 0.0
	assert_almost_eq(zombie.chase_speed_now(), 4.0, 0.0001, "výpad na začátku honičky")
	zombie.free()


## Aréna: `Zombie` (model stavbaře) je typ stavbař, kousač zůstává základní.
func test_arena_zombie_is_stavbar_and_biter_default() -> void:
	var state: SceneState = (load("res://scenes/level/zombie_arena.tscn") as PackedScene).get_state()
	var types := {}
	for i in state.get_node_count():
		for p in state.get_node_property_count(i):
			if state.get_node_property_name(i, p) == &"zombie_type":
				types[String(state.get_node_name(i))] = String(state.get_node_property_value(i, p))
	assert_eq(types.get("Zombie", ""), "stavbar")
	assert_eq(types.get("Biter", String(Types.DEFAULT)), String(Types.DEFAULT))
