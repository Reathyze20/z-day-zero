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


## Pravidla 90 a 97: presety pro A/B mají neutrální jména `feel_p1` a `feel_p2` (co je co, ví jen
## `docs/playtests/ab_klic.md`). Oba míří na existující `tune_*` hráče, jeden má výchozí hodnoty („živý“),
## druhý zrychlení 65, bez bufferu (ani přeskoku) a bez náklonu („pevný“). Test je nerozlišuje jménem.
func test_feel_presets_target_player_tunables() -> void:
	var player: Node = (load("res://scenes/player/player.gd") as GDScript).new()
	var p1 := Tuning.parse_preset(FileAccess.get_file_as_string("res://presets/feel_p1.json"))
	var p2 := Tuning.parse_preset(FileAccess.get_file_as_string("res://presets/feel_p2.json"))
	assert_true(p1.size() >= 7, "preset P1: %s" % p1)
	assert_eq(p1.keys(), p2.keys())
	for key: String in p1:
		var prop := key.trim_prefix("Player.")
		assert_true(key.begins_with("Player.") and prop in player, "klíč %s" % key)
	var p1_default := _is_default(p1, player)
	assert_true(p1_default != _is_default(p2, player), "právě jeden preset má výchozí hodnoty")
	var firm := p2 if p1_default else p1
	for name in ["tune_accel_initial", "tune_accel", "tune_decel", "tune_reverse_accel"]:
		assert_almost_eq(float(firm["Player." + name]), 65.0, 0.0001)
	assert_almost_eq(float(firm["Player.tune_input_buffer"]), 0.0, 0.0001)
	# Pravidlo 94: pevný je bez odpuštění i u přeskoku (živý má výchozí 0,3 s).
	assert_almost_eq(float(firm.get("Player.tune_vault_buffer", -1.0)), 0.0, 0.0001, "pevný bez bufferu přeskoku")
	assert_almost_eq(float(firm["Player.tune_lean_max"]), 0.0, 0.0001)
	assert_true(not FileAccess.file_exists("res://presets/feel_pevny.json"), "pravidlo 97: žádná prozrazující jména")
	assert_true(not FileAccess.file_exists("res://presets/feel_zivy.json"), "pravidlo 97: žádná prozrazující jména")
	player.free()


static func _is_default(preset: Dictionary, player: Node) -> bool:
	for key: String in preset:
		if absf(float(preset[key]) - float(player.get(key.trim_prefix("Player.")))) > 0.0001:
			return false
	return true
