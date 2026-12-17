extends "res://tests/test_case.gd"
## Ladicí vrstva města F3 (docs/design/mesto.md pravidlo 39): zóny s id, POI, trasa, buňky otevřenosti.

const SeedReport := preload("res://scripts/city/seed_report.gd")
const CityOverlay := preload("res://scenes/level/city_overlay.gd")


func test_overlay_draws_zone_ids_home_and_open_cells_lazily() -> void:
	var ring := PackedVector2Array([Vector2(10, 10), Vector2(20, 10), Vector2(20, 20), Vector2(10, 20)])
	var plan := {
		"slice": Rect2(0, 0, 40, 40), "boxes": [],
		"buildings": [{"ring": ring, "edge": false}],
		"zones": [{"id": "z_0_0", "polygon": [[0, 0], [20, 0], [20, 40], [0, 40]]},
			{"id": "z_1_0", "polygon": [[20, 0], [40, 0], [40, 40], [20, 40]]}],
		"pois": [{"pos": Vector2(30, 30)}],
		"routes": [PackedVector2Array([Vector2(2, 2), Vector2(30, 2), Vector2(30, 25)])],
		"home": Vector2(30, 25),
	}
	var overlay := CityOverlay.new()
	overlay.set_plan(plan, SeedReport.prepare(plan), 5.0)
	assert_eq(overlay.get_child_count(), 0, "vypnutá vrstva se nestaví")
	overlay.set_enabled(true)
	var labels := overlay.find_children("*", "Label3D", false, false).map(func(n: Node) -> String: return (n as Label3D).text)
	assert_eq(labels, ["z_0_0", "z_1_0", "domov"])
	var cells := overlay.get_node("Cells") as MultiMeshInstance3D
	assert_true(cells.multimesh.instance_count > 50, "těsné u domu a otevřené v rozích výřezu")
	assert_true(overlay.get_node_or_null("Lines") != null)
	overlay.set_plan(plan, SeedReport.prepare(plan), 5.0)
	assert_eq(overlay.get_child_count() > 0, true, "zapnutá vrstva se po nové stavbě postaví znovu")
	overlay.free()
