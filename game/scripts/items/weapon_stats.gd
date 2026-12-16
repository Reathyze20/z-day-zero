extends RefCounted
## Bojové statistiky předmětu z jeho fyziky (0.0.3d Obrana, docs/design/obrana.md, sekce 4a a 4b).
## Čisté funkce bez scény: zjednodušená fyzika švihu (setrvačnost, úhlová rychlost, energie,
## hybnost) → poškození, dosah, časy, stamina, zapotácení, odhození, hluk a výdrž.

const Item := preload("res://scripts/items/item_data.gd")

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
## drop_noise a mezivýsledky inertia, inertia_total (+ setrvačnost paže), omega, energy, momentum.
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
	var windup: float = params["windup"]
	var impact := energy * hardness
	return {
		"damage": float(params["damage_scale"]) * impact * (1.0 + float(params["sharp_bonus"]) * s)
			* (1.0 - float(params["face_spread"]) * f),
		"reach": float(params["reach_base"]) + length,
		"hit_time": windup + arc / omega,
		"cycle": windup + 2.0 * arc / omega + float(params["recovery_per_inertia"]) * inertia,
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
	}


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
