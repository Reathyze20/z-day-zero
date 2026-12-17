extends "res://tests/test_case.gd"
## Barikády (0.0.7 Domov, docs/design/domov.md): hodnota věci, výdrž otvoru, bouchání, tlačení.

const Item := preload("res://scripts/items/item_data.gd")
const BarricadeValue := preload("res://scripts/building/barricade_value.gd")
const BarricadeLogic := preload("res://scripts/building/barricade_logic.gd")
const DoorLogic := preload("res://scripts/building/door_logic.gd")
const BuildingDiff := preload("res://scripts/building/building_diff.gd")
const Brain := preload("res://scripts/zombie/zombie_brain.gd")


func _item(mass: float, material: Item.MaterialKind) -> Item:
	var it := Item.new()
	it.mass = mass
	it.material = material
	return it


## Pravidlo 3: kontrolní hodnoty (skříň ≈ 23, stůl ≈ 7,6, plastová židle 0, lednice 70, polštář 0).
func test_barricade_value_reference_items() -> void:
	assert_almost_eq(BarricadeValue.of(_item(60.0, Item.MaterialKind.WOOD)), 22.9, 0.0001, "skříň 60 kg dřevo")
	assert_almost_eq(BarricadeValue.of(_item(20.0, Item.MaterialKind.WOOD)), 7.6, 0.0001, "stůl 20 kg dřevo")
	assert_almost_eq(BarricadeValue.of(_item(4.0, Item.MaterialKind.PLASTIC)), 0.0, 0.0001, "plastová židle 4 kg")
	assert_almost_eq(BarricadeValue.of(_item(70.0, Item.MaterialKind.STEEL)), 70.0, 0.0001, "lednice 70 kg ocel")
	assert_almost_eq(BarricadeValue.of(_item(0.6, Item.MaterialKind.PLASTIC)), 0.0, 0.0001, "polštář")


## Pravidlo 2: výdrž otvoru je součet dílů; do výdrže jde nejvýš `block_items_max` (největších) kusů nábytku.
func test_opening_hp_sums_parts() -> void:
	var t := BarricadeLogic.default_tune()
	assert_almost_eq(BarricadeLogic.door_base_hp(DoorLogic.State.CLOSED, false, t), 20.0, 0.0001, "zavřené dveře")
	assert_almost_eq(BarricadeLogic.door_base_hp(DoorLogic.State.LOCKED, true, t), 8.0, 0.0001, "vypáčené × 0,4")
	assert_almost_eq(BarricadeLogic.door_base_hp(DoorLogic.State.OPEN, false, t), 0.0, 0.0001, "otevřené")
	assert_almost_eq(BarricadeLogic.door_base_hp(DoorLogic.State.BROKEN, false, t), 0.0, 0.0001, "povolené")
	assert_almost_eq(BarricadeLogic.window_base_hp(true, t), 4.0, 0.0001, "celé sklo")
	assert_almost_eq(BarricadeLogic.window_base_hp(false, t), 0.0, 0.0001, "rozbité sklo")
	assert_almost_eq(BarricadeLogic.parts_hp(20.0, 3, [22.9], t), 78.9, 0.0001, "dveře + 3 prkna + skříň")
	assert_almost_eq(BarricadeLogic.parts_hp(0.0, 0, [1.0, 7.6, 22.9, 5.0], t), 35.5, 0.0001, "jen 3 největší kusy")
	assert_almost_eq(BarricadeLogic.remaining_hp(20.0, 0, [], 12.5, t), 7.5, 0.0001, "zbývá po poškození")
	assert_almost_eq(BarricadeLogic.remaining_hp(20.0, 0, [], 30.0, t), 0.0, 0.0001, "nikdy záporná")


## Pravidla 5 a 23: úder ubere `bang_damage × násobič`; když výdrž klesne na 0, otvor povolí.
func test_hit_breaks_at_zero() -> void:
	var t := BarricadeLogic.default_tune()
	var r := BarricadeLogic.apply_hit(0.0, 1.0, 4.0, t)
	assert_almost_eq(float(r["damage"]), 0.35, 0.0001, "úder 0,35")
	assert_true(not bool(r["broken"]), "sklo 4 vydrží")
	r = BarricadeLogic.apply_hit(3.8, 1.2, 4.0, t)
	assert_true(bool(r["broken"]), "4 − 3,8 − 0,42 < 0 → povolí")
	r = BarricadeLogic.apply_hit(0.0, 1.0, 0.0, t)
	assert_true(not bool(r["broken"]), "otvor bez výdrže (průchozí) nepovoluje")


