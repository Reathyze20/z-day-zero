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


## Pravidlo 8: údery kladiva rovnoměrně po `time`, první hned při stisku (do 100 ms), celkem `hits`.
func test_hammer_hits_spread_over_board_time() -> void:
	assert_eq(BarricadeLogic.hammer_hits(0.0, 1.0 / 60.0, 2.4, 4), 1, "první úder v prvním kroku")
	var total := 0
	var t := 0.0
	var dt := 1.0 / 60.0
	while t < 2.4:
		total += BarricadeLogic.hammer_hits(t, t + dt, 2.4, 4)
		t += dt
	assert_eq(total, 4, "4 údery za prkno")
	assert_eq(BarricadeLogic.hammer_hits(0.5, 0.7, 2.4, 4), 1, "druhý úder v 0,6 s")
	assert_eq(BarricadeLogic.hammer_hits(0.7, 1.1, 2.4, 4), 0, "mezi údery nic")


## Pravidla 7, 9, 11: co udělá E u otvoru. Prkno v ruce + kladivo = zatlouct zavřený otvor (dveře OPEN ne,
## ty E zavře); zatlučené dveře bez prkna v ruce s kladivem = odbít, bez kladiva „nejde“.
func test_work_kind() -> void:
	var W := BarricadeLogic.Work
	var C := DoorLogic.State.CLOSED
	assert_eq(BarricadeLogic.work_kind(true, true, true, C, 0, 3), W.BOARD, "dveře, prkno + kladivo")
	assert_eq(BarricadeLogic.work_kind(true, true, true, DoorLogic.State.LOCKED, 2, 3), W.BOARD, "zamčené dveře")
	assert_eq(BarricadeLogic.work_kind(true, true, true, DoorLogic.State.OPEN, 0, 3), W.NONE, "otevřené: E zavře")
	assert_eq(BarricadeLogic.work_kind(true, true, true, DoorLogic.State.BROKEN, 0, 3), W.NONE, "povolené nejdou")
	assert_eq(BarricadeLogic.work_kind(true, false, true, C, 0, 3), W.DENY, "bez kladiva nejde")
	assert_eq(BarricadeLogic.work_kind(true, true, true, C, 3, 3), W.DENY, "plno prken")
	assert_eq(BarricadeLogic.work_kind(false, true, true, C, 0, 3), W.NONE, "bez prkna E ovládá dveře")
	assert_eq(BarricadeLogic.work_kind(false, true, true, C, 1, 3), W.UNBOARD, "zatlučené dveře s kladivem")
	assert_eq(BarricadeLogic.work_kind(false, false, true, C, 1, 3), W.DENY, "zatlučené dveře bez kladiva")
	assert_eq(BarricadeLogic.work_kind(true, true, false, -1, 0, 3), W.BOARD, "okno")
	assert_eq(BarricadeLogic.work_kind(false, true, false, -1, 2, 3), W.NONE, "okno se neodbíjí")


## Pravidlo 13: rychlost tlačení = push_speed × min(1, ref_mass / mass), nejméně min_speed; nad max_mass 0 („nejde“).
func test_push_speed() -> void:
	var t := BarricadeLogic.default_tune()
	assert_almost_eq(BarricadeLogic.push_speed(10.0, t), 1.6, 0.0001, "lehká věc plnou rychlostí")
	assert_almost_eq(BarricadeLogic.push_speed(20.0, t), 1.6, 0.0001, "na referenční hmotnosti")
	assert_almost_eq(BarricadeLogic.push_speed(60.0, t), 1.6 * 20.0 / 60.0, 0.0001, "skříň 60 kg")
	assert_almost_eq(BarricadeLogic.push_speed(140.0, t), 0.3, 0.0001, "těžká: nejméně min_speed")
	assert_almost_eq(BarricadeLogic.push_speed(150.0, t), 0.3, 0.0001, "na hranici se ještě hne")
	assert_almost_eq(BarricadeLogic.push_speed(151.0, t), 0.0, 0.0001, "těžší než max_mass se nehne")


