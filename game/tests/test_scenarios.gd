extends "res://tests/test_case.gd"
## Scénáře pro hraní (F6, jen debug build): data, výběr klávesou a skok souseda do fáze.

const Scenarios := preload("res://scripts/debug/scenarios.gd")
const NeighbourBrain := preload("res://scripts/neighbour/neighbour_brain.gd")
const Arena := preload("res://scenes/level/zombie_arena.gd")
const Course := preload("res://scripts/level/movement_course.gd")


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
	assert_true(Scenarios.LIST.size() <= 11, "vejde se na klávesy 1–9, 0 a -")


func test_player_starts_are_inside_arena_and_outside_walls() -> void:
	for sc: Dictionary in Scenarios.LIST:
		if sc["mode"] == Scenarios.Mode.SCENE:
			continue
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
	assert_eq(Scenarios.index_for_key(KEY_0), 9, "0 = desátý scénář")
	assert_eq(Scenarios.index_for_key(KEY_KP_0), 9)
	assert_eq(Scenarios.index_for_key(KEY_A), -1)
	assert_eq(Scenarios.index_for_key(KEY_1 + Scenarios.LIST.size()), -1, "za posledním scénářem nic")
	assert_eq(Scenarios.index_for_key(KEY_MINUS), 10, "- = jedenáctý scénář")
	assert_eq(Scenarios.index_for_key(KEY_KP_SUBTRACT), 10)
	assert_eq(Scenarios.key_label(0), "1")
	assert_eq(Scenarios.key_label(9), "0")
	assert_eq(Scenarios.key_label(10), "-")


## Živý svět (0.0.11): scénář „Živý roh“ přepne na vlastní scénu, která existuje.
func test_live_corner_scenario_has_its_scene() -> void:
	var found := false
	for sc: Dictionary in Scenarios.LIST:
		if String(sc["id"]) == "zivy_roh":
			found = true
			assert_eq(sc["mode"], Scenarios.Mode.SCENE, "vlastní scéna")
			assert_true(ResourceLoader.exists(String(sc["scene"])), "scéna existuje")
	assert_true(found, "scénář zivy_roh je v seznamu")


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


## Pravidlo 76: hřiště pohybu je vlastní scéna bez zombií, scénář na ni přepne a hráč stojí na startu.
func test_movement_playground_scenario_switches_scene() -> void:
	var found: Dictionary = {}
	for sc: Dictionary in Scenarios.LIST:
		if sc["id"] == "pohyb":
			found = sc
	assert_eq(found.get("mode", -1), Scenarios.Mode.SCENE, "scénář pohyb přepíná scénu")
	assert_eq(found.get("scene", ""), Scenarios.MOVEMENT_SCENE)
	assert_true(ResourceLoader.exists(Scenarios.MOVEMENT_SCENE), "scéna hřiště pohybu existuje")
	assert_vec_almost_eq(found.get("player", Vector3.INF), Course.START, 0.001, "start z rozložení hřiště")


## Pilot: město se šířením je vlastní scéna (sireni.md kap. 10, mesto.md §6), F6 ji otevře.
func test_city_spread_scenario_switches_scene() -> void:
	var found: Dictionary = {}
	for sc: Dictionary in Scenarios.LIST:
		if sc["id"] == "mesto_sireni":
			found = sc
	assert_eq(found.get("mode", -1), Scenarios.Mode.SCENE, "scénář mesto_sireni přepíná scénu")
	assert_eq(found.get("scene", ""), Scenarios.CITY_SPREAD_SCENE)
	assert_true(ResourceLoader.exists(Scenarios.CITY_SPREAD_SCENE), "scéna města se šířením existuje")


## 0.0.9b: „Proud padá“ je vlastní scéna (byt v noci), F6 ji otevře klávesou 0.
func test_proud_scenario_switches_scene() -> void:
	var found: Dictionary = {}
	for sc: Dictionary in Scenarios.LIST:
		if sc["id"] == "proud":
			found = sc
	assert_eq(found.get("mode", -1), Scenarios.Mode.SCENE, "scénář proud přepíná scénu")
	assert_eq(found.get("scene", ""), Scenarios.PROUD_SCENE)
	assert_true(ResourceLoader.exists(Scenarios.PROUD_SCENE), "scéna bytu s výpadkem proudu existuje")
	assert_eq(Scenarios.LIST[Scenarios.index_for_key(KEY_0)]["id"], "proud", "klávesa 0 vybere desátý scénář (proud)")