## Pravidlo 23: osobní násobič ze seedu zombie v rozmezí 1 ± `bang_spread`, stejný seed = stejné číslo.
func test_bang_multiplier_from_seed() -> void:
	var lo := 10.0
	var hi := 0.0
	for s in 200:
		var m := BarricadeLogic.bang_multiplier(s, 0.2)
		lo = minf(lo, m)
		hi = maxf(hi, m)
		assert_almost_eq(m, BarricadeLogic.bang_multiplier(s, 0.2), 0.0, "deterministické")
	assert_true(lo >= 0.8 - 0.0001 and hi <= 1.2 + 0.0001, "v rozmezí ±0,2 (%.3f–%.3f)" % [lo, hi])
	assert_true(hi - lo > 0.2, "rozptyl se projeví")
	assert_almost_eq(BarricadeLogic.bang_multiplier(7, 0.0), 1.0, 0.0001, "bez rozptylu 1")


## Pravidla 4 a 20: výdrž otvoru, prkna, sklo a poloha nábytku přežijí zahození (zahodit → vytvořit → stejné).
func test_building_diff_keeps_barricades() -> void:
	var diff := BuildingDiff.new()
	assert_true(not diff.has_opening("b:0:w1"), "prázdný")
	diff.record_opening("b:0:w1", 3.5, 2, true)
	diff.record_furniture("skrin_1", Vector3(1.0, 0.0, -2.5), 0.5)
	var copy := BuildingDiff.new()
	copy.from_dict(diff.to_dict())
	var o: Dictionary = copy.opening("b:0:w1")
	assert_almost_eq(float(o["damage"]), 3.5, 0.0001, "poškození")
	assert_eq(int(o["boards"]), 2, "prkna")
	assert_true(bool(o["glass"]), "sklo")
	assert_true(copy.has_furniture("skrin_1"), "nábytek")
	assert_vec_almost_eq(copy.furniture("skrin_1")["pos"], Vector3(1.0, 0.0, -2.5), 0.0001, "poloha")
	assert_almost_eq(float(copy.furniture("skrin_1")["yaw"]), 0.5, 0.0001, "natočení")


## Pravidlo 17: věc blokuje otvor, když pokrývá ≥ `cover` šířky a leží do `depth` od roviny, z obou stran.
## Otvor 1 m široký ve středu (0, 0), tečna X, normála Z.
func test_blocks_opening_cover_depth_both_sides() -> void:
	var c := Vector2.ZERO
	var tan := Vector2(1, 0)
	var half := Vector2(0.5, 0.3)  # skříň 1 × 0.6 m
	assert_true(BarricadeLogic.blocks_opening(c, tan, 1.0, Vector2(0, 0.4), half, 0.0, 0.6, 0.8), "přímo před")
	assert_true(BarricadeLogic.blocks_opening(c, tan, 1.0, Vector2(0, -0.4), half, 0.0, 0.6, 0.8), "z druhé strany")
	assert_true(BarricadeLogic.blocks_opening(c, tan, 1.0, Vector2(0.35, 0.4), half, 0.0, 0.6, 0.8), "pokrytí 65 %")
	assert_true(not BarricadeLogic.blocks_opening(c, tan, 1.0, Vector2(0.45, 0.4), half, 0.0, 0.6, 0.8),
		"pokrytí 55 % nestačí")
	assert_true(BarricadeLogic.blocks_opening(c, tan, 1.0, Vector2(0, 1.05), half, 0.0, 0.6, 0.8),
		"bližší hrana 0,75 m od roviny")
	assert_true(not BarricadeLogic.blocks_opening(c, tan, 1.0, Vector2(0, 1.2), half, 0.0, 0.6, 0.8),
		"bližší hrana 0,9 m: daleko")
	assert_true(BarricadeLogic.blocks_opening(c, tan, 1.0, Vector2(0, 0.6), half, PI * 0.5, 0.6, 0.8),
		"natočená o 90° (0,6 m široká) pokryje 60 %")
	assert_true(not BarricadeLogic.blocks_opening(c, Vector2(0, 1), 1.0, Vector2(0, 0.4), half, 0.0, 0.6, 0.8),
		"otvor v jiné stěně (tečna Z): skříň pokryje jen 0,4 m šířky")


