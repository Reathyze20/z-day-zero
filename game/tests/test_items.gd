extends "res://tests/test_case.gd"
## Předměty a bojové statistiky (0.0.3d, docs/design/obrana.md, sekce 4a, 4b a 5).

const Stats := preload("res://scripts/items/weapon_stats.gd")
const Item := preload("res://scripts/items/item_data.gd")
const Logic := preload("res://scripts/player/melee_logic.gd")
const Aim := preload("res://scripts/player/aim_logic.gd")


func test_material_constants_match_table() -> void:
	var steel := Stats.material_constants(Item.MaterialKind.STEEL)
	assert_almost_eq(steel["hardness"], 1.0)
	assert_almost_eq(steel["resonance"], 0.7)
	assert_almost_eq(steel["brittleness"], 0.0)
	var glass := Stats.material_constants(Item.MaterialKind.GLASS)
	assert_almost_eq(glass["hardness"], 0.6)
	assert_almost_eq(glass["resonance"], 0.8)
	assert_almost_eq(glass["brittleness"], 0.95)
	assert_almost_eq(Stats.material_constants(Item.MaterialKind.WOOD)["hardness"], 0.45)
	assert_almost_eq(Stats.material_constants(Item.MaterialKind.CAST_IRON)["resonance"], 1.0)
	assert_almost_eq(Stats.material_constants(Item.MaterialKind.PLASTIC)["brittleness"], 0.2)


func test_length_is_longest_dimension() -> void:
	var item: ItemData = Item.new()
	item.size = Vector3(0.03, 0.03, 0.75)
	assert_almost_eq(item.length(), 0.75)
	item.size = Vector3(0.45, 0.9, 0.45)
	assert_almost_eq(item.length(), 0.9)


## Páčidlo s výchozími `tune_*` odpovídá tabulce v sekci 5 (zaokrouhlení na 0,01–0,1).
## Poškození podle kola 2B (pravidlo 101, `tune_damage_scale` 0,18): 47,2 × 0,6 = 28,3.
func test_compute_crowbar_matches_spec_table() -> void:
	var s := _stats(_crowbar())
	assert_almost_eq(s["damage"], 28.3, 0.05, "poškození")
	assert_almost_eq(s["reach"], 1.45, 0.005, "dosah")
	assert_almost_eq(s["hit_time"], 0.37, 0.005, "čas do zásahu")
	assert_almost_eq(s["cycle"], 1.02, 0.005, "cyklus")
	assert_almost_eq(s["stamina"], 19.4, 0.05, "stamina")
	assert_almost_eq(s["stagger"], 0.90, 0.005, "zapotácení")
	assert_almost_eq(s["knockback"], 0.63, 0.01, "odhození (sekce 12.2)")
	assert_almost_eq(s["hit_noise"], 10.7, 0.05, "hluk zásahu")
	assert_eq(s["durability"], 38, "výdrž")
	assert_almost_eq(s["drop_noise"], 1.0 + 1.5 * 2.5 * 0.7, 0.001, "hluk upuštění")


static func _crowbar() -> ItemData:
	var item: ItemData = Item.new()
	item.size = Vector3(0.03, 0.03, 0.75)
	item.mass = 2.5
	item.material = Item.MaterialKind.STEEL
	item.sharpness = 0.3
	item.face = 0.1
	item.sturdiness = 1.0
	return item


## Výchozí parametry vzorců z uzlu `Melee` (výchozí `tune_*` ze specifikace).
static func _params() -> Dictionary:
	var melee: Node = preload("res://scenes/player/melee.gd").new()
	var params: Dictionary = melee.call("params")
	melee.free()
	return params


static func _stats(item: ItemData) -> Dictionary:
	return Stats.compute(item, Stats.material_constants(item.material), _params())


