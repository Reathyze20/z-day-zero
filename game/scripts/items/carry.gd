extends RefCounted
## Třída nesení předmětu (0.0.6 Loot a potřeby, docs/design/loot.md, pravidla 2, 4–6). Čistá logika.
## PACK = vejde se do batohu, HANDS = větší (jen do ruky), PUSH = těžké (jen tlačit, nezvedne se).
## Náklad (`cargo`, štítek na předmětu) = velká věc v rukou, při které není zbraň a hráč je pomalejší
## (kanystr, prkna). Dlouhá lať a židle jsou HANDS jen rozměrem: dál jsou zbraň a nezpomalují (0.0.3d).

const Item := preload("res://scripts/items/item_data.gd")

enum Class { PACK, HANDS, PUSH }

const DEFAULTS: Dictionary = {"pack_max_length": 0.8, "pack_max_mass": 4.0, "push_only_mass": 25.0}


## Třída nesení podle rozměrů (m) a hmotnosti (kg). `p` = `pack_max_length`, `pack_max_mass`, `push_only_mass`.
static func carry_class(size: Vector3, mass: float, p: Dictionary = DEFAULTS) -> int:
	var length := maxf(size.x, maxf(size.y, size.z))
	if length <= float(p["pack_max_length"]) + 0.0001 and mass <= float(p["pack_max_mass"]):
		return Class.PACK
	if mass <= float(p["push_only_mass"]):
		return Class.HANDS
	return Class.PUSH


static func class_of(item: ItemData, p: Dictionary = DEFAULTS) -> int:
	return carry_class(item.size, item.mass, p)


## Je to náklad (velká věc se štítkem `cargo`, která nejde do batohu)?
static func is_cargo(item: ItemData, p: Dictionary = DEFAULTS) -> bool:
	return item.tags.has("cargo") and class_of(item, p) != Class.PACK


## Jde předmět do batohu?
static func is_packable(item: ItemData, p: Dictionary = DEFAULTS) -> bool:
	return class_of(item, p) == Class.PACK


## Násobič rychlosti pohybu (pravidlo 6): zranění (`wounded_mult`) × `hands_slow` při nákladu v rukou, ale
## nákladem zpomalený hráč neklesne pod `slow_floor` (zranění samo se nezvedá). Bez nákladu jen zranění.
static func speed_mult(carrying_cargo: bool, wounded_mult: float, hands_slow: float, slow_floor: float) -> float:
	if not carrying_cargo:
		return wounded_mult
	return maxf(wounded_mult * hands_slow, minf(slow_floor, wounded_mult))


static func class_name_cs(cls: int) -> String:
	match cls:
		Class.PACK:
			return "batoh"
		Class.HANDS:
			return "ruce"
	return "tlačit"
