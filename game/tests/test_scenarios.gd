extends "res://tests/test_case.gd"
## Scénáře pro hraní (F6, jen debug build): data, výběr klávesou a skok souseda do fáze.

const Scenarios := preload("res://scripts/debug/scenarios.gd")
const NeighbourBrain := preload("res://scripts/neighbour/neighbour_brain.gd")
const Arena := preload("res://scenes/level/zombie_arena.gd")
const Types := preload("res://scripts/zombie/zombie_types.gd")


func test_first_scenario_is_the_normal_start() -> void:
	var first: Dictionary = Scenarios.LIST[0]
	assert_eq(first["mode"], Scenarios.Mode.HEALTHY, "1 = běžný pokus od začátku")
	assert_vec_almost_eq(first["player"], Vector3(8.0, 0.1, 12.0), 0.001, "start z docs/levels/zombie_arena.json")


func test_every_scenario_has_id_name_and_player_start() -> void:
	var ids: Array[String] = []
	for sc: Dictionary in Scenarios.LIST:
		assert_true(String(sc["id"]) != "" and String(sc["name"]) != "", "id a název")
		assert_true(sc["player"] is Vector3, "start hráče")
		assert_true(not ids.has(String(sc["id"])), "id se neopakuje: %s" % sc["id"])
		ids.append(String(sc["id"]))
	assert_true(Scenarios.LIST.size() <= 9, "vejde se na klávesy 1–9")


func test_player_starts_are_inside_arena_and_outside_walls() -> void:
	for sc: Dictionary in Scenarios.LIST:
		assert_true(Scenarios.is_walkable(sc["player"], Arena.WALLS, Arena.HALF, 0.6),
			"scénář %s: hráč nestojí ve zdi ani mimo arénu" % sc["id"])


func test_is_walkable_rejects_wall_and_outside() -> void:
	var walls: Array = [[0.0, 0.0, 2.0, 2.0, 3.0]]
	assert_true(not Scenarios.is_walkable(Vector3(0.5, 0.0, 0.5), walls, 10.0, 0.0), "uvnitř kvádru")
	assert_true(not Scenarios.is_walkable(Vector3(1.3, 0.0, 0.0), walls, 10.0, 0.5), "u zdi bliž než rezerva")
	assert_true(Scenarios.is_walkable(Vector3(2.0, 0.0, 0.0), walls, 10.0, 0.5), "volné místo")
	assert_true(not Scenarios.is_walkable(Vector3(9.8, 0.0, 0.0), walls, 10.0, 0.5), "za okrajem arény")


func test_index_for_key_maps_digits() -> void:
	assert_eq(Scenarios.index_for_key(KEY_1), 0)
	assert_eq(Scenarios.index_for_key(KEY_KP_2), 1, "i numerická klávesnice")
	assert_eq(Scenarios.index_for_key(KEY_0), -1)
	assert_eq(Scenarios.index_for_key(KEY_A), -1)
	assert_eq(Scenarios.index_for_key(KEY_1 + Scenarios.LIST.size()), -1, "za posledním scénářem nic")


func test_phase_scenarios_point_to_a_phase_after_bite() -> void:
	for sc: Dictionary in Scenarios.LIST:
		if sc["mode"] == Scenarios.Mode.PHASE:
			assert_true(int(sc["phase"]) > NeighbourBrain.State.HEALTHY, "scénář %s skáče za kousnutí" % sc["id"])


func test_path_to_walks_every_phase_up_to_target() -> void:
	assert_eq(NeighbourBrain.path_to(NeighbourBrain.State.HEALTHY).size(), 0, "zdravý = žádný skok")
	var to_bitten: Array[NeighbourBrain.State] = [NeighbourBrain.State.BITTEN]
	assert_eq(NeighbourBrain.path_to(NeighbourBrain.State.BITTEN), to_bitten)
	var to_collapsed: Array[NeighbourBrain.State] = [NeighbourBrain.State.BITTEN, NeighbourBrain.State.DOWN,
		NeighbourBrain.State.CONVULSING, NeighbourBrain.State.COLLAPSED]
	assert_eq(NeighbourBrain.path_to(NeighbourBrain.State.COLLAPSED), to_collapsed,
		"projde všemi fázemi, ať měření pokusu dostane stejné události")
	assert_eq(NeighbourBrain.path_to(NeighbourBrain.State.TURNED).back(), NeighbourBrain.State.TURNED)


## Pozorování: zombie navíc stojí v aréně mimo zdi, dál od hráče, s platným typem a modelem.
func test_crowd_scenario_spots_are_walkable_typed_and_away_from_player() -> void:
	var crowd_scenarios := 0
	for sc: Dictionary in Scenarios.LIST:
		if not sc.has("crowd"):
			continue
		crowd_scenarios += 1
		var types: Dictionary = {}
		for spot: Array in sc["crowd"]:
			var pos := Vector3(float(spot[0]), 0.1, float(spot[1]))
			var type_id := StringName(spot[2])
			types[type_id] = true
			assert_true(Scenarios.is_walkable(pos, Arena.WALLS, Arena.HALF, 0.8), "%s: zombie %s mimo zdi" % [sc["id"], pos])
			assert_true(pos.distance_to(sc["player"]) >= 8.0, "%s: zombie %s není hned u hráče" % [sc["id"], pos])
			assert_true(Types.TYPES.has(type_id), "známý typ %s" % type_id)
			assert_true(ResourceLoader.exists(Scenarios.model_for_type(type_id)), "model pro typ %s" % type_id)
		assert_true(types.size() >= 2, "%s: mix typů zombie" % sc["id"])
		assert_true((sc["crowd"] as Array).size() >= 5, "%s: několik zombie" % sc["id"])
	assert_eq(crowd_scenarios, 1, "jeden scénář na pozorování")


## Spuštění rovnou do scénáře argumentem `--scenario=<id>`.
func test_index_from_args_finds_scenario_by_id() -> void:
	assert_eq(Scenarios.index_for_id("start"), 0)
	assert_eq(Scenarios.index_from_args(PackedStringArray(["--scenario=pozorovani"])), Scenarios.index_for_id("pozorovani"))
	assert_true(Scenarios.index_for_id("pozorovani") >= 0, "pozorování existuje")
	assert_eq(Scenarios.index_from_args(PackedStringArray(["--scenario=neni"])), -1)
	assert_eq(Scenarios.index_from_args(PackedStringArray([])), -1)