## Záznamy předmětů arény (sekce 5): fyzikální vlastnosti, jména a výchozí pole pro 0.0.6.
func test_arena_item_records_have_spec_properties() -> void:
	var items := _arena_items()
	assert_eq(items.size(), 8, "8 předmětů")
	var pan: ItemData = items["pan"]
	assert_vec_almost_eq(pan.size, Vector3(0.28, 0.05, 0.45), 0.0001, "rozměry pánve")
	assert_almost_eq(pan.mass, 1.8)
	assert_eq(pan.material, Item.MaterialKind.CAST_IRON)
	assert_almost_eq(pan.face, 1.0)
	assert_almost_eq(pan.sturdiness, 0.95)
	var knife: ItemData = items["knife"]
	assert_almost_eq(knife.sharpness, 0.9)
	assert_eq(knife.material, Item.MaterialKind.STEEL)
	for id: StringName in items:
		var item: ItemData = items[id]
		assert_eq(item.id, id, "id odpovídá souboru")
		assert_true(not item.display_name.is_empty() and not item.prompt_name.is_empty(), "jména %s" % id)
		assert_eq(item.slots, 1, "výchozí slot %s" % id)
		assert_true(item.nutrition == 0.0 and item.hydration == 0.0, "zbraň není jídlo %s" % id)


## Id předmětů arény (soubory `res://data/items/<id>.tres`).
const ARENA_ITEMS: Array[StringName] = [&"chair", &"bucket", &"bottle", &"lath", &"pan", &"knife", &"crowbar", &"hammer"]


static func _arena_items() -> Dictionary:
	var result := {}
	for id in ARENA_ITEMS:
		var item := load("res://data/items/%s.tres" % id) as ItemData
		if item != null:
			result[id] = item
	return result


## Židle: nejpomalejší cyklus a nejdražší stamina, poškození < 10, rozbije se do 4 zásahů.
## Největší odhoz už nemá (sekce 12.2, odhoz podle tvrdosti rány), viz test odhozu.
func test_chair_is_slow_expensive_weak_pushes_and_breaks() -> void:
	var all := _all_stats()
	var chair: Dictionary = all["chair"]
	assert_true(chair["damage"] < 10.0, "poškození %.1f" % chair["damage"])
	assert_true(int(chair["durability"]) <= 4, "výdrž %d" % chair["durability"])
	for id: StringName in all:
		if id == &"chair":
			continue
		var s: Dictionary = all[id]
		assert_true(chair["cycle"] > s["cycle"], "cyklus židle > %s" % id)
		assert_true(chair["stamina"] > s["stamina"], "stamina židle > %s" % id)


## Sekce 12.2, pravidlo 79: odhoz = min + (max − min) × E × (1 − s), E = clamp(KE × H / ref).
## Tabulka „teď“ s tolerancí 0,02 m; tvrdé věci ≥ 0,6, nůž a kýbl ≤ 0,35, pánev nejvíc.
func test_knockback_follows_hit_hardness_table() -> void:
	var expected := {"crowbar": 0.63, "pan": 0.68, "hammer": 0.53, "chair": 0.53, "lath": 0.49, "bottle": 0.40,
		"bucket": 0.34, "knife": 0.31}
	var all := _all_stats()
	for id: StringName in all:
		assert_almost_eq(all[id]["knockback"], expected[String(id)], 0.02, "odhoz %s" % id)
	for id: StringName in [&"pan", &"crowbar"]:
		assert_true(all[id]["knockback"] >= 0.6, "%s odhodí ≥ 0,6 m" % id)
	for id: StringName in [&"knife", &"bucket"]:
		assert_true(all[id]["knockback"] <= 0.35, "%s odhodí ≤ 0,35 m" % id)
	for id: StringName in all:
		if id != &"pan":
			assert_true(all["pan"]["knockback"] > all[id]["knockback"], "pánev odhodí víc než %s" % id)
	var p := _params()
	assert_almost_eq(Stats.knockback(0.0, 1.0, 0.0, p), 0.3, 0.0001, "nejslabší rána = min")
	assert_almost_eq(Stats.knockback(500.0, 1.0, 0.0, p), 0.8, 0.0001, "strop = max")
	assert_almost_eq(Stats.knockback(500.0, 1.0, 1.0, p), 0.3, 0.0001, "ostré netlačí")


