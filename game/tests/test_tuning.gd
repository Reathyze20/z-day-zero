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


## A/B naslepo (pravidlo 97), srovnání pohybu „dva převody“ (log 2026-12-18): oba presety mají stejné
## klíče, boj, rvačka a svět mají v obou výchozí hodnoty. Právě jeden preset je celý výchozí, druhý se liší
## jen pohybem `MOVE_AB`. Který je který, test nerozlišuje jménem (klíč je v docs/playtests/ab_klic.md).
## Srovnání 103 skončilo bez verdiktu, 103 zůstává zapnuté ve výchozích hodnotách.
const MOVE_AB := {"Player.tune_walk_speed": 3.8, "Player.tune_run_speed": 5.2, "Player.tune_sprint_scheme": 2.0,
	"Player.tune_look_back_factor": 0.85, "Player.tune_accel": 30.0}


func test_feel_presets_target_player_tunables() -> void:
	var player: Node = (load("res://scenes/player/player.gd") as GDScript).new()
	var melee: Node = (load("res://scenes/player/melee.gd") as GDScript).new()
	var grapple: Node = (load("res://scenes/player/grapple.gd") as GDScript).new()
	var p1 := Tuning.parse_preset(FileAccess.get_file_as_string("res://presets/feel_p1.json"))
	var p2 := Tuning.parse_preset(FileAccess.get_file_as_string("res://presets/feel_p2.json"))
	assert_true(p1.size() >= 10, "preset P1: %s" % p1)
	assert_eq(p1.keys(), p2.keys())
	var door: Node = (load("res://scenes/building/door_rules.gd") as GDScript).new()
	var zombie: Node = (load("res://scenes/zombie/zombie.gd") as GDScript).new()
	var nodes := {"Player": player, "Melee": melee, "Grapple": grapple, "Door": door, "Zombie": zombie}
	var grapple_keys := 0
	for key: String in p1:
		var parts := key.split(".")
		assert_true(parts.size() == 2 and nodes.has(parts[0]) and parts[1] in nodes[parts[0]], "klíč %s" % key)
		if parts[0] == "Grapple":
			grapple_keys += 1
		if parts[0] != "Player":
			# Boj, rvačka a svět nejsou A/B pohybu: oba presety mají výchozí hodnoty.
			var def := float((nodes[parts[0]] as Node).get(parts[1]))
			assert_almost_eq(float(p1[key]), def, 0.0001, "P1 výchozí: %s" % key)
			assert_almost_eq(float(p2[key]), def, 0.0001, "P2 výchozí: %s" % key)
	assert_eq(grapple_keys, 19, "všechna tune_* rvačky v presetech")
	for key: String in MOVE_AB:
		assert_true(p1.has(key), "pohyb A/B v presetech: %s" % key)
	var p1_on := _is_default(p1, nodes)
	assert_true(p1_on != _is_default(p2, nodes), "právě jeden preset má výchozí hodnoty")
	var other := p2 if p1_on else p1
	for key: String in other:
		var parts := key.split(".")
		var expected: float = MOVE_AB.get(key, float((nodes[parts[0]] as Node).get(parts[1])))
		assert_almost_eq(float(other[key]), expected, 0.0001, "dva převody: %s" % key)
	assert_true(not FileAccess.file_exists("res://presets/feel_pevny.json"), "pravidlo 97: žádná prozrazující jména")
	assert_true(not FileAccess.file_exists("res://presets/feel_zivy.json"), "pravidlo 97: žádná prozrazující jména")
	player.free()
	melee.free()
	grapple.free()
	door.free()
	zombie.free()


## Viditelnost (zivy_svet.md, pravidlo 32): A/B naslepo, jeden preset je výchozí režim 0, druhý se liší jen
## režimem 1; jas a neprůhlednost siluety mají oba výchozí.
func test_view_mode_presets_differ_only_in_mode() -> void:
	var player: Node = (load("res://scenes/player/player.gd") as GDScript).new()
	var nodes := {"Player": player}
	var p1 := Tuning.parse_preset(FileAccess.get_file_as_string("res://presets/viditelnost_p1.json"))
	var p2 := Tuning.parse_preset(FileAccess.get_file_as_string("res://presets/viditelnost_p2.json"))
	assert_eq(p1.keys(), p2.keys())
	for key: String in ["Player.tune_view_mode", "Player.tune_view_silhouette_luma", "Player.tune_view_silhouette_alpha"]:
		assert_true(p1.has(key), "klíč %s" % key)
	for key: String in p1:
		var parts := key.split(".")
		assert_true(parts.size() == 2 and parts[0] == "Player" and parts[1] in player, "klíč %s" % key)
	var p1_default := _is_default(p1, nodes)
	assert_true(p1_default != _is_default(p2, nodes), "právě jeden preset má výchozí hodnoty")
	var other := p2 if p1_default else p1
	for key: String in other:
		var expected := 1.0 if key == "Player.tune_view_mode" else float(player.get(key.split(".")[1]))
		assert_almost_eq(float(other[key]), expected, 0.0001, "liší se jen režim: %s" % key)
	for name: String in ["viditelnost_pole.json", "viditelnost_normalni.json", "viditelnost_silueta.json"]:
		assert_true(not FileAccess.file_exists("res://presets/" + name), "žádná prozrazující jména")
	player.free()


static func _is_default(preset: Dictionary, nodes: Dictionary) -> bool:
	for key: String in preset:
		var parts := key.split(".")
		var node: Node = nodes[parts[0]]
		if absf(float(preset[key]) - float(node.get(parts[1]))) > 0.0001:
			return false
	return true
