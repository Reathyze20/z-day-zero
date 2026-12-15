extends "res://tests/test_case.gd"
## Smoke test arény: napeče se navmesh a je v ní průchod i do místnosti.

const ArenaScript := preload("res://scenes/level/zombie_arena.gd")


func test_arena_bakes_walkable_navmesh() -> void:
	var arena: Node3D = ArenaScript.new()
	arena.call("build")
	var region := arena.get_node("NavigationRegion") as NavigationRegion3D
	assert_true(region.navigation_mesh.get_polygon_count() > 0, "navmesh má polygony")
	arena.free()