## Statistiky všech předmětů arény s výchozími `tune_*`.
static func _all_stats() -> Dictionary:
	var result := {}
	var items := _arena_items()
	for id: StringName in items:
		result[id] = _stats(items[id])
	return result


## Nůž: nejrychlejší cyklus, hluk zásahu ≤ 4 m a tišší než ostatní kovové věci,
## dosah ≤ 1,0 m a kratší než páčidlo, lať i židle.
func test_knife_is_fastest_quiet_and_short() -> void:
	var all := _all_stats()
	var items := _arena_items()
	var knife: Dictionary = all["knife"]
	assert_true(knife["hit_noise"] <= 4.0, "hluk %.1f" % knife["hit_noise"])
	assert_true(knife["reach"] <= 1.0 + 0.0001, "dosah %.2f" % knife["reach"])
	for id: StringName in [&"crowbar", &"lath", &"chair"]:
		assert_true(knife["reach"] < all[id]["reach"], "dosah nože < %s" % id)
	var metal := [Item.MaterialKind.STEEL, Item.MaterialKind.CAST_IRON]
	for id: StringName in all:
		if id == &"knife":
			continue
		assert_true(knife["cycle"] < all[id]["cycle"], "cyklus nože < %s" % id)
		if (items[id] as ItemData).material in metal:
			assert_true(knife["hit_noise"] < all[id]["hit_noise"], "nůž tišší než %s" % id)


## Páčidlo: největší poškození, cyklus pomalejší než nůž, kladivo i pánev, výdrž ≥ 30.
func test_crowbar_is_strongest_slower_and_durable() -> void:
	var all := _all_stats()
	var crowbar: Dictionary = all["crowbar"]
	assert_true(int(crowbar["durability"]) >= 30, "výdrž %d" % crowbar["durability"])
	for id: StringName in [&"knife", &"hammer", &"pan"]:
		assert_true(crowbar["cycle"] > all[id]["cycle"], "cyklus páčidla > %s" % id)
	for id: StringName in all:
		if id != &"crowbar":
			assert_true(crowbar["damage"] > all[id]["damage"], "poškození páčidla > %s" % id)


## Pánev: nejhlasitější zásah a nejdelší zapotácení ze všech.
func test_pan_is_loudest_and_staggers_longest() -> void:
	var all := _all_stats()
	var pan: Dictionary = all["pan"]
	for id: StringName in all:
		if id == &"pan":
			continue
		assert_true(pan["hit_noise"] > all[id]["hit_noise"], "pánev hlasitější než %s" % id)
		assert_true(pan["stagger"] > all[id]["stagger"], "pánev zapotácí déle než %s" % id)


## Lať: největší dosah. Láhev: výdrž 1. Kýbl: nejmenší poškození.
func test_lath_reach_bottle_breaks_bucket_weakest() -> void:
	var all := _all_stats()
	assert_eq(all["bottle"]["durability"], 1, "láhev vydrží jeden zásah")
	for id: StringName in all:
		if id != &"lath":
			assert_true(all["lath"]["reach"] > all[id]["reach"], "lať dosáhne dál než %s" % id)
		if id != &"bucket":
			assert_true(all["bucket"]["damage"] < all[id]["damage"], "kýbl slabší než %s" % id)


func test_hits_to_kill_and_kill_time() -> void:
	assert_eq(Stats.hits_to_kill(47.2, 100.0), 3)
	assert_eq(Stats.hits_to_kill(50.0, 100.0), 2, "přesně na nulu")
	assert_eq(Stats.hits_to_kill(0.0, 100.0), Stats.NEVER, "bez poškození nezabije")
	# (zásahy − 1) × cyklus + čas do zásahu
	assert_almost_eq(Stats.kill_time(3, 1.0, 0.4), 2.4)
	assert_almost_eq(Stats.kill_time(1, 1.0, 0.4), 0.4)


