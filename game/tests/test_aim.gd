extends "res://tests/test_case.gd"
## Výška rány (obrana kolo 2B, docs/design/obrana.md, pravidla 40–47 a 71): indikátor, rychlost
## a třes značky, zóny, strach v přesile a krok míření. Čísla podle výchozích `tune_*`.

const Aim := preload("res://scripts/player/aim_logic.gd")
const Logic := preload("res://scripts/player/melee_logic.gd")
const Stats := preload("res://scripts/items/weapon_stats.gd")


## Pravidlo 41: značka startuje v 0,5, jede nejdřív dolů, na koncích se odráží (trojúhelník).
func test_marker_starts_in_middle_goes_down_and_bounces() -> void:
	assert_almost_eq(Aim.marker_position(0.0, 2.0), 0.5, 0.0001, "start uprostřed")
	assert_almost_eq(Aim.marker_position(0.1, 2.0), 0.3, 0.0001, "nejdřív dolů")
	assert_almost_eq(Aim.marker_position(0.25, 2.0), 0.0, 0.0001, "dole")
	assert_almost_eq(Aim.marker_position(0.3, 2.0), 0.1, 0.0001, "odraz nahoru")
	assert_almost_eq(Aim.marker_position(0.75, 2.0), 1.0, 0.0001, "nahoře")
	assert_almost_eq(Aim.marker_position(0.85, 2.0), 0.8, 0.0001, "odraz dolů")
	assert_almost_eq(Aim.marker_position(1.25, 2.0), 0.0, 0.0001, "perioda 2 pruhy")


## Pravidla 41 a 44: nohy 0,3 dole, hlava 0,2 nahoře, trup zbytek; odkrytá hlava ×2 bere místo trupu.
func test_zone_sizes_and_zone_under_marker() -> void:
	var p := _params()
	var normal := Aim.zone_sizes(false, p)
	assert_vec_almost_eq(normal, Vector3(0.3, 0.5, 0.2), 0.0001, "nohy, trup, hlava")
	var exposed := Aim.zone_sizes(true, p)
	assert_vec_almost_eq(exposed, Vector3(0.3, 0.3, 0.4), 0.0001, "odkrytá hlava")
	assert_eq(Aim.zone_at(0.0, normal), Logic.Zone.LEGS)
	assert_eq(Aim.zone_at(0.29, normal), Logic.Zone.LEGS)
	assert_eq(Aim.zone_at(0.31, normal), Logic.Zone.TORSO)
	assert_eq(Aim.zone_at(0.79, normal), Logic.Zone.TORSO)
	assert_eq(Aim.zone_at(0.81, normal), Logic.Zone.HEAD)
	assert_eq(Aim.zone_at(1.0, normal), Logic.Zone.HEAD)
	assert_eq(Aim.zone_at(0.65, exposed), Logic.Zone.HEAD, "odkrytá hlava začíná v 0,6")
	assert_eq(Aim.zone_at(0.5, exposed), Logic.Zone.TORSO)


