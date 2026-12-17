extends "res://tests/test_case.gd"
## Stavba výřezu města (0.0.4b, docs/design/mesto.md, pravidla 13–30): dlaždice, ploty, navmesh, POI.

const CityBuilder := preload("res://scripts/city/city_builder.gd")
const CityPlan := preload("res://scripts/city/city_plan.gd")
const CityData := preload("res://scripts/city/city_data.gd")
const CitySeed := preload("res://scripts/city/city_seed.gd")

const CODE := "CZ-7K3QX"


func test_dobris_slice_builds_tiles_vaultables_navmesh_and_pois() -> void:
	var city := CityData.load_file("res://data/cities/dobris.city.json.gz")
	var centers := CityData.centers(city)
	var plan := CityPlan.make(city, CODE, centers[CitySeed.center_index(CODE, centers.size(), 0)], 400.0)
	var root := Node3D.new()
	var stats := CityBuilder.build(root, plan)
	print("  stavba: %s" % stats)
	var region: NavigationRegion3D = stats["region"]
	assert_true(region.navigation_mesh.get_polygon_count() > 100, "navmesh výřezu má polygony")
	assert_true(int(stats["tiles"]) >= 16 and int(stats["tiles"]) <= 36, "dlaždice 100 m přes výřez 400 m")
	var vault_boxes := (plan["boxes"] as Array).filter(func(b: Dictionary) -> bool: return b["vaultable"])
	var vaults := root.find_children("Vault_*", "StaticBody3D", false, false)
	assert_eq(vaults.size(), vault_boxes.size(), "každý plot a branka je Vaultable")
	for v in vaults:
		assert_true(v.is_in_group("vaultable"))
		assert_eq((v as StaticBody3D).collision_layer, 1, "plot jen ve vrstvě světa (výhled nezakryje)")
	var markers := root.find_children("Poi*", "Marker3D", false, false)
	assert_eq(markers.size(), (plan["pois"] as Array).size())
	for m in markers:
		assert_true(m.is_in_group("wander_poi") and String(m.get_meta("zone_id", "")).begins_with("z_"),
			"POI ve skupině s zone_id")
	var bodies := root.find_children("TileBody_*", "StaticBody3D", false, false)
	assert_true(not bodies.is_empty())
	for b in bodies:
		assert_eq((b as StaticBody3D).collision_layer, 3, "budovy a zdi ve vrstvách 1 + 2")
	assert_true(root.get_node_or_null("RingCity") != null, "okolní město")
	assert_true(root.get_node_or_null("Border") != null, "neviditelná hranice")
	root.free()