## Pilíř 2 (pravidla 30–32) pro všech 8 předmětů s výchozími `tune_*` hráče i zombie.
func test_pillar_two_no_item_kills_fast() -> void:
	var zombie: Node = preload("res://scenes/zombie/zombie.gd").new()
	var health: float = zombie.get("tune_health")
	var melee: Node = preload("res://scenes/player/melee.gd").new()
	var unaware: float = melee.get("tune_unaware_damage")
	zombie.free()
	melee.free()
	assert_almost_eq(health, 100.0, 0.0001, "výchozí zdraví zombie")
	var all := _all_stats()
	for id: StringName in all:
		var s: Dictionary = all[id]
		var hits := Stats.hits_to_kill(s["damage"], health)
		assert_true(hits >= 3, "pravidlo 30: %s zabije na %d zásahů" % [id, hits])
		assert_true(float(s["damage"]) * unaware < health, "pravidlo 31: %s zezadu %.1f" % [id, float(s["damage"]) * unaware])
		var t := Stats.kill_time(hits, s["cycle"], s["hit_time"])
		assert_true(t >= 2.0, "pravidlo 32: %s zabije za %.2f s" % [id, t])


## Kolo 2B, pravidlo 101: páčidlo zabije vědomou zombii trupem na 4–5 zásahů, hlavou na 3.
func test_round_2b_crowbar_torso_four_to_five_head_three() -> void:
	var p := _params()
	p["health"] = 100.0
	var s := _stats(_crowbar())
	var torso: Dictionary = Logic.zone_hit(s, Logic.Zone.TORSO, 0.3, false, false, p)
	var head: Dictionary = Logic.zone_hit(s, Logic.Zone.HEAD, 0.3, false, false, p)
	var torso_hits := Stats.hits_to_kill(float(torso["damage"]), 100.0)
	assert_true(torso_hits >= 4 and torso_hits <= 5, "trup %.1f HP = %d zásahů" % [torso["damage"], torso_hits])
	assert_eq(Stats.hits_to_kill(float(head["damage"]), 100.0), 3, "hlava %.1f HP" % head["damage"])


## Kolo 2B, pravidla 54, 71 a 100: páčidlo, pánev, židle a lať podrazí i srazí, nůž, kladivo, láhev
## a kýbl ne; hlava nože < 1,2, kladiva > 1,5; tři rány nožem do nohou = kulhání na podlaze 0,6.
func test_round_2b_zone_order_for_arena_items() -> void:
	var zombie: Node = preload("res://scenes/zombie/zombie.gd").new()
	var trip: float = zombie.get("tune_trip_impulse")
	var knockdown: float = zombie.get("tune_head_knockdown_impulse")
	var limp_floor: float = zombie.get("tune_limp_floor")
	zombie.free()
	var p := _params()
	p["health"] = 100.0
	var all := _all_stats()
	var items := _arena_items()
	for id: StringName in all:
		var momentum := float(all[id]["momentum"])
		var expected := String(id) in ["crowbar", "pan", "chair", "lath"]
		assert_eq(Logic.knocks_down(Logic.Zone.LEGS, momentum, trip, knockdown, false, 0.0), expected,
			"podražení %s (p %.1f)" % [id, momentum])
		assert_eq(Logic.knocks_down(Logic.Zone.HEAD, momentum, trip, knockdown, false, 0.0), expected,
			"sražení %s (p %.1f)" % [id, momentum])
	assert_true(Logic.head_multiplier((items["knife"] as ItemData).sharpness, p) < 1.2, "nůž do hlavy")
	assert_true(Logic.head_multiplier((items["hammer"] as ItemData).sharpness, p) > 1.5, "kladivo do hlavy")
	var limp := 1.0
	for i in 3:
		var hit: Dictionary = Logic.zone_hit(all["knife"], Logic.Zone.LEGS, (items["knife"] as ItemData).sharpness,
			false, false, p)
		limp = Logic.limp_after(limp, float(hit["limp_step"]), limp_floor)
	assert_almost_eq(limp, 0.6, 0.0001, "nůž 3× do nohou")