## Pravidla 13, 16: věc se posune jen ve směru od hráče k nejbližšímu bodu jejího půdorysu (tlačení, ne tahání).
func test_push_motion() -> void:
	var half := Vector2(0.5, 0.3)
	var c := Vector2(0.0, 0.0)
	# Hráč před delší stranou (z = +1), jde k věci (−z): věc jede −z celou složkou.
	assert_true(BarricadeLogic.push_motion(Vector2(0.0, 1.0), Vector2(0.0, -0.05), c, half, 0.0)
		.is_equal_approx(Vector2(0.0, -0.05)), "přímo")
	# Šikmý krok: jen složka podél normály strany.
	assert_true(BarricadeLogic.push_motion(Vector2(0.2, 1.0), Vector2(0.03, -0.04), c, half, 0.0)
		.is_equal_approx(Vector2(0.0, -0.04)), "šikmo jen kolmá složka")
	# Couvání od věci ji netáhne.
	assert_true(BarricadeLogic.push_motion(Vector2(0.0, 1.0), Vector2(0.0, 0.05), c, half, 0.0)
		.is_equal_approx(Vector2.ZERO), "tahat nejde")
	# Otočená věc o 90°: delší strana je teď podél z, hráč u ní z +x.
	var m := BarricadeLogic.push_motion(Vector2(1.0, 0.0), Vector2(-0.05, 0.0), c, half, PI * 0.5)
	assert_true(m.is_equal_approx(Vector2(-0.05, 0.0)), "otočená věc, %s" % m)
	# Roh: směr k rohu.
	var corner := BarricadeLogic.push_motion(Vector2(1.5, 1.3), Vector2(-0.05, -0.05), c, half, 0.0)
	assert_true(corner.x < 0.0 and corner.y < 0.0, "roh tlačí šikmo, %s" % corner)


## Pravidlo 15: šoupání je hluk hned při rozjezdu a pak každých `interval` s, dokud se věc hýbe; stání nic.
func test_push_noise_pulses() -> void:
	var timer := BarricadeLogic.PUSH_NOISE_START
	var pulses := 0
	var dt := 1.0 / 60.0
	for i in 60:
		var r := BarricadeLogic.push_noise_step(timer, true, dt, 0.5)
		timer = float(r["timer"])
		pulses += 1 if bool(r["emit"]) else 0
		if i == 0:
			assert_true(bool(r["emit"]), "první pulz hned")
	assert_eq(pulses, 2, "za 1 s pohybu 2 pulzy (0 a 0,5 s)")
	for i in 60:
		var r := BarricadeLogic.push_noise_step(timer, false, dt, 0.5)
		timer = float(r["timer"])
		assert_true(not bool(r["emit"]), "stojící věc nešoupe")


## Pravidlo 33: stupně podle podílu z výdrže na začátku bouchání (drží > 66 %, praská 33–66 %, povoluje < 33 %).
func test_readability_stage() -> void:
	assert_eq(BarricadeLogic.stage(20.0, 20.0), BarricadeLogic.Stage.HOLDS, "plná výdrž drží")
	assert_eq(BarricadeLogic.stage(13.4, 20.0), BarricadeLogic.Stage.HOLDS, "67 % drží")
	assert_eq(BarricadeLogic.stage(13.0, 20.0), BarricadeLogic.Stage.CRACKS, "65 % praská")
	assert_eq(BarricadeLogic.stage(6.6, 20.0), BarricadeLogic.Stage.CRACKS, "33 % praská")
	assert_eq(BarricadeLogic.stage(6.4, 20.0), BarricadeLogic.Stage.GIVING, "32 % povoluje")
	assert_eq(BarricadeLogic.stage(0.0, 20.0), BarricadeLogic.Stage.GIVING, "nula povoluje")
	assert_eq(BarricadeLogic.stage(5.0, 0.0), BarricadeLogic.Stage.HOLDS, "bez bouchání drží")
	assert_eq(BarricadeLogic.stage(30.0, 20.0), BarricadeLogic.Stage.HOLDS, "přibitá prkna po začátku drží")


