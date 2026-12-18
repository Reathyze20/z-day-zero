class_name BarricadeValue
extends RefCounted
## Hodnota věci jako barikády (0.0.7 Domov, docs/design/domov.md pravidlo 3). Žádná tabulka povolených
## kusů: rozhoduje jen `ItemData` (hmotnost a materiál, `obrana.md` 4b).

const Item := preload("res://scripts/items/item_data.gd")
const Stats := preload("res://scripts/items/weapon_stats.gd")


## `floor10(mass × hp_per_kg × H × (1 − 0,5 × B))`, věc lehčí než `min_mass` dává 0.
static func of(item: Item, hp_per_kg: float = 1.0, min_mass: float = 5.0) -> float:
	if item == null or item.mass < min_mass:
		return 0.0
	var m := Stats.material_constants(item.material)
	return floor10(item.mass * hp_per_kg * float(m["hardness"]) * (1.0 - 0.5 * float(m["brittleness"])))


## Zaokrouhlení dolů na desetiny (malá rezerva proti chybě plovoucí čárky, 22,95 → 22,9).
static func floor10(x: float) -> float:
	return floorf(x * 10.0 + 0.000001) / 10.0