## Pilíř 2 se zónami (kolo 2B, pravidla 68–70) pro všech 8 předmětů s výchozími `tune_*`:
## vědomou zombii žádná zóna nezabije pod 3 zásahy, jediná rána nezabije ani zezadu do hlavy,
## ani ležící, a nejkratší čas zabití přes všechny kombinace zón je aspoň 2 s.
func test_pillar_two_with_zones() -> void:
	var p := _pillar_params()
	var health := float(p["health"])
	var all := _all_stats()
	var items := _arena_items()
	for id: StringName in all:
		var s: Dictionary = all[id]
		var sharp := (items[id] as ItemData).sharpness
		for zone: int in [Logic.Zone.LEGS, Logic.Zone.TORSO, Logic.Zone.HEAD]:
			var aware := float(Logic.zone_hit(s, zone, sharp, false, false, p)["damage"])
			var unaware := float(Logic.zone_hit(s, zone, sharp, true, false, p)["damage"])
			assert_true(Stats.hits_to_kill(aware, health) >= 3, "pravidlo 68: %s zóna %d %.1f HP" % [id, zone, aware])
			assert_true(unaware < health, "pravidlo 69: %s zóna %d zezadu %.1f HP" % [id, zone, unaware])
		var t := Stats.min_kill_time(items[id], p)
		assert_true(t >= 2.0, "pravidlo 70: %s zabije za %.2f s" % [id, t])
	# Sekce 14: kopnutí (5 HP) i do ležící zombie jen málo; jediné kopnutí nezabije ani zezadu.
	var kick_aware := float(Logic.kick_hit(p, false, false, false)["damage"])
	assert_true(Stats.hits_to_kill(kick_aware, health) >= 3, "pravidlo 68: kopnutí %.1f HP" % kick_aware)
	assert_true(float(Logic.kick_hit(p, true, false, false)["damage"]) < health, "pravidlo 69: kopnutí zezadu")
	# Páčidlo (sekce 14): nejrychlejší je kopnutí (podrazí, cyklus 0,25 + 1,0 s) + 2× hlava ležící
	# (rána předmětem do hlavy bez nápřahu, pravidlo 110) = 1,25 + 1,02 + 0,37 ≈ 2,64 s.
	var crowbar := _stats(_crowbar())
	var kick := Stats.kick(p)
	var expected := float(kick["cycle"]) + Stats.kill_time(2, float(crowbar["cycle"]), float(crowbar["hit_time"]))
	assert_almost_eq(Stats.min_kill_time(items["crowbar"], p), expected, 0.0001, "páčidlo: kopnutí + 2× hlava")
	assert_almost_eq(expected, 2.64, 0.03, "páčidlo ≈ 2,64 s")
	assert_eq(Stats.min_kill_time(items["bucket"], p) >= 2.0, true, "kýbl skoro nezabije")