## Pravidla 42, 43 a 71: rychlost a třes značky podle setrvačnosti, únavy a strachu (tabulka 11.4).
## Židle jede pomaleji a víc se třese než nůž.
func test_aim_speed_and_jitter_follow_inertia_tiredness_and_fear() -> void:
	var p := _params()
	var knife := _stats("knife", p)
	var chair := _stats("chair", p)
	assert_almost_eq(Aim.aim_speed(float(knife["inertia_total"]), 0, p), 2.11, 0.02, "nůž n = 0")
	assert_almost_eq(Aim.aim_speed(float(knife["inertia_total"]), 3, p), 3.06, 0.03, "nůž n = 3")
	assert_almost_eq(Aim.aim_speed(float(chair["inertia_total"]), 0, p), 0.87, 0.02, "židle n = 0")
	assert_almost_eq(Aim.aim_speed(float(_stats("crowbar", p)["inertia_total"]), 3, p), 1.91, 0.03, "páčidlo n = 3")
	var j_knife := Aim.aim_jitter(float(knife["inertia_total"]), 1.0, 0, p)
	var j_chair := Aim.aim_jitter(float(chair["inertia_total"]), 1.0, 0, p)
	assert_almost_eq(j_knife, 0.01, 0.006, "nůž se skoro netřese")
	assert_almost_eq(j_chair, 0.12, 0.01, "židle 0,12")
	assert_true(Aim.aim_speed(float(chair["inertia_total"]), 0, p) < Aim.aim_speed(float(knife["inertia_total"]), 0, p)
		and j_chair > j_knife, "pravidlo 71: židle pomalejší a třesavější než nůž")
	assert_almost_eq(Aim.aim_jitter(0.0, 0.0, 0, p), 0.08, 0.0001, "vyčerpaný")
	assert_almost_eq(Aim.aim_jitter(0.0, 1.0, 2, p), 0.08, 0.0001, "strach 2 × 0,04")
	assert_almost_eq(Aim.aim_jitter(float(chair["inertia_total"]), 0.0, 3, p), 0.2, 0.0001, "strop")


## Pravidla 41, 70 a 71: příprava zóny = klik + dráha značky / v; trup 0, nohy 0,2/v, hlava 1,3/v,
## odkrytá hlava 1,1/v. Cesta na nohy je kratší než na hlavu (tabulka 11.4: páčidlo 0,30 / 1,13 s).
func test_zone_prep_time_from_marker_path() -> void:
	var p := _params()
	assert_almost_eq(Aim.zone_prep_time(Logic.Zone.TORSO, 2.0, false, p), 0.0, 0.0001, "trup hned")
	assert_almost_eq(Aim.zone_prep_time(Logic.Zone.LEGS, 2.0, false, p), 0.15 + 0.1, 0.0001, "nohy")
	assert_almost_eq(Aim.zone_prep_time(Logic.Zone.HEAD, 2.0, false, p), 0.15 + 0.65, 0.0001, "hlava")
	assert_almost_eq(Aim.zone_prep_time(Logic.Zone.HEAD, 2.0, true, p), 0.15 + 0.55, 0.0001, "odkrytá hlava")
	var v := Aim.aim_speed(float(_stats("crowbar", p)["inertia_total"]), 0, p)
	assert_almost_eq(Aim.zone_prep_time(Logic.Zone.LEGS, v, false, p), 0.30, 0.01, "páčidlo nohy")
	assert_almost_eq(Aim.zone_prep_time(Logic.Zone.HEAD, v, false, p), 1.13, 0.01, "páčidlo hlava")
	assert_true(Aim.zone_prep_time(Logic.Zone.LEGS, v, false, p) < Aim.zone_prep_time(Logic.Zone.HEAD, v, true, p),
		"pravidlo 71: na nohy je to blíž než na hlavu")


## Pravidlo 42: strach počítá vědomé zombie do poloměru, nejvýš `max_count`.
func test_fear_count_in_radius_capped() -> void:
	var aware: Array[Vector3] = [Vector3(1, 0, 0), Vector3(0, 5, 4.9), Vector3(6, 0, 0), Vector3(-3, 0, -3)]
	assert_eq(Aim.fear_count(Vector3.ZERO, aware, 5.0, 3), 3, "vodorovně do 5 m tři")
	assert_eq(Aim.fear_count(Vector3.ZERO, aware, 5.0, 2), 2, "strop")
	assert_eq(Aim.fear_count(Vector3.ZERO, [] as Array[Vector3], 5.0, 3), 0, "nikdo")


## Statistiky předmětu arény `id` s parametry `p`.
func _stats(id: String, p: Dictionary) -> Dictionary:
	var item := load("res://data/items/%s.tres" % id) as ItemData
	return Stats.compute(item, Stats.material_constants(item.material), p)


## Výchozí `tune_*` uzlu Melee bez prefixu.
func _params() -> Dictionary:
	var melee: Node = (load("res://scenes/player/melee.gd") as GDScript).new()
	var p: Dictionary = melee.call("params")
	melee.free()
	return p
