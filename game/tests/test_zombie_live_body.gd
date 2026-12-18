extends "res://tests/test_case.gd"
## Živý svět, tělo (docs/design/zivy_svet.md, pravidla 6, 20, 21 a §4): napojení na zombii.
## Logika je v test_fall_logic.gd a test_body_contact_logic.gd, tady jen zombie bez scény.

const ZOMBIE_SCENE := "res://scenes/zombie/zombie.tscn"
const LIVE_BODY := "res://scenes/zombie/zombie_live_body.gd"


## §4: výchozí hodnoty `tune_*` přesně podle specifikace.
func test_tune_defaults_match_spec() -> void:
	var z: Node = load(ZOMBIE_SCENE).instantiate()
	var want := {
		"tune_wall_fall_base": 0.15, "tune_wall_fall_max_chance": 0.35, "tune_wall_fall_min_speed": 3.0,
		"tune_wall_fall_turn_weight": 1.0, "tune_wall_fall_crowd_weight": 1.0,
		"tune_wall_fall_wall_margin": 0.5, "tune_wall_fall_lie": 1.2, "tune_wall_fall_cooldown": 30.0,
		"tune_wall_fall_global_cooldown": 60.0, "tune_wall_fall_radius": 25.0, "tune_wall_fall_noise": 6.0,
		"tune_body_trip_radius": 0.7, "tune_body_trip_stagger": 0.35, "tune_body_trip_fall_chance": 0.1,
		"tune_shove_block_time": 0.4, "tune_shove_speed": 2.5, "tune_shove_cooldown": 3.0,
	}
	for key: String in want:
		assert_almost_eq(float(z.get(key)), float(want[key]), 0.0001, key)
	z.free()


## Pravidlo 6: pád o zeď je sražení těla (DOWN) s vlastním ležením.
func test_live_fall_knocks_down() -> void:
	var z: Node = load(ZOMBIE_SCENE).instantiate()
	assert_true(not z.is_down(), "stojí")
	z.live_fall(1.2)
	assert_true(z.is_down(), "leží")
	z.free()


## Pravidlo 20: zakopnutí je zapotácení (STAGGERED) na danou dobu, bez pádu.
func test_live_stagger_staggers() -> void:
	var z: Node = load(ZOMBIE_SCENE).instantiate()
	z.live_stagger(0.35)
	assert_true(z.is_staggered(), "zapotácí se")
	assert_almost_eq(z.stagger_time_left(), 0.35, 0.0001, "doba")
	assert_true(not z.is_down(), "nespadne")
	z.free()


var _fell: Array = []


func _on_fell(zombie: Node3D, cause: StringName, info: Dictionary) -> void:
	_fell.append([zombie, cause, info])


## Pravidla 4, 6 a F33: pád srazí zombii, vyšle `zombie_fell` s příčinou a údaji a zapne globální
## cooldown (po pádu se tahle zombie znovu nepokusí, dokud neuplyne).
func test_fall_emits_event_and_sets_cooldowns() -> void:
	# Komponenta bez stromu (runner běží v `_initialize`, `_ready` se tu nevolá): napojí se ručně.
	var z: Node = load(ZOMBIE_SCENE).instantiate()
	var body: Node = load(LIVE_BODY).new()
	body.set("zombie", z)
	# Hluk potřebuje polohu ve světě; bez stromu se vypne (hluk ověřuje bot ve scénáři).
	z.set("tune_wall_fall_noise", 0.0)
	_fell.clear()
	Events.zombie_fell.connect(_on_fell)
	body.call("_fall", &"wall", 4.0, 70.0, 2)
	Events.zombie_fell.disconnect(_on_fell)
	assert_true(z.is_down(), "leží")
	assert_eq(_fell.size(), 1, "jeden záznam")
	if _fell.size() == 1:
		assert_eq(_fell[0][1], &"wall", "příčina")
		var info: Dictionary = _fell[0][2]
		for key: String in ["speed", "turn", "crowd", "in_view"]:
			assert_true(info.has(key), key)
	assert_true(float(body.get("_own_until")) > 29.0, "vlastní cooldown")
	body.call("_on_any_fell", z, &"wall", {})
	assert_true(float(body.get("_global_until")) > 59.0, "globální cooldown")
	body.free()
	z.free()