## Pravidlo 22: tabulka stav × podnět, test na každý řádek.
func test_should_bang_table() -> void:
	var S := BarricadeLogic.Stimulus
	assert_true(BarricadeLogic.should_bang(Brain.State.CHASE, S.PLAYER_SENSED), "CHASE, vidí hráče")
	assert_true(BarricadeLogic.should_bang(Brain.State.CHASE, S.PLAYER_NOISE), "CHASE, slyší hráče")
	assert_true(BarricadeLogic.should_bang(Brain.State.INVESTIGATE, S.PLAYER_NOISE), "INVESTIGATE, hluk hráče")
	assert_true(BarricadeLogic.should_bang(Brain.State.INVESTIGATE, S.BARRIER_NOISE), "INVESTIGATE, hluk bariéry")
	assert_true(BarricadeLogic.should_bang(Brain.State.INVESTIGATE, S.LIGHT), "INVESTIGATE, světlo")
	assert_true(not BarricadeLogic.should_bang(Brain.State.INVESTIGATE, S.ZOMBIE_NOISE), "INVESTIGATE, hluk zombie")
	for st in [Brain.State.WANDER, Brain.State.SEARCH]:
		for s in [S.NONE, S.PLAYER_NOISE, S.BARRIER_NOISE, S.ZOMBIE_NOISE]:
			assert_true(not BarricadeLogic.should_bang(st, s), "stav %d, podnět %d: obejde" % [st, s])
	assert_true(not BarricadeLogic.should_bang(Brain.State.INVESTIGATE, S.WORLD_NOISE), "hluk světa ne")
	assert_eq(BarricadeLogic.stimulus_of_noise(Brain.NoiseSource.PLAYER), S.PLAYER_NOISE, "hluk hráče")
	assert_eq(BarricadeLogic.stimulus_of_noise(Brain.NoiseSource.OTHER), S.BARRIER_NOISE, "hluk bariéry")
	assert_eq(BarricadeLogic.stimulus_of_noise(Brain.NoiseSource.ZOMBIE), S.ZOMBIE_NOISE, "hluk zombie")
	assert_eq(BarricadeLogic.stimulus_of_noise(Brain.NoiseSource.WORLD), S.WORLD_NOISE, "hluk světa")


## Pravidlo 24: bouchání trvá `bang_time` od posledního podnětu „ano“, nový podnět odpočet obnoví.
func test_bang_countdown_refreshes_on_stimulus() -> void:
	var lure := 0.0
	assert_almost_eq(BarricadeLogic.bang_time_left(5.0, lure, 6.0), 1.0, 0.0001, "po 5 s zbývá 1 s")
	lure = 5.0
	assert_almost_eq(BarricadeLogic.bang_time_left(5.0, lure, 6.0), 6.0, 0.0001, "nový podnět obnoví")
	assert_almost_eq(BarricadeLogic.bang_time_left(11.5, lure, 6.0), 0.0, 0.0001, "ticho → konec")
	assert_almost_eq(BarricadeLogic.bang_time_left(3.0, -1000.0, 6.0), 0.0, 0.0001, "bez podnětu nic")


## Pravidlo 25: nejvýš `slots` bouchajících na otvor, ostatní čekají; uvolnění pustí dalšího.
func test_bang_slots() -> void:
	var holders: Array = []
	for z in [1, 2, 3]:
		assert_true(BarricadeLogic.slot_claim(holders, z, 3), "zombie %d dostane slot" % z)
	assert_true(not BarricadeLogic.slot_claim(holders, 4, 3), "čtvrtá čeká")
	assert_true(BarricadeLogic.slot_claim(holders, 2, 3), "kdo slot má, má ho dál")
	assert_eq(holders.size(), 3, "bez duplicit")
	BarricadeLogic.slot_release(holders, 2)
	assert_true(BarricadeLogic.slot_claim(holders, 4, 3), "po uvolnění jde čtvrtá")
	assert_true(not BarricadeLogic.slot_claim(holders, 5, 2), "okno se 2 sloty je plné i po snížení ladění")
