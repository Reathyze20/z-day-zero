extends "res://tests/test_case.gd"
## Stavba výřezu města (0.0.4b, docs/design/mesto.md, pravidla 13–30): dlaždice, ploty, navmesh, POI.

const CityBuilder := preload("res://scripts/city/city_builder.gd")
const CityPlan := preload("res://scripts/city/city_plan.gd")
const CityData := preload("res://scripts/city/city_data.gd")
const CitySeed := preload("res://scripts/city/city_seed.gd")
const CityMesh := preload("res://scripts/city/city_mesh.gd")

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
		assert_eq((b as StaticBody3D).collision_layer, 1, "sloučená kolize jen ve vrstvě světa")
	var views := root.find_children("ViewBody_*", "StaticBody3D", false, false)
	assert_true(not views.is_empty(), "vrstva zdí pro zrak a stín")
	for v in views:
		assert_eq((v as StaticBody3D).collision_layer, 2, "zrak a stín ve vrstvě zdí")
		for c in v.get_children():
			assert_true((c as CollisionShape3D).shape is ConvexPolygonShape3D, "konvexní hranol půdorysu")
	assert_true(root.get_node_or_null("RingCity") != null, "okolní město")
	assert_true(root.get_node_or_null("Border") != null, "neviditelná hranice")
	root.free()


func test_view_parts_split_l_shape_into_convex_pieces_with_same_area() -> void:
	# Půdorys L (12 × 12 bez rohu 6 × 6): stín Smyslů potřebuje konvexní kusy (view_occlusion.front_edges).
	var ring := PackedVector2Array([Vector2(0, 0), Vector2(12, 0), Vector2(12, 6), Vector2(6, 6), Vector2(6, 12),
		Vector2(0, 12)])
	var parts := CityBuilder.view_parts(ring)
	assert_true(parts.size() >= 2, "L se rozdělí")
	var area := 0.0
	for part: PackedVector2Array in parts:
		assert_eq(Geometry2D.convex_hull(part).size() - 1, part.size(), "kus je konvexní")
		area += absf(CityMesh.signed_area(part))
	assert_almost_eq(area, 108.0, 0.01, "kusy pokryjí celý půdorys")


func test_view_parts_keep_convex_ring_whole() -> void:
	var ring := PackedVector2Array([Vector2(0, 0), Vector2(4, 0), Vector2(4, 2), Vector2(0, 2)])
	var parts := CityBuilder.view_parts(ring)
	assert_eq(parts.size(), 1)
	assert_almost_eq(absf(CityMesh.signed_area(parts[0])), 8.0, 0.001)
