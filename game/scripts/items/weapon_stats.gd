extends RefCounted
## Bojové statistiky předmětu z jeho fyziky (0.0.3d Obrana, docs/design/obrana.md, sekce 4a a 4b).
## Čisté funkce bez scény: zjednodušená fyzika švihu (setrvačnost, úhlová rychlost, energie,
## hybnost) → poškození, dosah, časy, stamina, zapotácení, odhození, hluk a výdrž.

const Item := preload("res://scripts/items/item_data.gd")
const Logic := preload("res://scripts/player/melee_logic.gd")
const Aim := preload("res://scripts/player/aim_logic.gd")

## Tvrdost H, zvučnost R, křehkost B (sekce 4a). Konstanty, ne `tune_*`.
const MATERIALS: Dictionary = {
	Item.MaterialKind.WOOD: {"hardness": 0.45, "resonance": 0.5, "brittleness": 0.3},
	Item.MaterialKind.STEEL: {"hardness": 1.0, "resonance": 0.7, "brittleness": 0.0},
	Item.MaterialKind.CAST_IRON: {"hardness": 0.9, "resonance": 1.0, "brittleness": 0.1},
	Item.MaterialKind.GLASS: {"hardness": 0.6, "resonance": 0.8, "brittleness": 0.95},
	Item.MaterialKind.PLASTIC: {"hardness": 0.15, "resonance": 0.15, "brittleness": 0.2},
}

## „Nikdy nezabije“ (předmět bez poškození).
const NEVER: int = 1 << 30
## Odstrčení má čas do zásahu `tune_windup` + tolik (s).
const SHOVE_EXTRA_WINDUP: float = 0.05


## {hardness, resonance, brittleness} materiálu.
static func material_constants(kind: Item.MaterialKind) -> Dictionary:
	return MATERIALS[kind]


## Statistiky předmětu (sekce 4b). `material` = `material_constants(item.material)` (test může
## podstrčit jiný), `params` = konstanty vzorců z uzlu `Melee` (`Melee.params()`).
## Vrací: damage, reach, hit_time, cycle, stamina, stagger, knockback, hit_noise, durability (int),
## drop_noise, light (štítek `light_weapon`, pravidlo 102) a mezivýsledky inertia, inertia_total
## (+ setrvačnost paže), omega, energy, momentum.
static func compute(item: ItemData, material: Dictionary, params: Dictionary) -> Dictionary:
	var m := item.mass
	var length := item.length()
	var s := item.sharpness
	var f := item.face
	var k := item.sturdiness
	var hardness: float = material["hardness"]
	var resonance: float = material["resonance"]
	var brittleness: float = material["brittleness"]
	var lever := float(params["arm_length"]) + length * 0.5
	var inertia := m * lever * lever
	var inertia_total := inertia + float(params["arm_inertia"])
	var omega := minf(float(params["max_angular_speed"]), sqrt(2.0 * float(params["swing_energy"]) / inertia_total))
	var energy := 0.5 * inertia * omega * omega
	var momentum := m * omega * lever
	var arc: float = params["swing_arc"]
	var light := item.tags.has("light_weapon")
	# Pravidla 103–107: zásah ukončí švih. Lehká zbraň má kratší nápřah (105) a po zásahu je připravená
	# za `rearm` (106), ostatní mají zbytek švihu jako dnes. `cycle` je cyklus zásahu (pilíř 2, pravidlo 111),
	# `miss_cycle` cyklus minutí (107). Bez přepínače je vše jako po pravidle 102.
	var ends := hit_ends_swing(params)
	var windup: float = float(params["windup_light"]) if ends and light else float(params["windup"])
	var impact := energy * hardness
	var hit_time := windup + arc / omega
	var old_cycle := windup + 2.0 * arc / omega + float(params["recovery_per_inertia"]) * inertia
	var rearm := old_cycle - hit_time
	var miss_cycle := old_cycle
	if ends:
		if light:
			rearm = float(params["rearm_light"]) + float(params["rearm_light_per_inertia"]) * inertia
		rearm = maxf(rearm, float(params["hit_rebound"]))
		# Tabulka specifikace (nůž 0,52, láhev 0,55, lať 0,82, páčidlo 1,32 s): u lehkých zbraní oblouk tam a zpět
		# + zotavení z inertie jako u připravenosti (`rearm_light_per_inertia`) + `miss_recovery`.
		var arc_back := windup + 2.0 * arc / omega
		if light:
			miss_cycle = arc_back + float(params["rearm_light_per_inertia"]) * inertia + float(params["miss_recovery"])
		else:
			miss_cycle = old_cycle + float(params["miss_recovery"])
	return {
		"damage": float(params["damage_scale"]) * impact * (1.0 + float(params["sharp_bonus"]) * s)
			* (1.0 - float(params["face_spread"]) * f),
		"reach": float(params["reach_base"]) + length,
		"hit_time": hit_time,
		"cycle": hit_time + rearm,
		"rearm": rearm,
		"miss_cycle": miss_cycle,
		"windup": windup,
		"hit_ends": ends,
		"stamina": float(params["stamina_base"]) + float(params["stamina_per_inertia"]) * inertia_total,
		"stagger": minf(float(params["stagger_max"]),
			float(params["stagger_per_impulse"]) * momentum + float(params["stun_per_joule"]) * impact * f),
		"knockback": knockback(energy, hardness, s, params),
		"hit_noise": float(params["hit_noise_base"])
			+ float(params["hit_noise_per_joule"]) * impact * resonance * (1.0 - s),
		"durability": maxi(1, floori(float(params["durability_energy"]) * k * k * (1.0 - brittleness) / energy)),
		"drop_noise": 1.0 + float(params["drop_noise_per_kg"]) * m * resonance,
		"inertia": inertia,
		"inertia_total": inertia_total,
		"omega": omega,
		"energy": energy,
		"momentum": momentum,
		# Pravidlo 102: lehká zbraň, poškození do trupu zvedá `Logic.light_damage`.
		"light": item.tags.has("light_weapon"),
	}


