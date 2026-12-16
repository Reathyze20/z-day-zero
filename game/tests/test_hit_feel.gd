extends "res://tests/test_case.gd"
## Pocit zásahu (obrana kolo 2, docs/design/obrana.md, pravidla 63–67): hit-stop, otřes kamery,
## třísky, hlasitost a syntéza zvuku. Čísla podle výchozích `tune_*` a předmětů arény.

const Feel := preload("res://scripts/player/hit_feel_logic.gd")
const Stats := preload("res://scripts/items/weapon_stats.gd")


## Pravidlo 63: hit-stop = min(max, base + per_joule × KE × H); páčidlo ~0,09 s, nůž ~0,04 s.
func test_hitstop_grows_with_energy_and_is_capped() -> void:
	assert_almost_eq(Feel.hitstop_time(0.0, 0.03, 0.0006, 0.1), 0.03, 0.0001, "odstrčení = základ")
	assert_almost_eq(Feel.hitstop_time(50.0, 0.03, 0.0006, 0.1), 0.06, 0.0001)
	assert_almost_eq(Feel.hitstop_time(500.0, 0.03, 0.0006, 0.1), 0.1, 0.0001, "strop")
	var p := _melee_params()
	var t := {}
	for id: String in ["crowbar", "pan", "hammer", "chair", "knife"]:
		t[id] = Feel.hitstop_time(_energy_h(id), p["hitstop_base"], p["hitstop_per_joule"], p["hitstop_max"])
	assert_almost_eq(t["crowbar"], 0.09, 0.01, "páčidlo")
	assert_almost_eq(t["knife"], 0.04, 0.01, "nůž")
	assert_true(t["crowbar"] > t["pan"] and t["pan"] > t["hammer"] and t["hammer"] > t["chair"]
		and t["chair"] > t["knife"], "pořadí páčidlo > pánev > kladivo > židle > nůž: %s" % [t])


## Pravidlo 65: otřes = min(max, per_joule × KE × H) m, plynule utlumený za `tune_shake_time`.
func test_shake_amplitude_and_envelope() -> void:
	assert_almost_eq(Feel.shake_amplitude(0.0, 0.0015, 0.12), 0.0, 0.0001, "odstrčení netřese")
	assert_almost_eq(Feel.shake_amplitude(40.0, 0.0015, 0.12), 0.06, 0.0001)
	assert_almost_eq(Feel.shake_amplitude(500.0, 0.0015, 0.12), 0.12, 0.0001, "strop")
	assert_almost_eq(Feel.shake_envelope(0.0, 0.15), 1.0, 0.0001, "začátek naplno")
	assert_almost_eq(Feel.shake_envelope(0.15, 0.15), 0.0, 0.0001, "konec utlumený")
	assert_almost_eq(Feel.shake_envelope(0.3, 0.15), 0.0, 0.0001, "po konci nic")
	var mid := Feel.shake_envelope(0.075, 0.15)
	assert_true(mid > 0.0 and mid < 0.5, "útlum je rychlejší než lineární: %s" % mid)
	assert_almost_eq(Feel.shake_envelope(0.1, 0.0), 0.0, 0.0001, "nulová doba = bez otřesu")


static func _item(id: String) -> ItemData:
	return load("res://data/items/%s.tres" % id) as ItemData


static func _melee_params() -> Dictionary:
	var melee: Node = preload("res://scenes/player/melee.gd").new()
	var params: Dictionary = melee.call("params")
	melee.free()
	return params


## KE × H zásahu předmětem s výchozími `tune_*`.
static func _energy_h(id: String) -> float:
	var item := _item(id)
	var material := Stats.material_constants(item.material)
	var s := Stats.compute(item, material, _melee_params())
	return float(s["energy"]) * float(material["hardness"])
