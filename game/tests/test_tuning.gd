extends "res://tests/test_case.gd"
## Laditelné hodnoty: hledání `tune_*` proměnných, rozsah posuvníku a presety.

const Tuning := preload("res://scripts/debug/tuning.gd")


func _prop(name: String, type: int, hint: int = PROPERTY_HINT_NONE, hint_string: String = "") -> Dictionary:
	return {"name": name, "type": type, "hint": hint, "hint_string": hint_string,
			"usage": PROPERTY_USAGE_DEFAULT | PROPERTY_USAGE_SCRIPT_VARIABLE}


func test_finds_only_numeric_tune_properties() -> void:
	var props: Array = [
		_prop("tune_walk_speed", TYPE_FLOAT),
		_prop("tune_steps", TYPE_INT),
		_prop("tune_name", TYPE_STRING),
		_prop("walk_speed", TYPE_FLOAT),
	]
	var names: Array = Tuning.tunable_props(props).map(func(p: Dictionary) -> String: return p["name"])
	assert_eq(names, ["tune_walk_speed", "tune_steps"])


func test_slider_range_comes_from_export_range() -> void:
	var prop := _prop("tune_pitch", TYPE_FLOAT, PROPERTY_HINT_RANGE, "10.0,80.0,0.5")
	var r: Dictionary = Tuning.slider_range(prop, 55.0)
	assert_almost_eq(r["min"], 10.0, 0.0001)
	assert_almost_eq(r["max"], 80.0, 0.0001)
	assert_almost_eq(r["step"], 0.5, 0.0001)


func test_slider_range_without_hint_is_zero_to_triple_of_default() -> void:
	var r: Dictionary = Tuning.slider_range(_prop("tune_speed", TYPE_FLOAT), 3.5)
	assert_almost_eq(r["min"], 0.0, 0.0001)
	assert_almost_eq(r["max"], 10.5, 0.0001)


func test_preset_roundtrip_keeps_values() -> void:
	var values := {"Player.tune_walk_speed": 4.25, "CameraRig.tune_follow_speed": 7.0}
	var restored: Dictionary = Tuning.parse_preset(Tuning.serialize_preset(values))
	assert_eq(restored.size(), 2)
	assert_almost_eq(restored["Player.tune_walk_speed"], 4.25, 0.0001)


func test_parse_preset_ignores_garbage() -> void:
	assert_eq(Tuning.parse_preset("tohle není json"), {})
	assert_eq(Tuning.parse_preset("[1, 2]"), {})
	assert_eq(Tuning.parse_preset('{"a": "text", "b": 2.0}'), {"b": 2.0})


## Víc uzlů se stejným jménem (ZombieVisual v každé zombie) sdílí klíč `<uzel>.<proměnná>`:
## posuvník i preset musí nastavit všechny, ne jen poslední nalezený.
func test_same_key_binds_all_nodes() -> void:
	var bindings := {}
	var first := Node.new()
	var second := Node.new()
	var prop := _prop("tune_anim_source", TYPE_INT)
	Tuning.add_binding(bindings, "ZombieVisual", first, prop)
	Tuning.add_binding(bindings, "ZombieVisual", second, prop)
	Tuning.add_binding(bindings, "Player", first, _prop("tune_walk_speed", TYPE_FLOAT))
	assert_eq(bindings.size(), 2)
	var nodes: Array = bindings["ZombieVisual.tune_anim_source"]["nodes"]
	assert_eq(nodes.size(), 2)
	assert_true(nodes[0] == first and nodes[1] == second, "oba uzly v pořadí nalezení")
	assert_eq(bindings["Player.tune_walk_speed"]["prop"]["name"], "tune_walk_speed")
	first.free()
	second.free()
