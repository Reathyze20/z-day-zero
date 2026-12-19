extends RefCounted
## Typy zombie a jejich výchozí rychlosti (rozhodnutí 2026-12-19): kulhající stavbař honí pomaleji,
## sprint mají jiné typy. Čistá data bez scény.
##
## Nový typ = nový záznam v `TYPES` a jméno navíc v `@export_enum` u `zombie.gd` (`zombie_type`,
## shodu hlídá test). Ladit se dá v panelu F1 pod uzlem `Type_<typ>` (sdílený pro všechny zombie
## stejného typu, viz `zombie_type_tuning.gd`).

const DEFAULT: StringName = &"zakladni"

## typ → výchozí rychlosti (m/s): `chase_speed` = honička, `burst_speed` = výpad na začátku honičky.
## Stavbař: honička 3,0 a výpad ve stejném poměru jako základní (6,0 / 4,5) → 4,0.
const TYPES: Dictionary = {
	&"zakladni": {"chase_speed": 4.5, "burst_speed": 6.0},
	&"stavbar": {"chase_speed": 3.0, "burst_speed": 4.0},
}


## Výchozí rychlosti typu. Neznámý typ dostane základní (hra se kvůli překlepu nerozbije).
static func profile(type_id: StringName) -> Dictionary:
	return TYPES.get(type_id, TYPES[DEFAULT])
