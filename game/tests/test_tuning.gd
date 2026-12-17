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


## A/B naslepo (pravidlo 97), srovnání pravidla 102 (telo_a_utek.md): oba presety mají stejné klíče,
## pohyb hráče ve výchozím (živém) stavu, a liší se jen bojem. Právě jeden má výchozí hodnoty `Melee`
## (103 zapnuté), druhý `tune_hit_ends_swing` 0 (stav po 102, boj_jako_volba.md pravidlo 112). Který je který,
## test nerozlišuje jménem (klíč je v docs/playtests/ab_klic.md). Dřívější srovnání živý / pevný skončilo.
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
			# Rvačka (0.0.3e+) není A/B: oba presety mají výchozí hodnoty, ať přepnutí P1/P2 rvačku nezmění.
			grapple_keys += 1
			assert_almost_eq(float(p1[key]), float(grapple.get(parts[1])), 0.0001, "P1 rvačka výchozí: %s" % key)
			assert_almost_eq(float(p2[key]), float(grapple.get(parts[1])), 0.0001, "P2 rvačka výchozí: %s" % key)
		if parts[0] == "Door" or parts[0] == "Zombie":
			# Dveře a bouchání (Interiéry) nejsou A/B pocitu: oba presety mají výchozí hodnoty.
			var def := float((nodes[parts[0]] as Node).get(parts[1]))
			assert_almost_eq(float(p1[key]), def, 0.0001, "P1 dveře výchozí: %s" % key)
			assert_almost_eq(float(p2[key]), def, 0.0001, "P2 dveře výchozí: %s" % key)
		if parts[0] == "Player":
			assert_almost_eq(float(p1[key]), float(player.get(parts[1])), 0.0001, "P1 pohyb výchozí: %s" % key)
			assert_almost_eq(float(p2[key]), float(player.get(parts[1])), 0.0001, "P2 pohyb výchozí: %s" % key)
	assert_eq(grapple_keys, 19, "všechna tune_* rvačky v presetech")
	var p1_on := _is_default(p1, nodes)
	assert_true(p1_on != _is_default(p2, nodes), "právě jeden preset má výchozí hodnoty (103 zapnuté)")
	var off := p2 if p1_on else p1
	assert_almost_eq(float(off["Melee.tune_hit_ends_swing"]), 0.0, 0.0001, "bez ukončení švihu zásahem")
	assert_almost_eq(float(off["Melee.tune_light_hits"]), float(melee.get("tune_light_hits")), 0.0001, "kratší souboj v obou")
	assert_almost_eq(float(off["Melee.tune_followup_window"]), float(melee.get("tune_followup_window")), 0.0001,
		"dokročení v obou")
	assert_true(not FileAccess.file_exists("res://presets/feel_pevny.json"), "pravidlo 97: žádná prozrazující jména")
	assert_true(not FileAccess.file_exists("res://presets/feel_zivy.json"), "pravidlo 97: žádná prozrazující jména")
	player.free()
	melee.free()
	grapple.free()
	door.free()
	zombie.free()


static func _is_default(preset: Dictionary, nodes: Dictionary) -> bool:
	for key: String in preset:
		var parts := key.split(".")
		var node: Node = nodes[parts[0]]
		if absf(float(preset[key]) - float(node.get(parts[1]))) > 0.0001:
			return false
	return true