## Pravidlo 112: platí pravidla 103 až 110 (zásah ukončí švih)? Bez klíčů v `params` ne.
static func hit_ends_swing(params: Dictionary) -> bool:
	return float(params.get("hit_ends_swing", 0.0)) >= 0.5 and params.has("windup_light")


## Sekce 12.4 (pravidlo 90): podíl poškození do trupu vědomé zombie a jejího zdraví.
static func strength_fraction(damage: float, health: float) -> float:
	return damage / health if health > 0.0 else 0.0


## Slovo síly předmětu podle podílu `frac` (prahy `strength_strong`, `_medium`, `_weak` z Melee).
static func strength_word(frac: float, params: Dictionary) -> String:
	if frac >= float(params["strength_strong"]):
		return "velká"
	if frac >= float(params["strength_medium"]):
		return "střední"
	if frac >= float(params["strength_weak"]):
		return "malá"
	return "skoro žádná"


## Nápis po sebrání: „PÁČIDLO · síla: velká“, s vlastnostmi (pravidlo 91) na druhém řádku.
static func pickup_label(display_name: String, word: String, traits: PackedStringArray = PackedStringArray()) -> String:
	var text := "%s · síla: %s" % [display_name.to_upper(), word]
	if not traits.is_empty():
		text += "\n" + ", ".join(traits)
	return text


## Prahy nápadných vlastností předmětu (sekce 12.4, pravidlo 91; konstanty, ne `tune_*`).
const TRAIT_FRAGILE_DURABILITY: int = 3
const TRAIT_STUN_STAGGER: float = 1.5
const TRAIT_LOUD_NOISE: float = 10.0
const TRAIT_QUIET_NOISE: float = 4.0
const TRAIT_PUSH_KNOCKBACK: float = 0.6
const TRAIT_LONG_REACH: float = 1.5
const TRAIT_MAX: int = 2


## Nejvýš `TRAIT_MAX` nápadných vlastností ze statistik `compute` v pořadí přednosti (pravidlo 91):
## křehké, omráčí, hlučné / tiché, odhodí, dlouhé.
static func item_traits(stats: Dictionary) -> PackedStringArray:
	var all := PackedStringArray()
	if int(stats["durability"]) <= TRAIT_FRAGILE_DURABILITY:
		all.append("křehké")
	if float(stats["stagger"]) >= TRAIT_STUN_STAGGER:
		all.append("omráčí")
	if float(stats["hit_noise"]) >= TRAIT_LOUD_NOISE:
		all.append("hlučné")
	elif float(stats["hit_noise"]) <= TRAIT_QUIET_NOISE:
		all.append("tiché")
	if float(stats["knockback"]) >= TRAIT_PUSH_KNOCKBACK:
		all.append("odhodí")
	if float(stats["reach"]) >= TRAIT_LONG_REACH:
		all.append("dlouhé")
	return all.slice(0, TRAIT_MAX)


## Odhoz zásahem do trupu (sekce 12.2, pravidlo 79): `knockback_min` + (`knockback_max` − `knockback_min`)
## × E × (1 − s), kde E = clamp(KE × H / `knockback_energy_ref`) je tvrdost rány. Ostré věci pronikají
## a netlačí. Odhoz nastane jen se zapotácením (pravidlo 80, `melee_logic.resolve_hit`).
static func knockback(energy: float, hardness: float, sharpness: float, params: Dictionary) -> float:
	var lo := float(params["knockback_min"])
	var e := clampf(energy * hardness / maxf(float(params["knockback_energy_ref"]), 0.001), 0.0, 1.0)
	return lo + (float(params["knockback_max"]) - lo) * e * (1.0 - clampf(sharpness, 0.0, 1.0))


## Kolik zásahů zabije zombii s `health` HP (zbytek se zaokrouhluje nahoru).
static func hits_to_kill(damage: float, health: float) -> int:
	if damage <= 0.0:
		return NEVER
	return maxi(1, ceili(health / damage - 0.000001))