## Sekce 14.2: do času zabití se počítá nabití nápřahu. Bez kopnutí (kopnutí nepodrazí) páčidlo
## zabije nejrychleji nápřahem do hlavy (srazí) + 2× hlava ležící = nabití + 2 cykly + čas do zásahu.
func test_min_kill_time_counts_charge() -> void:
	var p := _pillar_params()
	p["kick_impulse"] = 0.0
	var crowbar := _stats(_crowbar())
	var charge := Aim.charge_time(float(crowbar["inertia_total"]), p)
	var expected := charge + Stats.kill_time(3, float(crowbar["cycle"]), float(crowbar["hit_time"]))
	assert_almost_eq(Stats.min_kill_time(_crowbar(), p), expected, 0.0001, "nápřah + 2× hlava ležící")
	# Nic nesrazí ani nepodrazí: nejvýš čistý trup, a nápřahy do hlavy jen přidají nabití.
	p["head_knockdown_impulse"] = 1000.0
	var sharp := _crowbar().sharpness
	var torso_hits := Stats.hits_to_kill(float(Logic.zone_hit(crowbar, Logic.Zone.TORSO, sharp, false, false,
		p)["damage"]), 100.0)
	var only_torso := Stats.kill_time(torso_hits, float(crowbar["cycle"]), float(crowbar["hit_time"]))
	var t := Stats.min_kill_time(_crowbar(), p)
	assert_true(t <= only_torso + 0.0001, "nejvýš čistý trup %.2f s (je %.2f s)" % [only_torso, t])
	assert_true(t >= Stats.kill_time(3, float(crowbar["cycle"]), float(crowbar["hit_time"])), "aspoň 3 zásahy")


## Parametry pilíře: `tune_*` Melee a k nim zdraví a prahy sražení výchozí zombie.
static func _pillar_params() -> Dictionary:
	var p := _params()
	var zombie: Node = preload("res://scenes/zombie/zombie.gd").new()
	p["health"] = zombie.get("tune_health")
	p["trip_impulse"] = zombie.get("tune_trip_impulse")
	p["head_knockdown_impulse"] = zombie.get("tune_head_knockdown_impulse")
	zombie.free()
	return p


## Holé ruce = odstrčení s pevnými `tune_shove_*` (sekce 4 a tabulka v sekci 5).
func test_shove_uses_fixed_values() -> void:
	var s := Stats.shove(_params())
	assert_almost_eq(s["damage"], 0.0)
	assert_almost_eq(s["reach"], 1.1)
	assert_almost_eq(s["hit_time"], 0.25, 0.0001, "nápřah + 0,05 s")
	assert_almost_eq(s["cycle"], 0.8)
	assert_almost_eq(s["stamina"], 10.0)
	assert_almost_eq(s["stagger"], 0.6)
	assert_almost_eq(s["knockback"], 1.2)
	assert_almost_eq(s["hit_noise"], 3.0)


## Upuštění těžké zvučné věci je hlasitější než lehké tiché (pravidlo 7).
func test_drop_noise_grows_with_mass_and_resonance() -> void:
	var all := _all_stats()
	assert_true(all["chair"]["drop_noise"] > all["knife"]["drop_noise"], "židle > nůž")
	assert_true(all["pan"]["drop_noise"] > all["bucket"]["drop_noise"], "pánev > kýbl")
	assert_true(all["bucket"]["drop_noise"] >= 1.0, "aspoň 1 m")


## Sekce 12.4, pravidlo 90: slovo síly z podílu poškození do trupu vědomé zombie a `tune_health`.
## Po kole 2B (pravidlo 101, poškození × 0,6) se slova přepočítala sama, páčidlo zůstalo „velká“.
## Pravidlo 102 (telo_a_utek.md): slovo podle skutečné rány do trupu včetně `Logic.light_damage`,
## takže lať (3 rány) je „velká“ a láhev (6 ran) „střední“ (dřív obě „malá“).
func test_strength_word_follows_table() -> void:
	var expected := {"crowbar": "velká", "hammer": "střední", "knife": "střední", "lath": "velká",
		"pan": "malá", "chair": "malá", "bottle": "střední", "bucket": "skoro žádná"}
	var zombie: Node = preload("res://scenes/zombie/zombie.gd").new()
	var health: float = zombie.get("tune_health")
	zombie.free()
	var p := _params()
	p["health"] = health
	var all := _all_stats()
	for id: StringName in all:
		var frac := Stats.strength_fraction(Logic.light_damage(all[id], p), health)
		assert_eq(Stats.strength_word(frac, p), expected[String(id)], "%s (%.3f)" % [id, frac])
	assert_eq(Stats.strength_word(0.2, p), "velká", "hranice")
	assert_eq(Stats.strength_word(0.0, p), "skoro žádná")
	assert_almost_eq(Stats.strength_fraction(10.0, 0.0), 0.0, 0.0001, "bez zdraví")
	assert_eq(Stats.pickup_label("Kuchyňský nůž", "střední"), "KUCHYŇSKÝ NŮŽ · síla: střední")