## Pravidlo 34: zvuk úderu podle materiálu dílu s největší výdrží, jen dřevo nebo kov.
func test_bang_material_from_strongest_part() -> void:
	var W := Item.MaterialKind.WOOD
	var S := Item.MaterialKind.STEEL
	assert_eq(BarricadeLogic.bang_material([]), W, "bez dílů dřevo")
	assert_eq(BarricadeLogic.bang_material([[W, 20.0], [S, 30.0]]), S, "lednice silnější než dveře")
	assert_eq(BarricadeLogic.bang_material([[S, 10.0], [W, 24.0]]), W, "prkna silnější než kov")
	assert_eq(BarricadeLogic.bang_material([[Item.MaterialKind.CAST_IRON, 50.0]]), S, "litina zní jako kov")
	assert_eq(BarricadeLogic.bang_material([[Item.MaterialKind.GLASS, 4.0]]), W, "sklo zní jako dřevo")


## Pravidlo 35: F3 u otvoru ukazuje výdrž (se stupněm), obsazené sloty, držitele tokenu a důvod bouchání.
func test_debug_text_lists_opening_state() -> void:
	var txt := BarricadeLogic.debug_text(12.44, BarricadeLogic.Stage.CRACKS, 2, 3, "Zombie7", "PLAYER_NOISE")
	assert_true(txt.contains("12.4"), "výdrž na desetiny: " + txt)
	assert_true(txt.contains("praská"), "stupeň slovem: " + txt)
	assert_true(txt.contains("2/3"), "sloty obsazené/všechny: " + txt)
	assert_true(txt.contains("Zombie7"), "držitel tokenu: " + txt)
	assert_true(txt.contains("PLAYER_NOISE"), "důvod bouchání: " + txt)
	var idle := BarricadeLogic.debug_text(20.0, BarricadeLogic.Stage.HOLDS, 0, 3, "", "")
	assert_true(idle.contains("drží") and idle.contains("0/3"), "klid: " + idle)
	assert_true(not idle.contains("bouchá"), "bez bouchání žádný důvod: " + idle)


## Pravidlo 38: testovací byt (domov `dum1` v ulici interiérů) má dva východy (vstup k ulici a zadní dveře
## do dvora), skříň ≥ 50 kg, stůl, aspoň 2 okna v přízemí a v bytě 4 prkna a kladivo.
func test_home_level_rule_38() -> void:
	var Street := load("res://scenes/building/interior_street.gd")
	var Plan := load("res://scripts/building/building_plan.gd")
	var home: String = Street.HOME_ID
	var s: Dictionary = (Street.building_specs() as Dictionary)[home]
	var plan: Dictionary = Plan.make(s["footprint"], int(s["floors"]), s["slots"], String(s["type"]), Street.SEED,
		home, {})
	var entries := (plan["doors"] as Array).filter(func(d: Dictionary) -> bool: return bool(d["entry"]))
	assert_eq(entries.size(), 2, "vstup k ulici + zadní dveře")
	var normals := entries.map(func(d: Dictionary) -> Vector2: return d["normal"])
	assert_true(normals.any(func(v: Vector2) -> bool: return v.y > 0.9), "jedny dveře k ulici (+z)")
	assert_true(normals.any(func(v: Vector2) -> bool: return v.y < -0.9), "jedny dveře do dvora (−z)")
	assert_true((plan["windows"] as Array).size() >= 2, "aspoň 2 okna v přízemí")
	var fp: PackedVector2Array = s["footprint"]
	var rect := Rect2(fp[0], fp[2] - fp[0])
	var counts := {}
	for it: Array in Street.HOME_ITEMS:
		counts[it[0]] = int(counts.get(it[0], 0)) + 1
		assert_true(rect.has_point(Vector2(it[1], it[2])), "%s leží v bytě" % it[0])
	assert_eq(int(counts.get("prkna", 0)), 4, "4 prkna")
	assert_eq(int(counts.get("hammer", 0)), 1, "kladivo")
	var skrin := load("res://data/furniture/skrin.tres") as Item
	assert_true(skrin.mass >= 50.0, "skříň ≥ 50 kg")
	var stul := load(Street.STUL_DATA) as Item
	assert_true(stul != null and counts.has("stul"), "stůl v bytě")
	assert_almost_eq(BarricadeValue.of(stul), 7.6, 0.0001, "stůl 20 kg dřevo ≈ 7,6 (pravidlo 3)")