## Čistý čas zabití (pravidlo 32): (zásahy − 1) × cyklus + čas do zásahu.
static func kill_time(hits: int, cycle: float, hit_time: float) -> float:
	return float(hits - 1) * cycle + hit_time


## Nejkratší čistý čas zabití vědomé zombie (sekce 14.2, pravidla 70, 107–110), s. Dolní mez přes tři cesty:
## - ve stoje: h nápřahů do hlavy (každý stojí `Aim.charge_time`) a zbytek rychlými ranami do trupu;
## - sražení: nápřah do hlavy, který srazí, a pak rány do hlavy ležící bez nápřahu (pravidlo 110);
## - podražení: kopnutí (celý cyklus kopnutí), které podrazí, a pak rány do hlavy ležící.
## Čas = nabití / kopnutí + (zásahy − 1) × cyklus + čas do zásahu. Doba ležení se neomezuje (dolní mez).
## `params` = `tune_*` Melee a `health`, `trip_impulse`, `head_knockdown_impulse` zombie. INF = nezabije.
static func min_kill_time(item: ItemData, params: Dictionary) -> float:
	var stats := compute(item, material_constants(item.material), params)
	var health := float(params["health"])
	var s := item.sharpness
	var d_head := float(Logic.zone_hit(stats, Logic.Zone.HEAD, s, false, false, params)["damage"])
	var d_torso := float(Logic.zone_hit(stats, Logic.Zone.TORSO, s, false, false, params)["damage"])
	var charge := Aim.charge_time(float(stats["inertia_total"]), params)
	var cycle := float(stats["cycle"])
	var hit_time := float(stats["hit_time"])
	var best := INF
	# Ve stoje: h nápřahů do hlavy + trup.
	var max_head := mini(hits_to_kill(d_head, health), 1000)
	for h in max_head + 1:
		var left := health - h * d_head
		var t := 0
		if left > 0.000001:
			if d_torso <= 0.0:
				continue
			t = hits_to_kill(d_torso, left)
		if h + t > 0:
			best = minf(best, h * charge + kill_time(h + t, cycle, hit_time))
	if d_head <= 0.0:
		return best
	# Sražení nápřahem do hlavy, pak hlava ležící.
	if float(stats["momentum"]) >= float(params["head_knockdown_impulse"]):
		best = minf(best, charge + kill_time(hits_to_kill(d_head, health), cycle, hit_time))
	# Podražení kopnutím, pak hlava ležící.
	var kick_stats := kick(params)
	if float(kick_stats["momentum"]) >= float(params["trip_impulse"]):
		var after_kick := health - float(Logic.kick_hit(params, false, false, false)["damage"])
		best = minf(best, float(kick_stats["cycle"]) + kill_time(hits_to_kill(d_head, after_kick), cycle, hit_time))
	return best


## Kopnutí do nohou (sekce 14, pravidlo 109): pevné `tune_kick_*`, s předmětem i bez něj, bez
## opotřebení. Zásah po nápřahu `kick_windup`, cyklus nápřah + zotavení, hluk jako úder, hybnost
## `kick_impulse` (podražení). Stejné klíče jako `compute`; účinek na zombii dává `Logic.kick_hit`.
static func kick(params: Dictionary) -> Dictionary:
	var windup := float(params["kick_windup"])
	return {
		"damage": float(params["kick_damage"]),
		"reach": float(params["kick_range"]),
		"hit_time": windup,
		"cycle": windup + float(params["kick_recovery"]),
		"stamina": float(params["kick_stamina"]),
		"stagger": float(params["shove_stagger"]) * float(params["legs_stagger"]),
		"knockback": 0.0,
		"hit_noise": float(params["hit_noise_base"]),
		"durability": NEVER,
		"drop_noise": 0.0,
		"inertia": 0.0,
		"inertia_total": float(params["arm_inertia"]),
		"omega": 0.0,
		"energy": 0.0,
		"momentum": float(params["kick_impulse"]),
	}


## Odstrčení holýma rukama (pravidlo 15): pevné `tune_shove_*`, bez poškození, výdrže a upuštění.
## Stejné klíče jako `compute`, aby se úder vyhodnocoval jednou cestou.
static func shove(params: Dictionary) -> Dictionary:
	return {
		"damage": 0.0,
		"reach": float(params["shove_reach"]),
		"hit_time": float(params["windup"]) + SHOVE_EXTRA_WINDUP,
		"cycle": float(params["shove_cycle"]),
		"stamina": float(params["shove_stamina"]),
		"stagger": float(params["shove_stagger"]),
		"knockback": float(params["shove_knockback"]),
		"hit_noise": float(params["hit_noise_base"]),
		"durability": NEVER,
		"drop_noise": 0.0,
		"inertia": 0.0,
		"inertia_total": float(params["arm_inertia"]),
		"omega": 0.0,
		"energy": 0.0,
		"momentum": 0.0,
	}