## Obrana 12.4, pravidlo 91 (P2): nejvýš dvě nápadné vlastnosti v pořadí přednosti, druhý řádek nápisu.
func test_item_traits_priority_and_limit() -> void:
	var plain := {"durability": 50, "stagger": 0.5, "hit_noise": 6.0, "knockback": 0.4, "reach": 1.2}
	assert_eq(Stats.item_traits(plain), PackedStringArray(), "nic nápadného")
	var all_traits := {"durability": 3, "stagger": 1.5, "hit_noise": 10.0, "knockback": 0.6, "reach": 1.5}
	assert_eq(Stats.item_traits(all_traits), PackedStringArray(["křehké", "omráčí"]), "nejvýš dvě podle přednosti")
	var quiet_long := {"durability": 50, "stagger": 0.5, "hit_noise": 4.0, "knockback": 0.4, "reach": 1.6}
	assert_eq(Stats.item_traits(quiet_long), PackedStringArray(["tiché", "dlouhé"]))
	var loud_push := {"durability": 4, "stagger": 1.4, "hit_noise": 12.0, "knockback": 0.7, "reach": 1.0}
	assert_eq(Stats.item_traits(loud_push), PackedStringArray(["hlučné", "odhodí"]))
	assert_eq(Stats.pickup_label("Pánev", "střední", PackedStringArray(["hlučné", "omráčí"])),
		"PÁNEV · síla: střední\nhlučné, omráčí")
	assert_eq(Stats.pickup_label("Pánev", "střední", PackedStringArray()), "PÁNEV · síla: střední")



## Obrana 12.4, tabulka „Síla podle předmětu“: vlastnosti (P2) pro 8 předmětů při výchozích `tune_*`.
func test_item_traits_follow_table() -> void:
	var expected := {"crowbar": ["hlučné", "odhodí"], "hammer": [], "knife": ["tiché"], "lath": ["dlouhé"],
		"pan": ["omráčí", "hlučné"], "chair": ["křehké", "omráčí"], "bottle": ["křehké"], "bucket": ["tiché"]}
	var all := _all_stats()
	for id: StringName in all:
		var want := PackedStringArray(expected[String(id)])
		assert_eq(Stats.item_traits(all[id]), want, String(id))


## Pravidlo 102 (kratší souboj): lehké zbraně (nůž, lať, láhev, štítek `light_weapon`) zabijí vědomou
## zombii ranami do trupu nejmenším počtem, který drží pilíř 2: rychlý nůž a láhev 6 (5 ran by bylo
## pod 2 s), lať 4 (po pravidle 103 má cyklus zásahu 0,62 s, 3 rány by byly 1,44 s). Ostatní předměty beze změny. Pilíř 2 hlídá `test_pillar_two_with_zones`.
func test_rule_102_light_weapons_kill_in_fewest_hits_pillar_allows() -> void:
	var p := _pillar_params()
	var health := float(p["health"])
	var items := _arena_items()
	var all := _all_stats()
	var expected := {&"knife": 6, &"bottle": 6, &"lath": 4, &"crowbar": 4, &"hammer": 9, &"pan": 17,
		&"chair": 19, &"bucket": 129}
	for id: StringName in expected:
		var torso := float(Logic.zone_hit(all[id], Logic.Zone.TORSO, (items[id] as ItemData).sharpness, false,
			false, p)["damage"])
		assert_eq(Stats.hits_to_kill(torso, health), int(expected[id]), "%s do trupu" % id)
	assert_true(bool(all[&"knife"]["light"]) and not bool(all[&"hammer"]["light"]), "štítek light_weapon")
